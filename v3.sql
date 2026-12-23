alter table messages add column if not exists edited boolean not null default false;
grant update (body, image, audio, edited) on messages to authenticated;
drop policy if exists "change own message" on messages;
create policy "change own message" on messages for update to authenticated
  using (sender = auth.uid() and not_banned()) with check (sender = auth.uid());

alter table profiles add column if not exists banned_until timestamptz;
create or replace function set_ban_for(target uuid, days int) returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from profiles where id = auth.uid() and is_developer) then raise exception 'not allowed'; end if;
  update profiles set banned = days <> 0,
    banned_until = case when days > 0 then now() + make_interval(days => days) end
  where id = target and not is_developer;
end $$;
create or replace function lift_ban() returns void language sql security definer set search_path = public as $$
  update profiles set banned = false, banned_until = null where id = auth.uid() and banned_until < now() $$;
create or replace function claim_badge() returns void language plpgsql security definer set search_path = public as $$
begin
  if not not_banned() or (select count(*) from follows where followed = auth.uid()) < 100 then
    raise exception 'تحتاج إلى 100 متابع';
  end if;
  update profiles set badge = coalesce(badge, 'blue'),
    badge_until = greatest(badge_until, now() + interval '30 days') where id = auth.uid();
end $$;
revoke execute on function set_ban_for, lift_ban, claim_badge from public, anon;
grant execute on function set_ban_for, lift_ban, claim_badge to authenticated;

create table if not exists likes (
  post_id bigint references posts on delete cascade,
  user_id uuid default auth.uid() references profiles on delete cascade,
  primary key (post_id, user_id)
);
create table if not exists comments (
  id bigint generated always as identity primary key,
  post_id bigint not null references posts on delete cascade,
  author uuid not null default auth.uid() references profiles on delete cascade,
  body text not null check (char_length(body) between 1 and 280),
  created_at timestamptz not null default now()
);
alter table likes enable row level security;
alter table comments enable row level security;
drop policy if exists "see likes" on likes;
create policy "see likes" on likes for select to authenticated using (not_banned());
drop policy if exists "like" on likes;
create policy "like" on likes for insert to authenticated with check (user_id = auth.uid() and not_banned());
drop policy if exists "unlike" on likes;
create policy "unlike" on likes for delete to authenticated using (user_id = auth.uid());
drop policy if exists "see comments" on comments;
create policy "see comments" on comments for select to authenticated using (not_banned());
drop policy if exists "comment" on comments;
create policy "comment" on comments for insert to authenticated with check (author = auth.uid() and not_banned());
drop policy if exists "delete comment" on comments;
create policy "delete comment" on comments for delete to authenticated using (author = auth.uid()
  or exists (select 1 from profiles where id = auth.uid() and is_developer));
grant select, insert, delete on likes, comments to authenticated;
notify pgrst, 'reload schema';
