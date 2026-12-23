create table if not exists reels (
  id bigint generated always as identity primary key,
  author uuid not null default auth.uid() references profiles on delete cascade,
  url text not null check (url like 'https://lzrocesonykqnppqkedn.supabase.co/storage/v1/object/public/reels/' || author || '/%'),
  status text not null default 'pending' check (status in ('pending','ok','rejected')),
  created_at timestamptz not null default now()
);
alter table reels enable row level security;
drop policy if exists "see reels" on reels;
create policy "see reels" on reels for select to authenticated using (not_banned()
  and (author = auth.uid() or is_dev() or status = 'ok' and not is_banned(author)));
drop policy if exists "add reel" on reels;
create policy "add reel" on reels for insert to authenticated with check (author = auth.uid() and not_banned());
drop policy if exists "delete reel" on reels;
create policy "delete reel" on reels for delete to authenticated using (author = auth.uid() or is_dev());
revoke insert, update on reels from anon, authenticated;
grant select, delete on reels to authenticated;
grant insert (url) on reels to authenticated;
grant select, update on reels to service_role;

create or replace function review_reel(reel bigint) returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_dev() then raise exception 'not allowed'; end if;
  update reels set status = 'ok' where id = reel;
end $$;
revoke execute on function review_reel from public, anon;
grant execute on function review_reel to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('reels', 'reels', true, 15728640, array['video/mp4']) on conflict (id) do nothing;
drop policy if exists "upload own reel" on storage.objects;
create policy "upload own reel" on storage.objects for insert to authenticated
  with check (bucket_id = 'reels' and (storage.foldername(name))[1] = auth.uid()::text and public.not_banned());
notify pgrst, 'reload schema';
