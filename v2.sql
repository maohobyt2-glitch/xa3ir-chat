alter table profiles add column if not exists username text;
alter table profiles add column if not exists badge text check (badge in ('blue','pink'));
alter table profiles add column if not exists badge_until timestamptz;

with x as (
  select u.id, lower(split_part(u.email, '@', 1)) as base,
    row_number() over (partition by lower(split_part(u.email, '@', 1))
      order by (u.email like '%@users.xa3ir.app') desc, u.created_at) as n
  from auth.users u)
update profiles p set username = case when x.n = 1 then x.base else x.base || '_' || left(x.id::text, 4) end
from x where x.id = p.id and p.username is null;
create unique index if not exists profiles_username on profiles (username);

create or replace function new_user() returns trigger language plpgsql security definer set search_path = public as $$
declare u text := lower(split_part(new.email, '@', 1));
begin
  if exists (select 1 from profiles where username = u) then
    if new.email like '%@users.xa3ir.app' then raise exception 'username taken'; end if;
    u := u || '_' || left(new.id::text, 4);
  end if;
  insert into profiles (id, name, username)
  values (new.id, left(coalesce(nullif(trim(new.raw_user_meta_data->>'name'), ''), u), 30), u);
  return new;
end $$;

create or replace function set_badge(target uuid, kind text) returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from profiles where id = auth.uid() and is_developer) then raise exception 'not allowed'; end if;
  update profiles set badge = kind, badge_until = now() + interval '30 days' where id = target;
end $$;
revoke execute on function set_badge from public, anon;
grant execute on function set_badge to authenticated;

drop policy if exists "remove follower" on follows;
create policy "remove follower" on follows for delete to authenticated using (followed = auth.uid());
notify pgrst, 'reload schema';
