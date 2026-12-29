-- Only the per-user change counter is published. RPCs project the caller's own results.
create schema training_duo;
revoke all on schema training_duo from public, anon, authenticated;
create table training_duo.people (
 id uuid primary key references auth.users(id) on delete cascade,
 nickname text not null check(length(nickname) between 1 and 32),
 code text unique not null default upper(substr(replace(gen_random_uuid()::text,'-',''),1,12)),
 current_room uuid
);
create table training_duo.links (
 sender uuid not null references training_duo.people on delete cascade,
 recipient uuid not null references training_duo.people on delete cascade,
 accepted boolean not null default false,
 primary key(sender,recipient), check(sender<>recipient)
);
create unique index duo_link_pair on training_duo.links(least(sender,recipient),greatest(sender,recipient));
create index duo_recipient on training_duo.links(recipient);
create table training_duo.rooms (
 id uuid primary key default gen_random_uuid(),
 code text unique not null default upper(substr(replace(gen_random_uuid()::text,'-',''),1,12)),
 host uuid not null references training_duo.people on delete cascade,
 invited uuid references training_duo.people on delete cascade,
 guest uuid references training_duo.people on delete cascade,
 program text not null check(length(program) between 1 and 160),
 plan jsonb not null, total integer not null check(total between 1 and 500),
 created_at timestamptz not null default now(), started timestamptz, ended timestamptz,
 phase text not null default 'waiting', rev integer not null default 0,
 turn_id uuid, position integer not null default 0,
 check(host<>guest)
);
create index duo_host on training_duo.rooms(host);
create index duo_invited on training_duo.rooms(invited);
create index duo_guest on training_duo.rooms(guest);
alter table training_duo.people add foreign key(current_room) references training_duo.rooms on delete set null;
create index duo_current on training_duo.people(current_room);
create table training_duo.results (
 room uuid references training_duo.rooms on delete cascade,
 player uuid references training_duo.people on delete cascade,
 pos integer not null, kg numeric not null, reps integer not null,
 logged timestamptz not null default now(), primary key(room,player,pos),
 check(pos between 0 and 499 and kg between 0 and 9999 and reps between 0 and 999)
);
create index duo_results_player on training_duo.results(player);
create table public.training_duo_signals (
 player uuid primary key references training_duo.people on delete cascade,
 revision bigint not null default 0
);
alter table public.training_duo_signals enable row level security;
alter table training_duo.people enable row level security;
alter table training_duo.links enable row level security;
alter table training_duo.rooms enable row level security;
alter table training_duo.results enable row level security;
revoke all on all tables in schema training_duo from public, anon, authenticated;
revoke all on public.training_duo_signals from public, anon, authenticated;
grant select on public.training_duo_signals to authenticated;
create policy own_duo_signal on public.training_duo_signals for select to authenticated
 using (player=(select auth.uid()));
alter publication supabase_realtime add table public.training_duo_signals;

-- Internal tables deny direct client access. Only the authenticated RPC can mutate state.
create function training_duo.command(p jsonb) returns jsonb
language plpgsql security definer set search_path = pg_catalog, training_duo as $$
declare
 u uuid := auth.uid();
 op text := p->>'op';
 other_id uuid := (p->>'target')::uuid;
 sid uuid := (p->>'room')::uuid;
 me people;
 r rooms;
 item jsonb;
 n integer := 0;
 a integer;
 b integer;
 idx integer;
 weight numeric;
 repetitions integer;
 peer uuid;
 snapshot jsonb;
begin
 if u is null or u is distinct from (p->>'user')::uuid then raise exception 'Log ind igen'; end if;
 if op='profile' then
   insert into people(id,nickname) values(u,btrim(p->>'name'))
    on conflict(id) do update set nickname=excluded.nickname;
   insert into public.training_duo_signals(player) values(u) on conflict do nothing;
 end if;
 select * into me from people where id=u for update;
 if me.id is null then
   if op='read' then return '{}'::jsonb; end if;
   raise exception 'Vælg først dit Duo-navn';
 end if;
 if op='request' then
   select id into other_id from people where code=upper(trim(p->>'code')) and id<>u;
   if other_id is null then raise exception 'Ugyldig vennekode'; end if;
   insert into links(sender,recipient) values(u,other_id) on conflict do nothing;
 elsif op='accept' then
   update links set accepted=true where sender=other_id and recipient=u and not accepted;
 elsif op='reject' then
   delete from links where sender=other_id and recipient=u and not accepted;
 elsif op='create' then
   if me.current_room is not null then raise exception 'Du har allerede en Duo-træning'; end if;
   if other_id is not null and not exists(select 1 from links where accepted
      and ((sender=u and recipient=other_id) or (sender=other_id and recipient=u)))
      then raise exception 'Vælg en træningsmakker'; end if;
   if jsonb_typeof(p->'plan') is distinct from 'array' or length(p::text)>100000 then raise exception 'Ugyldigt program'; end if;
   for item in select value from jsonb_array_elements(p->'plan') loop
     if jsonb_typeof(item->'name') is distinct from 'string' or length(item->>'name') not between 1 and 160
        or jsonb_typeof(item->'muscle') is distinct from 'string'
        or not coalesce((item->>'count')::int between 1 and 50 and (item->>'low')::int between 1 and 999
         and (item->>'high')::int between (item->>'low')::int and 999,false)
        then raise exception 'Ugyldig øvelse'; end if;
     n:=n+(item->>'count')::int;
   end loop;
   insert into rooms(host,invited,program,plan,total)
     select u,other_id,p->>'program',jsonb_agg(jsonb_build_object('name',value->>'name','muscle',value->>'muscle',
       'count',(value->>'count')::int,'low',(value->>'low')::int,'high',(value->>'high')::int) order by ord),n
     from jsonb_array_elements(p->'plan') with ordinality as x(value,ord) returning * into r;
   update people set current_room=r.id where id=u;
 elsif op='join' then
   if me.current_room is not null then raise exception 'Du er allerede i en session'; end if;
   select * into r from rooms where code=upper(trim(p->>'code')) and phase='waiting'
    and host<>u and (invited is null or invited=u) and created_at>now()-interval '24 hours' for update;
   if r.id is null then raise exception 'Koden er ugyldig eller udløbet'; end if;
   update rooms set guest=u,turn_id=host,phase='active',started=now(),rev=1 where id=r.id;
   update people set current_room=r.id where id=u;
   other_id:=r.host;
 elsif op='decline' then
   update rooms set phase='declined',ended=now(),rev=rev+1 where id=sid and invited=u and phase='waiting' returning host into other_id;
 elsif op in ('done','skip','skipExercise','edit','finish','leave','ack') then
   if sid is null or sid is distinct from me.current_room then raise exception 'Sessionen er ikke længere aktiv'; end if;
   select * into r from rooms where id=sid and (host=u or guest=u) for update;
   if r.id is null then raise exception 'Ingen adgang'; end if;
   other_id:=case when u=r.host then coalesce(r.guest,r.invited) else r.host end;
   if op='ack' then
     if r.ended is null then raise exception 'Træningen er i gang'; end if;
     update people set current_room=null where id=u;
   elsif op='leave' then
     if r.ended is null then
       update rooms set phase='left',ended=now(),turn_id=null,rev=rev+1 where id=sid;
     end if;
     update people set current_room=null where id=u;
   elsif r.rev is distinct from (p->>'rev')::int then
     -- A retry or stale tap returns the current snapshot without advancing a second time.
     other_id:=null;
   elsif r.phase<>'active' then raise exception 'Træningen er lukket';
   elsif op='finish' then
     update rooms set phase='finished',ended=now(),turn_id=null,rev=rev+1 where id=sid;
   else
     if op in ('done','edit') then
       weight:=(p->>'kg')::numeric;
       repetitions:=(p->>'reps')::int;
       if not coalesce(weight between 0 and 9999 and repetitions between 1 and 999,false) then raise exception 'Kontrollér kg og reps'; end if;
     else weight:=0; repetitions:=0; end if;
     if op='edit' then
       update results set kg=weight,reps=repetitions where room=sid and player=u and pos=(p->>'pos')::int and reps>0;
       if not found then raise exception 'Du kan kun rette egne gennemførte sæt'; end if;
       update rooms set rev=rev+1 where id=sid;
     else
       if r.turn_id is distinct from u or r.position is distinct from (p->>'pos')::int then raise exception 'Afvent din tur'; end if;
       idx:=r.position+1;
       if op='skipExercise' then
         for item in select value from jsonb_array_elements(r.plan) loop
           n:=n+(item->>'count')::int;
           exit when n>r.position;
         end loop;
         idx:=n;
       end if;
       insert into results(room,player,pos,kg,reps) select sid,u,g,weight,repetitions from generate_series(r.position,idx-1) g;
       select count(*) filter(where player=r.host),count(*) filter(where player=r.guest) into a,b from results where room=sid;
       update rooms set position=least(a,b),rev=rev+1,
         turn_id=case when least(a,b)=total then null when a<=b then host else guest end,
         phase=case when least(a,b)=total then 'finished' else 'active' end,
         ended=case when least(a,b)=total then now() end where id=sid;
     end if;
   end if;
 elsif op not in ('read','profile') or op is null then raise exception 'Ukendt handling';
 end if;
 if op not in ('read','profile') then
   update public.training_duo_signals set revision=revision+1 where player in (u,other_id);
 end if;
 select * into me from people where id=u;
 select * into r from rooms where id=me.current_room and (host=u or guest=u);
 if r.id is not null then
   peer:=case when r.host=u then coalesce(r.guest,r.invited) else r.host end;
   snapshot:=jsonb_build_object('id',r.id,'code',r.code,'program',r.program,'plan',r.plan,'rev',r.rev,'phase',r.phase,
    'host',r.host=u,'mine',coalesce(r.turn_id=u,false),'pos',r.position,
    'start',extract(epoch from r.started),'end',extract(epoch from r.ended),
    'peer',(select nickname from people where id=peer),
    'partnerCount',(select count(*) from results where room=r.id and player=peer and reps>0),
    'partnerSkipped',(select count(*) from results where room=r.id and player=peer and reps=0),
    'partnerVolume',(select coalesce(sum(kg*reps),0) from results where room=r.id and player=peer),
    'own',coalesce((select jsonb_agg(jsonb_build_object('kg',kg,'reps',reps,'time',extract(epoch from logged)) order by pos)
      from results where room=r.id and player=u),'[]'));
 end if;
 return jsonb_build_object('code',me.code,'name',me.nickname,'room',snapshot,
   'friends',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'name',f.nickname,'accepted',l.accepted,'incoming',l.recipient=u) order by f.nickname)
      from links l join people f on f.id=case when sender=u then recipient else sender end where u in (sender,recipient)),'[]'),
   'invites',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'program',s.program,'code',s.code,'name',f.nickname))
      from rooms s join people f on f.id=s.host where invited=u and phase='waiting' and s.created_at>now()-interval '24 hours'),'[]'));
end $$;
revoke all on function training_duo.command(jsonb) from public,anon;
grant usage on schema training_duo to authenticated;
grant execute on function training_duo.command(jsonb) to authenticated;
create function public.training_duo_command(p jsonb) returns jsonb
language sql security invoker set search_path='' as $$select training_duo.command(p)$$;
revoke all on function public.training_duo_command(jsonb) from public,anon;
grant execute on function public.training_duo_command(jsonb) to authenticated;
