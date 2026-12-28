-- Güvenlik ve oturum düzeltmeleri:
--  * Çıkıp aynı e-postayla yeniden giren öğrenci başvurularını kaybetmez.
--  * Giriş denemesi sınırı oturum ve hedef e-posta başınadır; kimse herkesi
--    kilitleyemez, tek hesaba da sınırsız şifre denenemez.
--  * İhbar fotoğrafı yalnızca gönderenin kendi depo klasöründeki dosyadır;
--    dış bağlantıyla görenlerin IP adresi toplanamaz.
--  * Yetkisi alınan görevli hesabı, eski bir kod girişiyle yetkili kalamaz.
--  * Kullanılmayan doğrudan okuma izni ve yayın kaldırılır.

-- 1) Başvurular kişiye (e-postaya) bağlıdır --------------------------------
create or replace function public.list_requests() returns table (
  id uuid, kind text, category text, place_id text, text text, status text,
  reply text, created_at timestamptz, is_mine boolean
)
language sql stable security definer set search_path = '' as $$
  select r.id, r.kind, r.category, r.place_id, r.text, r.status, r.reply,
         r.created_at,
         coalesce(public.person_key(r.created_by) = public.person_key(auth.uid()), false)
  from public.requests r
  where public.person_key(r.created_by) = public.person_key(auth.uid())
     or public.is_staff()
  order by r.status in ('done', 'declined'), r.created_at desc
  limit 200
$$;

-- 2) Giriş denemesi sınırı ---------------------------------------------------
alter table public.student_login_attempts add column email text not null default '';
alter table public.staff_attempts add column email text not null default '';
create index student_login_attempts_email_idx on public.student_login_attempts (email);
create index staff_attempts_email_idx on public.staff_attempts (email);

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
     or (select count(*) from public.student_login_attempts
         where email = normalized) >= 25 then
    return 'wait';
  end if;
  select password_salt, password_hash into acc
  from public.student_accounts
  where email = normalized;
  if not found
     or acc.password_hash <> public.student_password_hash(p_password, acc.password_salt) then
    insert into public.student_login_attempts (user_id, email) values (me, normalized);
    return 'wrong';
  end if;
  insert into public.profiles (user_id, email, updated_at)
  values (me, normalized, now())
  on conflict (user_id) do update
    set email = excluded.email,
        updated_at = excluded.updated_at;
  return 'ok';
end $$;

-- 'ok', 'pending', 'wrong' ya da 'wait' döner.
-- 4) Görevli satırı her girişte güncellenir: yetkisi alınan hesap, önceki bir
--    kod girişinden kalan satırla görevli kalamaz.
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
     or (select count(*) from public.staff_attempts where email = normalized) >= 25 then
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
      insert into public.staff_attempts (user_id, email) values (me, normalized);
      return 'wrong';
    end if;
  end if;
  insert into public.profiles (user_id, email, updated_at)
  values (me, normalized, now())
  on conflict (user_id) do update
    set email = excluded.email, updated_at = excluded.updated_at;
  insert into public.staff (user_id, code_label, account_email)
  values (me, found_label, acc.email)
  on conflict (user_id) do update
    set code_label = excluded.code_label, account_email = excluded.account_email;
  return 'ok';
end $$;

-- 3) İhbar fotoğrafı yalnızca kendi depo klasöründen ------------------------
create or replace function public.submit_report(
  p_type text, p_lat double precision, p_lng double precision,
  p_severity integer, p_nearest_edge_id text default null,
  p_photo_url text default null
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
  new_id uuid;
begin
  if p_photo_url is not null and p_photo_url !~ (
       '^https://[a-z0-9-]+\.supabase\.co/storage/v1/object/public/report-photos/'
       || me::text || '/[A-Za-z0-9_.-]+$') then
    raise exception 'İhbar fotoğrafı geçersiz.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.reports
      where created_by = me and created_at > now() - interval '10 minutes') >= 10 then
    raise exception 'Çok sık ihbar gönderdin, biraz bekle.' using errcode = 'P0001';
  end if;
  insert into public.reports (type, lat, lng, severity, nearest_edge_id,
      photo_url, created_by, expires_at, confirm_count)
  values (p_type, p_lat, p_lng, p_severity, p_nearest_edge_id, p_photo_url, me,
      now() + case when p_type = 'ringSighting' then interval '10 minutes'
                   else interval '4 hours' end, 1)
  returning id into new_id;
  insert into public.report_votes (report_id, user_id, still_there, voter_key)
  values (new_id, me, true, public.person_key(me));
  return new_id;
end $$;

-- 5) Kullanılmayan izinler ---------------------------------------------------
-- Etkinlikler yalnızca list_events() ile okunur.
revoke select on public.events from authenticated;
drop policy if exists "okuma" on public.events;

-- Mekân durumu bildirimi kalktı; canlı yayında da yer almasın.
do $yayin$
begin
  if exists (
    select 1 from pg_catalog.pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'place_pulses'
  ) then
    execute 'alter publication supabase_realtime drop table public.place_pulses';
  end if;
end $yayin$;

-- create or replace izinleri korur; yine de açıkça yinelenir.
revoke execute on function
  public.list_requests(),
  public.student_sign_in(text, text),
  public.staff_sign_in(text, text),
  public.submit_report(text, double precision, double precision, integer, text, text)
from public, anon, authenticated;
grant execute on function
  public.list_requests(),
  public.student_sign_in(text, text),
  public.staff_sign_in(text, text),
  public.submit_report(text, double precision, double precision, integer, text, text)
to authenticated;
