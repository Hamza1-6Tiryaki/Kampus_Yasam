-- Kampüs Puanı ve 3 temel rozet için sunucu hesaplaması.
-- İstemci puan tablosuna doğrudan yazamaz; tüm puanlar gerçek katkılardan
-- (ihbar, doğrulama oyu, mekân durumu, yorum ve görevli çözümü) türetilir.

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

create or replace function public.submit_pulse(
  p_place_id text, p_occupancy_percent integer default null,
  p_has_free_outlets boolean default null, p_is_quiet boolean default null,
  p_queue_minutes integer default null
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
  my_key text := public.person_key(me);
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
  values (p_place_id, my_key);
end $$;

create or replace function public.my_gamification_stats() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  my_key text;
  v_total_reports integer := 0;
  v_hazard_reports integer := 0;
  v_staff_bonus integer := 0;
  v_confirm_votes integer := 0;
  v_pulses integer := 0;
  v_reviews integer := 0;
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
  into v_total_reports, v_hazard_reports, v_staff_bonus
  from public.reports r
  where r.created_by = me or public.person_key(r.created_by) = my_key;

  select count(*)::integer
  into v_confirm_votes
  from public.report_votes rv
  join public.reports r on r.id = rv.report_id
  where (rv.user_id = me or rv.voter_key = my_key)
    and rv.still_there = true
    and r.created_by <> me
    and public.person_key(r.created_by) <> my_key;

  select count(*)::integer
  into v_pulses
  from public.place_pulse_events e
  where e.voter_key = my_key;

  select count(*)::integer
  into v_reviews
  from public.reviews rev
  where rev.created_by = me or public.person_key(rev.created_by) = my_key;

  v_points :=
    v_total_reports * 20
    + v_confirm_votes * 5
    + v_pulses * 10
    + v_reviews * 15
    + v_staff_bonus * 30;

  return jsonb_build_object(
    'userId', me::text,
    'points', v_points,
    'hazardReportCount', v_hazard_reports,
    'totalReportCount', v_total_reports,
    'confirmVoteCount', v_confirm_votes,
    'placePulseCount', v_pulses,
    'reviewCount', v_reviews,
    'staffResolvedBonusCount', v_staff_bonus
  );
end $$;

revoke execute on function public.my_gamification_stats() from public, anon;
grant execute on function public.my_gamification_stats() to authenticated;
