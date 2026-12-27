-- Kampüs Puanı & 3 temel rozet + "Bugün yemekhaneye gideceğim" israf önleme sayacı.
-- Tüm kurallar sunucuda uygulanır; istemci tablolara doğrudan yazamaz.

-- 1. Yemekhane günlük katılım sayacı (kişi/e-posta + UTC gün başına tekil)
create table public.dining_attendance (
  place_id text not null check (place_id ~ '^[a-z0-9_]{1,64}$'),
  attend_date date not null default (now() at time zone 'utc')::date,
  voter_key text not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (place_id, attend_date, voter_key)
);
create index dining_attendance_day_idx
  on public.dining_attendance (attend_date, place_id);

alter table public.dining_attendance enable row level security;
revoke all on public.dining_attendance from public, anon, authenticated;

-- 2. Mekân durumu bildirim kaydı (Kampüs Rehberi rozeti & +10 puan hesabı için)
create table public.place_pulse_events (
  id uuid primary key default gen_random_uuid(),
  place_id text not null check (place_id ~ '^[a-z0-9_]{1,64}$'),
  voter_key text not null,
  created_at timestamptz not null default now()
);
create index place_pulse_events_voter_idx
  on public.place_pulse_events (voter_key, created_at desc);

alter table public.place_pulse_events enable row level security;
revoke all on public.place_pulse_events from public, anon, authenticated;

-- submit_pulse her geçerli nabız bildirimini place_pulse_events içine de işler.
create or replace function public.submit_pulse(
  p_place_id text, p_occupancy_percent integer default null,
  p_has_free_outlets boolean default null, p_is_quiet boolean default null,
  p_queue_minutes integer default null
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
begin
  insert into public.place_pulses values (p_place_id, p_occupancy_percent,
      p_has_free_outlets, p_is_quiet, p_queue_minutes, now())
  on conflict (place_id) do update set
    occupancy_percent = excluded.occupancy_percent,
    has_free_outlets = excluded.has_free_outlets,
    is_quiet = excluded.is_quiet,
    queue_minutes = excluded.queue_minutes,
    updated_at = excluded.updated_at;
  insert into public.place_pulse_events (place_id, voter_key)
  values (p_place_id, public.person_key(me));
end $$;

-- Bugünkü (UTC) yemekhane katılım sayılarını ve kullanıcının işaretleyip
-- işaretlemediğini toplu döner (kişisel veri / voter_key dışarı çıkmaz).
create or replace function public.dining_attendance_today()
returns table (
  place_id text,
  attend_count integer,
  me_attending boolean
)
language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  my_key text := case when me is not null then public.person_key(me) else '' end;
  today_utc date := (now() at time zone 'utc')::date;
begin
  if me is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  return query
  select
    da.place_id,
    count(*)::integer as attend_count,
    bool_or(da.voter_key = my_key) as me_attending
  from public.dining_attendance da
  where da.attend_date = today_utc
  group by da.place_id;
end $$;

-- "Bugün yemekhaneye gideceğim" kaydı: aynı kişi aynı UTC gününde 1 kez sayılır.
create or replace function public.mark_dining_attendance(p_place_id text)
returns integer
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
  my_key text := public.person_key(me);
  today_utc date := (now() at time zone 'utc')::date;
  total_count integer;
begin
  insert into public.dining_attendance (place_id, attend_date, voter_key, user_id)
  values (p_place_id, today_utc, my_key, me)
  on conflict (place_id, attend_date, voter_key) do nothing;

  select count(*)::integer into total_count
  from public.dining_attendance
  where place_id = p_place_id and attend_date = today_utc;

  return coalesce(total_count, 0);
end $$;

-- Kullanıcının anlık Kampüs Puanı ve 3 rozet sayaçları (AppConfig sabitleriyle birebir:
-- ihbar +20, onay +5, nabız +10, yorum +15, görevli çözümü bonusu +30).
create or replace function public.my_gamification_stats()
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  my_key text;
  v_total_reports integer := 0;
  v_hazard_reports integer := 0;
  v_confirm_votes integer := 0;
  v_place_pulses integer := 0;
  v_reviews integer := 0;
  v_staff_resolved integer := 0;
  v_points integer := 0;
begin
  if me is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  my_key := public.person_key(me);

  select
    count(*)::integer,
    count(*) filter (where r.type <> 'ringSighting')::integer,
    count(*) filter (where r.status = 'resolved' and r.dismiss_count < 2)::integer
  into v_total_reports, v_hazard_reports, v_staff_resolved
  from public.reports r
  where public.person_key(r.created_by) = my_key;

  select count(*)::integer into v_confirm_votes
  from public.report_votes v
  join public.reports r on r.id = v.report_id
  where v.voter_key = my_key
    and v.still_there = true
    and public.person_key(r.created_by) <> my_key;

  select count(*)::integer into v_place_pulses
  from public.place_pulse_events e
  where e.voter_key = my_key;

  select count(*)::integer into v_reviews
  from public.reviews rev
  where public.person_key(rev.created_by) = my_key;

  v_points := (v_total_reports * 20)
            + (v_confirm_votes * 5)
            + (v_place_pulses * 10)
            + (v_reviews * 15)
            + (v_staff_resolved * 30);

  return jsonb_build_object(
    'points', v_points,
    'hazardReportCount', v_hazard_reports,
    'totalReportCount', v_total_reports,
    'confirmVoteCount', v_confirm_votes,
    'placePulseCount', v_place_pulses,
    'reviewCount', v_reviews,
    'staffResolvedBonusCount', v_staff_resolved
  );
end $$;

revoke execute on function
  public.dining_attendance_today(),
  public.mark_dining_attendance(text),
  public.my_gamification_stats()
from public, anon;

grant execute on function
  public.dining_attendance_today(),
  public.mark_dining_attendance(text),
  public.my_gamification_stats()
to authenticated;

alter publication supabase_realtime add table public.dining_attendance;
