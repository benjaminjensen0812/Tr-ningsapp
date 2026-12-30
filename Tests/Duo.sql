-- Run only inside an isolated test transaction with synthetic identities.
set local role authenticated;
do $$
declare
 a text:='10000000-0000-4000-8000-000000000001';
 b text:='20000000-0000-4000-8000-000000000002';
 c text:='30000000-0000-4000-8000-000000000003';
 x jsonb; y jsonb; z jsonb; cmd jsonb;
begin
 perform set_config('request.jwt.claim.sub',a,true);
 x:=public.training_duo_command(jsonb_build_object('user',a,'op','profile','name','A'));
 perform set_config('request.jwt.claim.sub',b,true);
 y:=public.training_duo_command(jsonb_build_object('user',b,'op','profile','name','B'));
 y:=public.training_duo_command(jsonb_build_object('user',b,'op','request','code',x->>'code'));
 perform set_config('request.jwt.claim.sub',a,true);
 x:=public.training_duo_command(jsonb_build_object('user',a,'op','accept','target',b));
 x:=public.training_duo_command(jsonb_build_object('user',a,'op','create','target',b,'program','Test','plan',
 '[{"name":"Squat","muscle":"Ben","low":8,"high":12,"count":2},{"name":"Curl","muscle":"Arme","low":8,"high":12,"count":1}]'::jsonb));
 perform set_config('request.jwt.claim.sub',c,true);
 z:=public.training_duo_command(jsonb_build_object('user',c,'op','profile','name','C'));
 if (select count(*) from public.training_duo_signals)<>1 then raise exception 'RLS'; end if;
 begin
   perform public.training_duo_command(jsonb_build_object('user',c,'op','join','code',x#>>'{room,code}'));
   raise exception 'Unauthorized';
 exception when others then if sqlerrm not like 'Koden%' then raise; end if;
 end;
 perform set_config('request.jwt.claim.sub',b,true);
 y:=public.training_duo_command(jsonb_build_object('user',b,'op','join','code',x#>>'{room,code}'));
 cmd:=jsonb_build_object('room',y#>>'{room,id}','rev',1,'pos',0,'op','done','kg',50,'reps',10);
 begin
   perform public.training_duo_command(cmd||jsonb_build_object('user',b));
   raise exception 'Out of turn';
 exception when others then if sqlerrm not like 'Afvent%' then raise; end if;
 end;
 perform set_config('request.jwt.claim.sub',a,true);
 x:=public.training_duo_command(cmd||jsonb_build_object('user',a));
 x:=public.training_duo_command(cmd||jsonb_build_object('user',a));
 assert x#>>'{room,rev}'='2' and jsonb_array_length(x#>'{room,own}')=1;
 perform set_config('request.jwt.claim.sub',b,true);
 y:=public.training_duo_command(cmd||jsonb_build_object('user',b,'rev',2,'kg',25));
 assert y#>>'{room,partnerVolume}'='500' and y#>>'{room,own,0,kg}'='25';
 perform set_config('request.jwt.claim.sub',a,true);
 x:=public.training_duo_command(cmd||jsonb_build_object('user',a,'rev',3,'op','skipExercise','pos',1));
 perform set_config('request.jwt.claim.sub',b,true);
 y:=public.training_duo_command(cmd||jsonb_build_object('user',b,'rev',4,'op','skip','pos',1));
 assert y#>>'{room,pos}'='2';
 perform set_config('request.jwt.claim.sub',a,true);
 x:=public.training_duo_command(cmd||jsonb_build_object('user',a,'rev',5,'pos',2));
 perform set_config('request.jwt.claim.sub',b,true);
 y:=public.training_duo_command(cmd||jsonb_build_object('user',b,'rev',6,'pos',2));
 assert y#>>'{room,phase}'='finished' and y#>>'{room,partnerVolume}'='1000';
 -- Re-open via a code, verify an edit cannot touch the partner or advance play.
 perform public.training_duo_command(cmd||jsonb_build_object('user',b,'op','ack'));
 perform set_config('request.jwt.claim.sub',a,true);
 perform public.training_duo_command(cmd||jsonb_build_object('user',a,'op','ack'));
 x:=public.training_duo_command(jsonb_build_object('user',a,'op','create','program','Kode','plan',
 '[{"name":"Squat","muscle":"Ben","low":8,"high":12,"count":3}]'::jsonb));
 perform set_config('request.jwt.claim.sub',b,true);
 y:=public.training_duo_command(jsonb_build_object('user',b,'op','join','code',x#>>'{room,code}'));
 cmd:=jsonb_build_object('room',y#>>'{room,id}','rev',1,'pos',0,'op','done','kg',50,'reps',10);
 perform set_config('request.jwt.claim.sub',a,true);
 perform public.training_duo_command(cmd||jsonb_build_object('user',a));
 perform set_config('request.jwt.claim.sub',b,true);
 begin
   perform public.training_duo_command(cmd||jsonb_build_object('user',b,'rev',2,'op','edit'));
   raise exception 'Wrong owner';
 exception when others then if sqlerrm not like 'Du kan kun%' then raise; end if;
 end;
 perform set_config('request.jwt.claim.sub',a,true);
 x:=public.training_duo_command(cmd||jsonb_build_object('user',a,'rev',2,'op','edit','kg',55));
 assert x#>>'{room,mine}'='false' and x#>>'{room,rev}'='3';
 perform set_config('request.jwt.claim.sub',b,true);
 y:=public.training_duo_command(cmd||jsonb_build_object('user',b,'rev',3,'op','leave'));
 assert y->>'room' is null;
 perform set_config('request.jwt.claim.sub',a,true);
 x:=public.training_duo_command(jsonb_build_object('user',a,'op','read'));
 assert x#>>'{room,phase}'='left' and x#>>'{room,own,0,kg}'='55';
end $$;
