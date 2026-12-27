-- Görevli girişi: kurum e-postası + kişiye özel görevli kodu.
--
-- Kod üretmek için (SQL Editor'de; kod yalnızca bir kez gösterilir):
--   select public.create_staff_code('Ad Soyad');
-- Yetkiyi geri almak için:
--   delete from public.staff_codes where label = 'Ad Soyad';

create table public.staff_codes (
  label text primary key check (length(label) between 1 and 80),
  code_hash text not null unique,
  created_at timestamptz not null default now()
);
create table public.staff_attempts (
  user_id uuid not null,
  tried_at timestamptz not null default now()
);
create index staff_attempts_time_idx on public.staff_attempts (tried_at);

alter table public.staff_codes enable row level security;
alter table public.staff_attempts enable row level security;
revoke all on public.staff_codes, public.staff_attempts from public, anon, authenticated;

-- Kod silinince o kodla girenlerin yetkisi de düşer. Panelden eklenenler kalır.
alter table public.staff add column code_label text
  references public.staff_codes (label) on update cascade on delete cascade;

create or replace function public.staff_code_hash(p_code text) returns text
language sql immutable set search_path = '' as $$
  select encode(sha256(convert_to(
    upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')), 'UTF8')), 'hex')
$$;

create or replace function public.create_staff_code(p_label text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  raw text := upper(substr(encode(sha256(convert_to(
    gen_random_uuid()::text || gen_random_uuid()::text, 'UTF8')), 'hex'), 1, 12));
begin
  insert into public.staff_codes (label, code_hash)
  values (btrim(p_label), public.staff_code_hash(raw));
  return substr(raw, 1, 4) || '-' || substr(raw, 5, 4) || '-' || substr(raw, 9, 4);
end $$;

-- 'ok', 'wrong' ya da 'wait' döner; hata fırlatılsaydı deneme kaydı silinirdi.
create or replace function public.staff_sign_in(p_email text, p_code text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  normalized text := lower(btrim(coalesce(p_email, '')));
  found_label text;
begin
  if me is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  if normalized !~ '^[^@[:space:]]+@atauni\.edu\.tr$' then
    raise exception 'Kurum e-postanı yaz: @atauni.edu.tr' using errcode = '22023';
  end if;
  delete from public.staff_attempts where tried_at < now() - interval '15 minutes';
  if (select count(*) from public.staff_attempts where user_id = me) >= 5
     or (select count(*) from public.staff_attempts) >= 200 then
    return 'wait';
  end if;
  select label into found_label from public.staff_codes
    where code_hash = public.staff_code_hash(p_code);
  if found_label is null then
    insert into public.staff_attempts (user_id) values (me);
    return 'wrong';
  end if;
  insert into public.profiles (user_id, email, updated_at)
  values (me, normalized, now())
  on conflict (user_id) do update
    set email = excluded.email, updated_at = excluded.updated_at;
  insert into public.staff (user_id, code_label) values (me, found_label)
  on conflict (user_id) do nothing;
  return 'ok';
end $$;

revoke execute on function public.staff_code_hash(text), public.create_staff_code(text),
  public.staff_sign_in(text, text) from public, anon, authenticated;
grant execute on function public.staff_sign_in(text, text) to authenticated;
