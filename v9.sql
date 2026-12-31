-- التسجيل بـ Gmail مع يوزر، والدخول باليوزر أو البريد
create extension if not exists pgcrypto with schema extensions;

-- اليوزر يأتي من شاشة التسجيل، والحسابات من النسخ القديمة تبقى كما هي
create or replace function new_user() returns trigger language plpgsql security definer set search_path = public as $$
declare
  u text := lower(new.raw_user_meta_data->>'username');
  chosen boolean := u is not null;
  stale uuid;
begin
  if not chosen then
    u := lower(split_part(new.email, '@', 1));
    -- حسابات Google: نحذف النقاط وغيرها ليكون اليوزر صالحاً
    if new.email not like '%@users.xa3ir.app' then
      u := left(regexp_replace(u, '[^a-z0-9_]', '', 'g'), 20);
      if length(u) < 3 then u := 'user_' || left(new.id::text, 4); end if;
    end if;
  elsif u !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'bad username';
  else
    -- حساب لم يؤكد بريده خلال 10 دقائق (مثلاً Gmail مكتوب خطأ) لا يحجز اليوزر
    select a.id into stale from profiles p join auth.users a on a.id = p.id
      where p.username = u and a.email_confirmed_at is null and a.created_at < now() - interval '10 minutes';
    if stale is not null then
      delete from profiles where id = stale;
      delete from auth.users where id = stale;
    end if;
  end if;
  if exists (select 1 from profiles where username = u) then
    if chosen or new.email like '%@users.xa3ir.app' then raise exception 'username taken'; end if;
    u := u || '_' || left(new.id::text, 4);
  end if;
  insert into profiles (id, name, username)
  values (new.id, left(coalesce(nullif(trim(new.raw_user_meta_data->>'name'), ''), u), 30), u);
  return new;
end $$;

-- الدخول باليوزر: لا يُعاد البريد إلا لمن يعرف كلمة المرور، مع 5 محاولات خاطئة كل ربع ساعة
create table if not exists login_tries (username text not null, at timestamptz not null default now());
create index if not exists login_tries_username on login_tries (username);
alter table login_tries enable row level security;
revoke all on login_tries from anon, authenticated;

create or replace function email_for_login(uname text, pw text) returns text
language plpgsql security definer set search_path = public as $$
declare found_email text;
begin
  if uname !~ '^[a-z0-9_]{1,40}$' then return null; end if;
  perform pg_advisory_xact_lock(hashtext(uname));
  delete from login_tries where at < now() - interval '15 minutes';
  if (select count(*) from login_tries where username = uname) >= 5 then raise exception 'too many tries'; end if;
  select a.email into found_email from profiles p join auth.users a on a.id = p.id
    where p.username = uname
    -- حسابات Google بلا كلمة مرور
    and case when a.encrypted_password like '$2%' then a.encrypted_password = extensions.crypt(pw, a.encrypted_password) else false end;
  if found_email is null then insert into login_tries (username) values (uname); end if;
  return found_email;
end $$;
revoke execute on function email_for_login from public;
grant execute on function email_for_login to anon, authenticated;

-- حماية: لا يُستبدل بريد حقيقي ببريد اليوزر الوهمي (مثلاً عند تغيير اليوزر)
create or replace function keep_real_email() returns trigger language plpgsql as $$
begin
  if old.email not like '%@users.xa3ir.app' and new.email like '%@users.xa3ir.app' then
    new.email := old.email;
  end if;
  return new;
end $$;
drop trigger if exists keep_real_email on auth.users;
create trigger keep_real_email before update of email on auth.users for each row execute function keep_real_email();

notify pgrst, 'reload schema';
