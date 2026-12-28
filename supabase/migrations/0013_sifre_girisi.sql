-- Öğrenci hesapları için şifreli kayıt ve giriş.
-- E-posta onay kodu gönderilmez; şifreler sunucuda tuzlu SHA-256 özetiyle
-- saklanır ve istemci tablolara doğrudan erişemez.

create table public.student_accounts (
  email text primary key check (email ~ '^[^@[:space:]]+@ogr\.atauni\.edu\.tr$'),
  password_salt text not null,
  password_hash text not null,
  created_at timestamptz not null default now()
);

create table public.student_login_attempts (
  user_id uuid not null,
  tried_at timestamptz not null default now()
);
create index student_login_attempts_time_idx
  on public.student_login_attempts (tried_at);

alter table public.student_accounts enable row level security;
alter table public.student_login_attempts enable row level security;
revoke all on public.student_accounts, public.student_login_attempts
  from public, anon, authenticated;

create or replace function public.student_password_hash(p_password text, p_salt text)
returns text
language sql immutable set search_path = '' as $$
  select encode(
    sha256(convert_to(coalesce(p_salt, '') || ':' || coalesce(p_password, ''), 'UTF8')),
    'hex'
  )
$$;

-- 'ok' ya da 'exists' döner.
create or replace function public.student_register(p_email text, p_password text)
returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  normalized text := lower(btrim(coalesce(p_email, '')));
  salt text;
begin
  if me is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  if normalized !~ '^[^@[:space:]]+@ogr\.atauni\.edu\.tr$' then
    raise exception 'Öğrenci e-postanı yaz: @ogr.atauni.edu.tr'
      using errcode = '22023';
  end if;
  if length(coalesce(p_password, '')) < 6 then
    raise exception 'Şifre en az 6 karakter olmalı.'
      using errcode = '22023';
  end if;
  if exists (select 1 from public.student_accounts where email = normalized) then
    return 'exists';
  end if;
  salt := encode(
    sha256(convert_to(gen_random_uuid()::text || clock_timestamp()::text, 'UTF8')),
    'hex'
  );
  insert into public.student_accounts (email, password_salt, password_hash)
  values (normalized, salt, public.student_password_hash(p_password, salt));

  insert into public.profiles (user_id, email, updated_at)
  values (me, normalized, now())
  on conflict (user_id) do update
    set email = excluded.email,
        updated_at = excluded.updated_at;
  return 'ok';
end $$;

-- 'ok', 'wrong' ya da 'wait' döner.
create or replace function public.student_sign_in(p_email text, p_password text)
returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  normalized text := lower(btrim(coalesce(p_email, '')));
  acc record;
begin
  if me is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  if normalized !~ '^[^@[:space:]]+@ogr\.atauni\.edu\.tr$' then
    raise exception 'Öğrenci e-postanı yaz: @ogr.atauni.edu.tr'
      using errcode = '22023';
  end if;
  delete from public.student_login_attempts
    where tried_at < now() - interval '15 minutes';
  if (select count(*) from public.student_login_attempts where user_id = me) >= 5
     or (select count(*) from public.student_login_attempts) >= 200 then
    return 'wait';
  end if;
  select password_salt, password_hash into acc
  from public.student_accounts
  where email = normalized;
  if not found
     or acc.password_hash <> public.student_password_hash(p_password, acc.password_salt) then
    insert into public.student_login_attempts (user_id) values (me);
    return 'wrong';
  end if;
  insert into public.profiles (user_id, email, updated_at)
  values (me, normalized, now())
  on conflict (user_id) do update
    set email = excluded.email,
        updated_at = excluded.updated_at;
  return 'ok';
end $$;

-- Şifresiz doğrudan profil e-postası yazma yolunu kapat.
revoke execute on function public.set_profile_email(text)
  from public, anon, authenticated;

revoke execute on function
  public.student_password_hash(text, text),
  public.student_register(text, text),
  public.student_sign_in(text, text)
from public, anon, authenticated;

grant execute on function
  public.student_register(text, text),
  public.student_sign_in(text, text)
to authenticated;
