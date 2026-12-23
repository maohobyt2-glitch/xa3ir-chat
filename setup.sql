create table if not exists groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 30),
  owner uuid not null references profiles on delete cascade
);
create table if not exists members (
  group_id uuid references groups on delete cascade,
  user_id uuid references profiles on delete cascade,
  primary key (group_id, user_id)
);

create or replace function is_member(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from members where group_id = g and user_id = auth.uid())
$$;

alter table groups enable row level security;
alter table members enable row level security;
drop policy if exists "my groups" on groups;
create policy "my groups" on groups for select to authenticated using (is_member(id));
drop policy if exists "my members" on members;
create policy "my members" on members for select to authenticated using (is_member(group_id));
grant select on groups, members to authenticated;

create or replace function create_group(title text, users uuid[]) returns void
language plpgsql security definer set search_path = public as $$
declare g uuid;
begin
  if exists (select 1 from profiles where id = auth.uid() and banned) then raise exception 'banned'; end if;
  insert into groups (name, owner) values (title, auth.uid()) returning id into g;
  insert into members select g, u from unnest(users || auth.uid()) u on conflict do nothing;
end $$;

create or replace function add_members(g uuid, users uuid[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from groups join profiles p on p.id = owner
                 where groups.id = g and owner = auth.uid() and not p.banned) then
    raise exception 'not allowed';
  end if;
  insert into members select g, u from unnest(users) u on conflict do nothing;
end $$;

revoke execute on function is_member, create_group, add_members from public, anon;
grant execute on function is_member, create_group, add_members to authenticated;

alter table messages alter column receiver drop not null;
alter table messages add column if not exists group_id uuid references groups on delete cascade;
alter table messages drop constraint if exists one_target;
alter table messages add constraint one_target check ((receiver is null) <> (group_id is null));

drop policy if exists "read own chats" on messages;
drop policy if exists "read own chats" on messages;
create policy "read own chats" on messages for select to authenticated
  using ((group_id is null and auth.uid() in (sender, receiver) or is_member(group_id))
    and not exists (select 1 from profiles where id = auth.uid() and banned));
drop policy if exists "send as self" on messages;
drop policy if exists "send as self" on messages;
create policy "send as self" on messages for insert to authenticated
  with check (sender = auth.uid() and (group_id is null or is_member(group_id))
    and not exists (select 1 from profiles where id = auth.uid() and banned));
alter table profiles add column if not exists ring boolean not null default true;
grant update (ring) on profiles to authenticated;

create table if not exists follows (
  follower uuid not null default auth.uid() references profiles on delete cascade,
  followed uuid not null references profiles on delete cascade,
  primary key (follower, followed), check (follower <> followed)
);
create table if not exists posts (
  id bigint generated always as identity primary key,
  author uuid not null default auth.uid() references profiles on delete cascade,
  body text not null check (char_length(body) between 1 and 280),
  created_at timestamptz not null default now()
);
create or replace function not_banned() returns boolean language sql stable security definer set search_path = public as $$
  select not exists (select 1 from profiles where id = auth.uid() and banned) $$;
create or replace function are_friends(a uuid, b uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from follows where follower = a and followed = b)
     and exists (select 1 from follows where follower = b and followed = a) $$;

alter table follows enable row level security;
alter table posts enable row level security;
drop policy if exists "see follows" on follows;
create policy "see follows" on follows for select to authenticated using (true);
drop policy if exists "follow" on follows;
create policy "follow" on follows for insert to authenticated with check (follower = auth.uid() and not_banned());
drop policy if exists "unfollow" on follows;
create policy "unfollow" on follows for delete to authenticated using (follower = auth.uid());
drop policy if exists "see posts" on posts;
create policy "see posts" on posts for select to authenticated using (not_banned());
drop policy if exists "post" on posts;
create policy "post" on posts for insert to authenticated with check (author = auth.uid() and not_banned());
drop policy if exists "delete post" on posts;
create policy "delete post" on posts for delete to authenticated using (author = auth.uid()
  or exists (select 1 from profiles where id = auth.uid() and is_developer));
grant select, insert, delete on follows, posts to authenticated;

drop policy if exists "send as self" on messages;
drop policy if exists "send as self" on messages;
create policy "send as self" on messages for insert to authenticated
  with check (sender = auth.uid() and not_banned()
    and (group_id is null and are_friends(sender, receiver) or is_member(group_id)));

create or replace function friends_only() returns trigger language plpgsql security definer set search_path = public as $$
declare o uuid;
begin
  select owner into o from groups where id = new.group_id;
  if new.user_id <> o and not are_friends(o, new.user_id) then raise exception 'friends only'; end if;
  return new;
end $$;
drop trigger if exists members_friends on members;
create trigger members_friends before insert on members for each row execute function friends_only();

alter table posts add column if not exists image text check (image like 'https://lzrocesonykqnppqkedn.supabase.co/storage/v1/object/public/media/%');
alter table posts drop constraint if exists posts_body_check;
alter table posts add constraint posts_body_check check (char_length(body) <= 280 and (body <> '' or image is not null));
alter table messages add column if not exists audio text check (audio like 'https://lzrocesonykqnppqkedn.supabase.co/storage/v1/object/public/media/%');
alter table messages drop constraint if exists messages_body_check;
alter table messages add constraint messages_body_check check (char_length(body) <= 2001 and (body <> '' or image is not null or audio is not null));
update storage.buckets set allowed_mime_types = array['image/jpeg','image/png','image/webp','image/gif','audio/mp4'] where id = 'media';
