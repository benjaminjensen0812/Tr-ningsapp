create table public.training_profiles (
 user_id uuid primary key references auth.users(id) on delete cascade,
 created_at timestamptz not null default now()
);
alter table public.training_profiles enable row level security;
revoke all on public.training_profiles from public, anon, authenticated;
grant select, insert on public.training_profiles to authenticated;
create policy training_profile_read_own on public.training_profiles for select to authenticated using ((select auth.uid()) = user_id);
create policy training_profile_insert_own on public.training_profiles for insert to authenticated with check ((select auth.uid()) = user_id);
