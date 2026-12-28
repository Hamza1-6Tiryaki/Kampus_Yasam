-- Yönetim paneli: görevli onayı, içerik kaldırma, kişi engelleme, duyuru.
--
-- İlk yöneticiyi oluşturmak için (SQL Editor'de; kod yalnızca bir kez gösterilir):
--   select public.create_admin_code('Ad Soyad');
-- Uygulamada: Hesabım > Yönetici girişi.
-- Yetkiyi geri almak için:
--   delete from public.admin_codes where label = 'Ad Soyad';

-- 1) Yönetici yetkisi -------------------------------------------------------
create table public.admin_codes (
  label text primary key check (length(label) between 1 and 80),
  code_hash text not null unique,
  created_at timestamptz not null default now()
);
create table public.admins (
  user_id uuid primary key references auth.users on delete cascade,
  code_label text not null references public.admin_codes (label)
    on update cascade on delete cascade
);
create table public.admin_attempts (
  user_id uuid not null,
  tried_at timestamptz not null default now()
);
create table public.admin_log (
  id bigint generated always as identity primary key,
  admin_label text not null,
  action text not null,
  created_at timestamptz not null default now()
);
-- Kişi anahtarı e-postadır; çıkıp yeniden girmek engeli kaldırmaz.
create table public.blocked_people (
  id uuid primary key default gen_random_uuid(),
  person_key text not null unique,
  reason text not null,
  created_at timestamptz not null default now()
);
create table public.announcements (
  id uuid primary key default gen_random_uuid(),
  text text not null check (length(text) between 3 and 160),
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
alter table public.admin_codes enable row level security;
alter table public.admins enable row level security;
alter table public.admin_attempts enable row level security;
alter table public.admin_log enable row level security;
alter table public.blocked_people enable row level security;
alter table public.announcements enable row level security;
revoke all on public.admin_codes, public.admins, public.admin_attempts,
  public.admin_log, public.blocked_people, public.announcements
  from public, anon, authenticated;

create function public.create_admin_code(p_label text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  raw text := upper(substr(encode(sha256(convert_to(
    gen_random_uuid()::text || gen_random_uuid()::text, 'UTF8')), 'hex'), 1, 16));
begin
  insert into public.admin_codes (label, code_hash)
  values (btrim(p_label), public.staff_code_hash(raw));
  return substr(raw, 1, 4) || '-' || substr(raw, 5, 4) || '-'
    || substr(raw, 9, 4) || '-' || substr(raw, 13, 4);
end $$;

create function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins where user_id = auth.uid())
$$;

-- 'ok', 'wrong' ya da 'wait'. Sınır oturum başınadır: başkasını kilitlemez,
-- 16 haneli rastgele kod da denemeyle bulunamaz.
create function public.admin_sign_in(p_code text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  found_label text;
begin
  if me is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  delete from public.admin_attempts where tried_at < now() - interval '15 minutes';
  if (select count(*) from public.admin_attempts where user_id = me) >= 5 then
    return 'wait';
  end if;
  select label into found_label from public.admin_codes
    where code_hash = public.staff_code_hash(p_code);
  if found_label is null then
    insert into public.admin_attempts (user_id) values (me);
    return 'wrong';
  end if;
  insert into public.admins (user_id, code_label) values (me, found_label)
  on conflict (user_id) do update set code_label = excluded.code_label;
  return 'ok';
end $$;

create function public.admin_sign_out() returns void
language sql security definer set search_path = '' as $$
  delete from public.admins where user_id = auth.uid()
$$;

create function public.require_admin() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then
    raise exception 'Bu işlem için yönetici olmalısın.' using errcode = '42501';
  end if;
end $$;

create function public.log_admin(p_action text) returns void
language sql security definer set search_path = '' as $$
  insert into public.admin_log (admin_label, action)
  select code_label, left(p_action, 200) from public.admins where user_id = auth.uid()
$$;

-- 2) Görevli kaydı yönetici onayı ister -------------------------------------
-- Önceden kayıt olan herkes görevli sayılıyordu; hepsi onaya düşer.
-- Görevli koduyla girenler ve panelden eklenenler etkilenmez.
alter table public.staff_accounts add column approved boolean not null default false;
alter table public.staff add column account_email text
  references public.staff_accounts (email) on update cascade on delete cascade;
delete from public.staff s
  using public.profiles p, public.staff_accounts a
  where p.user_id = s.user_id and a.email = p.email and s.code_label is null;

-- 'pending' ya da 'exists' döner.
create or replace function public.staff_register(p_email text, p_password text)
returns text
language plpgsql security definer set search_path = '' as $$
declare
  normalized text := lower(btrim(coalesce(p_email, '')));
  salt text;
begin
  if auth.uid() is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  if normalized !~ '^[^@[:space:]]+@atauni\.edu\.tr$' then
    raise exception 'Kurum e-postanı yaz: @atauni.edu.tr' using errcode = '22023';
  end if;
  if length(coalesce(p_password, '')) < 6 then
    raise exception 'Şifre en az 6 karakter olmalı.' using errcode = '22023';
  end if;
  if exists (select 1 from public.staff_accounts where email = normalized) then
    return 'exists';
  end if;
  salt := encode(sha256(convert_to(
    gen_random_uuid()::text || clock_timestamp()::text, 'UTF8')), 'hex');
  insert into public.staff_accounts (email, password_salt, password_hash)
  values (normalized, salt, public.student_password_hash(p_password, salt));
  return 'pending';
end $$;

-- 'ok', 'pending', 'wrong' ya da 'wait' döner.
create or replace function public.staff_sign_in(p_email text, p_code text)
returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  normalized text := lower(btrim(coalesce(p_email, '')));
  acc public.staff_accounts;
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
  select * into acc from public.staff_accounts where email = normalized;
  if found and acc.password_hash =
      public.student_password_hash(p_code, acc.password_salt) then
    if not acc.approved then
      return 'pending';
    end if;
  else
    acc.email := null;
    select label into found_label from public.staff_codes
      where code_hash = public.staff_code_hash(p_code);
    if found_label is null then
      insert into public.staff_attempts (user_id) values (me);
      return 'wrong';
    end if;
  end if;
  insert into public.profiles (user_id, email, updated_at)
  values (me, normalized, now())
  on conflict (user_id) do update
    set email = excluded.email, updated_at = excluded.updated_at;
  insert into public.staff (user_id, code_label, account_email)
  values (me, found_label, acc.email)
  on conflict (user_id) do nothing;
  return 'ok';
end $$;

create function public.admin_set_staff(p_email text, p_action text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  if p_action not in ('approve', 'revoke', 'delete') then
    raise exception 'Geçersiz işlem.' using errcode = 'P0001';
  end if;
  if p_action = 'delete' then
    delete from public.staff_accounts where email = p_email;
  else
    update public.staff_accounts set approved = p_action = 'approve' where email = p_email;
  end if;
  if not found then
    raise exception 'Görevli bulunamadı.' using errcode = 'P0002';
  end if;
  if p_action = 'revoke' then
    delete from public.staff where account_email = p_email;
  end if;
  perform public.log_admin(case p_action when 'approve' then 'Görevli onaylandı: '
    when 'revoke' then 'Görevli yetkisi alındı: ' else 'Görevli kaydı silindi: ' end || p_email);
end $$;

-- 3) Engellenen kişi okur ama yazamaz ---------------------------------------
create or replace function public.require_user() returns uuid
language plpgsql stable set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  if exists (select 1 from public.blocked_people
             where person_key = public.person_key(me)) then
    raise exception 'Hesabın yönetici tarafından engellendi.' using errcode = '42501';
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

-- 4) İçerik denetimi --------------------------------------------------------
create function public.admin_content() returns table (
  kind text, id uuid, title text, detail text, place_id text,
  image_url text, author uuid, created_at timestamptz
)
language sql stable security definer set search_path = '' as $$
  select 'event', e.id, e.title, e.organizer || case when e.description = '' then ''
      else ' · ' || e.description end, e.place_id, e.image_url, e.created_by, e.created_at
    from public.events e where e.ends_at > now()
  union all
  select 'review', r.id, r.rating || '/5', r.text, r.place_id, null, r.created_by, r.created_at
    from public.reviews r
  union all
  select 'report', r.id, r.type, r.confirm_count || ' onay · şiddet ' || r.severity || '/5',
      null, r.photo_url, r.created_by, r.created_at
    from public.reports r where r.status = 'active' and r.expires_at > now()
  union all
  select 'card', c.id, c.masked_name, c.delivery_note, c.found_place_id, null,
      c.created_by, c.created_at
    from public.lost_cards c where c.created_at > now() - interval '30 days'
$$;

-- Kaldırılan ihbar "çözüldü" sayılmaz, satırı silinir: sahte ihbara puan yok.
create function public.admin_remove(p_kind text, p_id uuid, p_block boolean default false)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  item record;
  target text;
begin
  perform public.require_admin();
  select * into item from public.admin_content() c where c.kind = p_kind and c.id = p_id;
  if not found then
    raise exception 'Bu içerik zaten kaldırılmış.' using errcode = 'P0002';
  end if;
  if p_block then
    target := public.person_key(item.author);
    if target is null then
      raise exception 'Ekleyen hesap silinmiş.' using errcode = 'P0001';
    end if;
    if exists (select 1 from public.admins a where public.person_key(a.user_id) = target)
       or exists (select 1 from public.staff s where public.person_key(s.user_id) = target) then
      raise exception 'Yönetici ya da görevli engellenemez; önce yetkisini al.'
        using errcode = 'P0001';
    end if;
    insert into public.blocked_people (person_key, reason)
    values (target, left(item.title || ': ' || item.detail, 120))
    on conflict (person_key) do nothing;
  end if;
  delete from public.events where p_kind = 'event' and id = p_id;
  delete from public.reviews where p_kind = 'review' and id = p_id;
  delete from public.reports where p_kind = 'report' and id = p_id;
  delete from public.lost_cards where p_kind = 'card' and id = p_id;
  perform public.log_admin(case p_kind when 'event' then 'Etkinlik' when 'review' then 'Yorum'
    when 'report' then 'İhbar' else 'Kayıp kart' end || ' kaldırıldı: ' || item.title
    || case when p_block then ' (ekleyen engellendi)' else '' end);
end $$;

create function public.admin_unblock(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  delete from public.blocked_people where id = p_id;
  perform public.log_admin('Bir kişinin engeli kaldırıldı');
end $$;

-- 5) Duyuru -----------------------------------------------------------------
-- Aynı anda tek duyuru vardır; boş metin duyuruyu kaldırır.
create function public.admin_announce(p_text text, p_hours integer) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  if btrim(coalesce(p_text, '')) <> '' and p_hours not between 1 and 168 then
    raise exception 'Duyuru 1 saat ile 7 gün arasında kalabilir.' using errcode = 'P0001';
  end if;
  delete from public.announcements where true;
  if btrim(coalesce(p_text, '')) = '' then
    perform public.log_admin('Duyuru kaldırıldı');
    return;
  end if;
  insert into public.announcements (text, expires_at)
  values (btrim(p_text), now() + make_interval(hours => p_hours));
  perform public.log_admin('Duyuru: ' || btrim(p_text));
end $$;

create function public.active_announcement() returns table (
  id uuid, text text, expires_at timestamptz
)
language sql stable security definer set search_path = '' as $$
  select a.id, a.text, a.expires_at from public.announcements a
  where a.expires_at > now() order by a.created_at desc limit 1
$$;

-- 6) Panelin bütün verisi ---------------------------------------------------
create function public.admin_overview() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_admin();
  return jsonb_build_object(
    'members', (select count(distinct lower(email)) from public.profiles),
    'activeReports', (select count(*) from public.reports
      where status = 'active' and expires_at > now()),
    'unverifiedReports', (select count(*) from public.reports
      where status = 'active' and expires_at > now() and confirm_count < 2),
    'weekReports', (select count(*) from public.reports
      where created_at > now() - interval '7 days'),
    'openRequests', (select count(*) from public.requests
      where status in ('received', 'inReview')),
    'events', (select count(*) from public.events where ends_at > now()),
    'lostCards', (select count(*) from public.lost_cards
      where created_at > now() - interval '30 days'),
    'staff', coalesce((select jsonb_agg(jsonb_build_object('email', email,
        'approved', approved, 'createdAt', created_at) order by approved, created_at)
      from public.staff_accounts), '[]'),
    'content', coalesce((select jsonb_agg(jsonb_build_object('kind', c.kind, 'id', c.id,
        'title', c.title, 'detail', c.detail, 'placeId', c.place_id,
        'imageUrl', c.image_url, 'createdAt', c.created_at) order by c.created_at desc)
      from (select * from public.admin_content() order by created_at desc limit 200) c), '[]'),
    'blocked', coalesce((select jsonb_agg(jsonb_build_object('id', id,
        'person', case when person_key like '%@%' then person_key else 'E-postasız hesap' end,
        'reason', reason, 'createdAt', created_at) order by created_at desc)
      from public.blocked_people), '[]'),
    'log', coalesce((select jsonb_agg(jsonb_build_object('admin', l.admin_label,
        'action', l.action, 'createdAt', l.created_at) order by l.id desc)
      from (select * from public.admin_log order by id desc limit 30) l), '[]')
  );
end $$;

revoke execute on function
  public.create_admin_code(text), public.is_admin(), public.admin_sign_in(text),
  public.admin_sign_out(), public.require_admin(), public.log_admin(text),
  public.admin_set_staff(text, text), public.admin_content(),
  public.admin_remove(text, uuid, boolean), public.admin_unblock(uuid),
  public.admin_announce(text, integer), public.active_announcement(),
  public.admin_overview()
from public, anon, authenticated;
grant execute on function
  public.is_admin(), public.admin_sign_in(text), public.admin_sign_out(),
  public.admin_set_staff(text, text), public.admin_remove(text, uuid, boolean),
  public.admin_unblock(uuid), public.admin_announce(text, integer),
  public.active_announcement(), public.admin_overview()
to authenticated;
