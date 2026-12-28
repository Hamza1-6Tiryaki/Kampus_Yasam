-- Görevli hesapları için @atauni.edu.tr + şifre ile kayıt ve giriş.
-- Eski görevli koduyla (public.staff_codes) giriş de geriye dönük çalışmayı sürdürür.

create table public.staff_accounts (
  email text primary key check (email ~ '^[^@[:space:]]+@atauni\.edu\.tr$'),
  password_salt text not null,
  password_hash text not null,
  created_at timestamptz not null default now()
);

alter table public.staff_accounts enable row level security;
revoke all on public.staff_accounts from public, anon, authenticated;

-- 'ok' ya da 'exists' döner.
create or replace function public.staff_register(p_email text, p_password text)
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
  if normalized !~ '^[^@[:space:]]+@atauni\.edu\.tr$' then
    raise exception 'Kurum e-postanı yaz: @atauni.edu.tr'
      using errcode = '22023';
  end if;
  if length(coalesce(p_password, '')) < 6 then
    raise exception 'Şifre en az 6 karakter olmalı.'
      using errcode = '22023';
  end if;
  if exists (select 1 from public.staff_accounts where email = normalized) then
    return 'exists';
  end if;

  salt := encode(
    sha256(convert_to(gen_random_uuid()::text || clock_timestamp()::text, 'UTF8')),
    'hex'
  );
  insert into public.staff_accounts (email, password_salt, password_hash)
  values (normalized, salt, public.student_password_hash(p_password, salt));

  insert into public.profiles (user_id, email, updated_at)
  values (me, normalized, now())
  on conflict (user_id) do update
    set email = excluded.email,
        updated_at = excluded.updated_at;

  insert into public.staff (user_id) values (me)
  on conflict (user_id) do nothing;
  return 'ok';
end $$;

-- Şifreli görevli hesabını veya eski görevli kodunu doğrular.
create or replace function public.staff_sign_in(p_email text, p_code text)
returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  normalized text := lower(btrim(coalesce(p_email, '')));
  acc record;
  found_label text;
begin
  if me is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  if normalized !~ '^[^@[:space:]]+@atauni\.edu\.tr$' then
    raise exception 'Kurum e-postanı yaz: @atauni.edu.tr'
      using errcode = '22023';
  end if;
  delete from public.staff_attempts where tried_at < now() - interval '15 minutes';
  if (select count(*) from public.staff_attempts where user_id = me) >= 5
     or (select count(*) from public.staff_attempts) >= 200 then
    return 'wait';
  end if;

  select password_salt, password_hash into acc
  from public.staff_accounts
  where email = normalized;
  if found
     and acc.password_hash = public.student_password_hash(p_code, acc.password_salt) then
    insert into public.profiles (user_id, email, updated_at)
    values (me, normalized, now())
    on conflict (user_id) do update
      set email = excluded.email,
          updated_at = excluded.updated_at;
    insert into public.staff (user_id) values (me)
    on conflict (user_id) do nothing;
    return 'ok';
  end if;

  select label into found_label from public.staff_codes
    where code_hash = public.staff_code_hash(p_code);
  if found_label is not null then
    insert into public.profiles (user_id, email, updated_at)
    values (me, normalized, now())
    on conflict (user_id) do update
      set email = excluded.email,
          updated_at = excluded.updated_at;
    insert into public.staff (user_id, code_label) values (me, found_label)
    on conflict (user_id) do nothing;
    return 'ok';
  end if;

  insert into public.staff_attempts (user_id) values (me);
  return 'wrong';
end $$;

revoke execute on function public.staff_register(text, text)
  from public, anon, authenticated;
grant execute on function public.staff_register(text, text) to authenticated;
