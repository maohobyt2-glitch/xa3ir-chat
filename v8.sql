alter table profiles add column if not exists is_private boolean not null default false;
grant update (is_private) on profiles to authenticated;

create or replace function can_see(u uuid) returns boolean language sql stable security definer set search_path = public as $$
  select u = auth.uid() or is_dev() or are_friends(auth.uid(), u)
    or not exists (select 1 from profiles where id = u and is_private) $$;
create or replace function follow_counts(u uuid) returns table (followers int, following int)
language sql stable security definer set search_path = public as $$
  select (select count(*)::int from follows where followed = u), (select count(*)::int from follows where follower = u) $$;
revoke execute on function can_see, follow_counts from public, anon;
grant execute on function can_see, follow_counts to authenticated;

drop policy if exists "see follows" on follows;
create policy "see follows" on follows for select to authenticated
  using (follower = auth.uid() or followed = auth.uid() or can_see(follower) and can_see(followed));
notify pgrst, 'reload schema';
