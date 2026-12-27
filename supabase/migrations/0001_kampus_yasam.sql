-- Kampüs Yaşam veritabanı. Supabase panelinde SQL Editor'e yapıştırıp çalıştır.
-- İstemci tablolara doğrudan yazamaz; her yazma aşağıdaki fonksiyonlardan geçer.

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  type text not null check (type in ('ice', 'icicle', 'fault', 'ringSighting')),
  -- Kampüs ve yakın çevresi
  lat double precision not null check (lat between 39.87 and 39.93),
  lng double precision not null check (lng between 41.20 and 41.29),
  severity smallint not null check (severity between 1 and 5),
  nearest_edge_id text check (length(nearest_edge_id) <= 64),
  photo_url text check (photo_url like 'https://%' and length(photo_url) <= 500),
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  confirm_count integer not null default 0,
  dismiss_count integer not null default 0,
  status text not null default 'active' check (status in ('active', 'resolved'))
);
create index reports_active_idx on public.reports (expires_at) where status = 'active';

-- Kullanıcı başına tek oy: birincil anahtar bunu garanti eder.
create table public.report_votes (
  report_id uuid not null references public.reports (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  still_there boolean not null,
  primary key (report_id, user_id)
);

-- Görevliler yalnızca panelden eklenir.
create table public.staff (
  user_id uuid primary key references auth.users (id) on delete cascade
);

create table public.place_pulses (
  place_id text primary key check (place_id ~ '^[a-z0-9_]{1,64}$'),
  occupancy_percent smallint check (occupancy_percent between 0 and 100),
  has_free_outlets boolean,
  is_quiet boolean,
  queue_minutes smallint check (queue_minutes between 0 and 240),
  updated_at timestamptz not null default now()
);

create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  place_id text not null check (place_id ~ '^[a-z0-9_]{1,64}$'),
  text text not null check (length(btrim(text)) between 1 and 140),
  rating smallint not null check (rating between 1 and 5),
  tags text[] not null default '{}' check (cardinality(tags) <= 5),
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
create index reviews_place_idx on public.reviews (place_id, created_at desc);

-- Okuma: giriş yapmış herkes. Oylar ve yorum sahipleri gizlidir.
alter table public.reports enable row level security;
alter table public.report_votes enable row level security;
alter table public.staff enable row level security;
alter table public.place_pulses enable row level security;
alter table public.reviews enable row level security;

create policy "okuma" on public.reports for select to authenticated using (true);
create policy "okuma" on public.place_pulses for select to authenticated using (true);
create policy "okuma" on public.reviews for select to authenticated using (true);

revoke all on public.reports, public.report_votes, public.staff,
  public.place_pulses, public.reviews from anon, authenticated;
grant select on public.reports, public.place_pulses to authenticated;
grant select (id, place_id, text, rating, tags, created_at) on public.reviews
  to authenticated;

create function public.require_user() returns uuid
language plpgsql stable set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception 'Giriş gerekli.' using errcode = '42501';
  end if;
  return auth.uid();
end $$;

create function public.submit_report(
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
                   else interval '12 hours' end, 1)
  returning id into new_id;
  insert into public.report_votes values (new_id, me, true);
  return new_id;
end $$;

create function public.vote_report(p_report_id uuid, p_still_there boolean)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
begin
  -- Satır kilidi: aynı anda gelen iki oy birbirini ezmez.
  perform 1 from public.reports
    where id = p_report_id and status = 'active' and expires_at > now()
    for update;
  if not found then
    raise exception 'Bu ihbar kapandı.' using errcode = 'P0002';
  end if;
  insert into public.report_votes values (p_report_id, me, p_still_there)
    on conflict (report_id, user_id) do update set still_there = excluded.still_there;
  update public.reports r set
    confirm_count = v.confirms,
    dismiss_count = v.dismisses,
    status = case when v.dismisses >= 2 then 'resolved' else r.status end
  from (
    select count(*) filter (where still_there) as confirms,
           count(*) filter (where not still_there) as dismisses
    from public.report_votes where report_id = p_report_id
  ) v
  where r.id = p_report_id;
end $$;

create function public.resolve_report(p_report_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.staff where user_id = public.require_user()) then
    raise exception 'Bu işlem için görevli olmalısın.' using errcode = '42501';
  end if;
  update public.reports set status = 'resolved' where id = p_report_id;
end $$;

create function public.submit_pulse(
  p_place_id text, p_occupancy_percent integer default null,
  p_has_free_outlets boolean default null, p_is_quiet boolean default null,
  p_queue_minutes integer default null
) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_user();
  insert into public.place_pulses values (p_place_id, p_occupancy_percent,
      p_has_free_outlets, p_is_quiet, p_queue_minutes, now())
  on conflict (place_id) do update set
    occupancy_percent = excluded.occupancy_percent,
    has_free_outlets = excluded.has_free_outlets,
    is_quiet = excluded.is_quiet,
    queue_minutes = excluded.queue_minutes,
    updated_at = excluded.updated_at;
end $$;

create function public.add_review(
  p_place_id text, p_text text, p_rating integer, p_tags text[] default '{}'
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
begin
  if (select count(*) from public.reviews
      where created_by = me and created_at > now() - interval '10 minutes') >= 10 then
    raise exception 'Çok sık yorum gönderdin, biraz bekle.' using errcode = 'P0001';
  end if;
  insert into public.reviews (place_id, text, rating, tags, created_by)
  values (p_place_id, btrim(p_text), p_rating, p_tags, me);
end $$;

revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.require_user(),
  public.submit_report(text, double precision, double precision, integer, text, text),
  public.vote_report(uuid, boolean),
  public.resolve_report(uuid),
  public.submit_pulse(text, integer, boolean, boolean, integer),
  public.add_review(text, text, integer, text[])
to authenticated;

-- Canlı güncelleme
alter publication supabase_realtime add table
  public.reports, public.place_pulses, public.reviews;
