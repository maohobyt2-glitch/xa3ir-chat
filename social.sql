alter table profiles add column ring boolean not null default true;
grant update (ring) on profiles to authenticated;

create table follows (
  follower uuid not null default auth.uid() references profiles on delete cascade,
  followed uuid not null references profiles on delete cascade,
  primary key (follower, followed), check (follower <> followed)
);
create table posts (
  id bigint generated always as identity primary key,
  author uuid not null default auth.uid() references profiles on delete cascade,
  body text not null check (char_length(body) between 1 and 280),
  created_at timestamptz not null default now()
);
create function not_banned() returns boolean language sql stable security definer set search_path = public as $$
  select not exists (select 1 from profiles where id = auth.uid() and banned) $$;
create function are_friends(a uuid, b uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from follows where follower = a and followed = b)
     and exists (select 1 from follows where follower = b and followed = a) $$;

alter table follows enable row level security;
alter table posts enable row level security;
create policy "see follows" on follows for select to authenticated using (true);
create policy "follow" on follows for insert to authenticated with check (follower = auth.uid() and not_banned());
create policy "unfollow" on follows for delete to authenticated using (follower = auth.uid());
create policy "see posts" on posts for select to authenticated using (not_banned());
create policy "post" on posts for insert to authenticated with check (author = auth.uid() and not_banned());
create policy "delete post" on posts for delete to authenticated using (author = auth.uid()
  or exists (select 1 from profiles where id = auth.uid() and is_developer));
grant select, insert, delete on follows, posts to authenticated;

drop policy "send as self" on messages;
create policy "send as self" on messages for insert to authenticated
  with check (sender = auth.uid() and not_banned()
    and (group_id is null and are_friends(sender, receiver) or is_member(group_id)));

create function friends_only() returns trigger language plpgsql security definer set search_path = public as $$
declare o uuid;
begin
  select owner into o from groups where id = new.group_id;
  if new.user_id <> o and not are_friends(o, new.user_id) then raise exception 'friends only'; end if;
  return new;
end $$;
create trigger members_friends before insert on members for each row execute function friends_only();
