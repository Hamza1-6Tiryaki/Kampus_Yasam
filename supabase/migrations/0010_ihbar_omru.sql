-- Harita dolmasın: ihbar, doğrulandıkça yaşar; ilgilenilmeyen kendiliğinden düşer.
--  * Yeni ihbar 4 saat bekler (ring 10 dakika).
--  * 2 kişi doğrulayınca ve sonraki her "Hâlâ var"da süre 12 saate tazelenir.
--  * Aynı kişi art arda uzatamaz; araya başka birinin onayı girmelidir.

alter table public.report_votes add column voted_at timestamptz not null default now();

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

create or replace function public.vote_report(p_report_id uuid, p_still_there boolean)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
  my_key text := public.person_key(me);
  last_key text;
begin
  -- Satır kilidi: aynı anda gelen iki oy birbirini ezmez.
  perform 1 from public.reports
    where id = p_report_id and status = 'active' and expires_at > now()
    for update;
  if not found then
    raise exception 'Bu ihbar kapandı.' using errcode = 'P0002';
  end if;
  select voter_key into last_key from public.report_votes
    where report_id = p_report_id and still_there
    order by voted_at desc limit 1;
  update public.report_votes set still_there = p_still_there, voted_at = clock_timestamp()
    where report_id = p_report_id and user_id = me
    returning voter_key into my_key;
  if not found then
    insert into public.report_votes (report_id, user_id, still_there, voter_key, voted_at)
    values (p_report_id, me, p_still_there, public.person_key(me), clock_timestamp())
    on conflict (report_id, voter_key) do update
      set still_there = excluded.still_there, voted_at = excluded.voted_at
    returning voter_key into my_key;
  end if;
  update public.reports r set
    confirm_count = v.confirms,
    dismiss_count = v.dismisses,
    status = case when v.dismisses >= 2 then 'resolved' else r.status end,
    expires_at = case
      when p_still_there and v.confirms >= 2 and r.type <> 'ringSighting'
           and last_key is distinct from my_key
        then greatest(r.expires_at, now() + interval '12 hours')
      else r.expires_at end
  from (
    select count(*) filter (where still_there) as confirms,
           count(*) filter (where not still_there) as dismisses
    from public.report_votes where report_id = p_report_id
  ) v
  where r.id = p_report_id;
end $$;
