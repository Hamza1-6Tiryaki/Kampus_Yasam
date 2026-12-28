-- Yönetici artık kodla değil, e-posta ve şifreyle girer.
--
-- Hesap oluşturmak ya da şifresini değiştirmek için (SQL Editor'de, noktaların
-- yerine kendi e-postanı ve en az 8 karakterlik şifreni yaz):
--   select public.create_admin('...', '...');
-- Hesabı silmek için:
--   delete from public.admin_accounts where email = '...';

drop function public.create_admin_code(text);
drop function public.admin_sign_in(text);
delete from public.admins;
alter table public.admins drop constraint admins_code_label_fkey;
drop table public.admin_codes;

create table public.admin_accounts (
  email text primary key check (email ~ '^[^@[:space:]]+@[^@[:space:]]+$'),
  password_salt text not null,
  password_hash text not null,
  created_at timestamptz not null default now()
);
alter table public.admin_accounts enable row level security;
revoke all on public.admin_accounts from public, anon, authenticated;

alter table public.admins rename column code_label to account_email;
alter table public.admins add foreign key (account_email)
  references public.admin_accounts (email) on update cascade on delete cascade;
alter table public.admin_attempts add column email text not null default '';

-- Bilerek yavaş: şifre özeti sızsa bile deneyerek bulmak pahalı olsun.
create function public.slow_password_hash(p_password text, p_salt text) returns text
language plpgsql immutable set search_path = '' as $$
declare
  salt bytea := convert_to(p_salt, 'UTF8');
  h bytea := sha256(salt || convert_to(coalesce(p_password, ''), 'UTF8'));
begin
  for i in 1..50000 loop
    h := sha256(h || salt);
  end loop;
  return encode(h, 'hex');
end $$;

create function public.create_admin(p_email text, p_password text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  normalized text := lower(btrim(p_email));
  salt text := gen_random_uuid()::text || gen_random_uuid()::text;
begin
  if length(coalesce(p_password, '')) < 8 then
    raise exception 'Yönetici şifresi en az 8 karakter olmalı.';
  end if;
  insert into public.admin_accounts (email, password_salt, password_hash)
  values (normalized, salt, public.slow_password_hash(p_password, salt))
  on conflict (email) do update
    set password_salt = excluded.password_salt, password_hash = excluded.password_hash;
  -- Şifre değişince açık oturumlar da düşer.
  delete from public.admins where account_email = normalized;
  return 'Yönetici hazır: ' || normalized;
end $$;

-- 'ok', 'wrong' ya da 'wait' döner.
create function public.admin_sign_in(p_email text, p_password text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  normalized text := lower(btrim(coalesce(p_email, '')));
  acc public.admin_accounts;
begin
  if me is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  delete from public.admin_attempts where tried_at < now() - interval '15 minutes';
  if (select count(*) from public.admin_attempts where user_id = me) >= 5
     or (select count(*) from public.admin_attempts where email = normalized) >= 50 then
    return 'wait';
  end if;
  select * into acc from public.admin_accounts where email = normalized;
  -- Hesap yoksa da özet hesaplanır; süreden hesabın varlığı anlaşılmaz.
  if public.slow_password_hash(p_password, coalesce(acc.password_salt, 'yok'))
       is distinct from acc.password_hash then
    insert into public.admin_attempts (user_id, email) values (me, normalized);
    return 'wrong';
  end if;
  insert into public.admins (user_id, account_email) values (me, normalized)
  on conflict (user_id) do update set account_email = excluded.account_email;
  return 'ok';
end $$;

create or replace function public.log_admin(p_action text) returns void
language sql security definer set search_path = '' as $$
  insert into public.admin_log (admin_label, action)
  select account_email, left(p_action, 200) from public.admins where user_id = auth.uid()
$$;

revoke execute on function
  public.slow_password_hash(text, text), public.create_admin(text, text),
  public.admin_sign_in(text, text), public.log_admin(text)
from public, anon, authenticated;
grant execute on function public.admin_sign_in(text, text) to authenticated;
