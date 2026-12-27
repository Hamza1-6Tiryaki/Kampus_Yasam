-- E-posta onay kodu göndermeden üniversite e-postasını profil tablosunda tutar.
-- Uygulama anonim oturum açar ve e-postayı public.set_profile_email ile kaydeder.

create table public.profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  email text not null check (lower(email) ~ '^[^@[:space:]]+@(ogr\.)?atauni\.edu\.tr$'),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Kullanıcı yalnızca kendi profil e-postasını okuyabilir; doğrudan yazamaz.
create policy "kendi_profilini_oku" on public.profiles
  for select to authenticated
  using (user_id = auth.uid());

revoke all on public.profiles from public, anon, authenticated;
grant select (user_id, email, updated_at) on public.profiles to authenticated;

create or replace function public.set_profile_email(p_email text)
returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  normalized text := lower(btrim(coalesce(p_email, '')));
begin
  if me is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  if normalized !~ '^[^@[:space:]]+@(ogr\.)?atauni\.edu\.tr$' then
    raise exception 'Üniversite e-postanı yaz: @ogr.atauni.edu.tr ya da @atauni.edu.tr'
      using errcode = '22023';
  end if;
  insert into public.profiles (user_id, email, updated_at)
  values (me, normalized, now())
  on conflict (user_id) do update
    set email = excluded.email,
        updated_at = excluded.updated_at;
  return normalized;
end $$;

revoke execute on function public.set_profile_email(text) from public, anon;
grant execute on function public.set_profile_email(text) to authenticated;

-- İhbar, oy, mekân durumu ve yorum için profil e-postası (veya görevli/eski hesap) gerekir.
create or replace function public.require_user() returns uuid
language plpgsql stable set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  if not exists (select 1 from public.staff where user_id = me)
     and not exists (
       select 1 from public.profiles
       where user_id = me and lower(email) ~ '^[^@[:space:]]+@(ogr\.)?atauni\.edu\.tr$'
     )
     and not exists (
       select 1 from auth.users
       where id = me and lower(email) ~ '^[^@[:space:]]+@(ogr\.)?atauni\.edu\.tr$'
     ) then
    raise exception 'Bunun için üniversite e-postanı profiline eklemelisin.'
      using errcode = '42501';
  end if;
  return me;
end $$;

revoke execute on function public.require_user() from public, anon, authenticated;

-- Ekip paneli görünümü artık öncelikle public.profiles içindeki profil e-postasını gösterir.
create or replace view public.kullanicilar as
select
  coalesce(nullif(p.email, ''), nullif(u.email, ''), nullif(u.email_change, '')) as eposta,
  case
    when nullif(p.email, '') is not null or nullif(u.email, '') is not null then 'üye'
    when nullif(u.email_change, '') is not null then 'e-posta onayı bekliyor'
    else 'misafir'
  end as durum,
  exists (select 1 from public.staff s where s.user_id = u.id) as gorevli,
  (select count(*) from public.reports r where r.created_by = u.id) as ihbar_sayisi,
  u.created_at as kayit_zamani,
  u.last_sign_in_at as son_giris,
  u.id as kullanici_id
from auth.users u
left join public.profiles p on p.user_id = u.id
order by u.created_at desc;

revoke all on public.kullanicilar from public, anon, authenticated;
