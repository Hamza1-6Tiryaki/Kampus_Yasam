-- Etkinlikler ve Şikâyet/Talep başvuruları; mekân durumu bildirimi kalktı.
--  * Etkinliği yalnızca görevli ekler ve kaldırır, herkes görür.
--  * Başvuruyu yalnızca sahibi ve görevliler okur. Görevliye gönderenin
--    kim olduğu gösterilmez.

revoke execute on function
  public.submit_pulse(text, integer, boolean, boolean, integer)
  from public, anon, authenticated;

create table public.events (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(title) between 3 and 80),
  description text not null default '' check (length(description) <= 500),
  category text not null check (category in
    ('culture', 'sport', 'academic', 'career', 'community', 'other')),
  place_id text not null check (length(place_id) between 1 and 60),
  location_note text not null default '' check (length(location_note) <= 80),
  organizer text not null check (length(organizer) between 2 and 80),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  created_by uuid references auth.users on delete set null,
  created_at timestamptz not null default now(),
  check (ends_at > starts_at and ends_at <= starts_at + interval '14 days')
);
create index events_ends_at_idx on public.events (ends_at);

create table public.requests (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('complaint', 'request')),
  category text not null check (category in
    ('building', 'cleaning', 'heating', 'dining', 'transport', 'safety', 'other')),
  place_id text check (length(place_id) between 1 and 60),
  text text not null check (length(text) between 10 and 500),
  status text not null default 'received'
    check (status in ('received', 'inReview', 'done', 'declined')),
  reply text not null default '' check (length(reply) <= 300),
  created_by uuid not null references auth.users on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index requests_created_idx on public.requests (created_at desc);

alter table public.events enable row level security;
alter table public.requests enable row level security;
revoke all on public.events, public.requests from public, anon, authenticated;
create policy "okuma" on public.events for select to authenticated using (true);
grant select (id, title, description, category, place_id, location_note,
  organizer, starts_at, ends_at) on public.events to authenticated;

create function public.require_staff() returns uuid
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_staff() then
    raise exception 'Bu işlem için görevli olmalısın.' using errcode = '42501';
  end if;
  return auth.uid();
end $$;

create function public.publish_event(
  p_title text, p_description text, p_category text, p_place_id text,
  p_location_note text, p_organizer text,
  p_starts_at timestamptz, p_ends_at timestamptz
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_staff();
  new_id uuid;
begin
  if p_ends_at <= now() then
    raise exception 'Etkinliğin bitiş saati geçmiş.' using errcode = 'P0001';
  end if;
  insert into public.events (title, description, category, place_id,
      location_note, organizer, starts_at, ends_at, created_by)
  values (btrim(p_title), btrim(p_description), p_category, p_place_id,
      btrim(p_location_note), btrim(p_organizer), p_starts_at, p_ends_at, me)
  returning id into new_id;
  return new_id;
end $$;

create function public.delete_event(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_staff();
  delete from public.events where id = p_id;
end $$;

create function public.submit_request(
  p_kind text, p_category text, p_place_id text, p_text text
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
  new_id uuid;
begin
  -- Çıkıp aynı e-postayla yeniden girmek sınırı sıfırlamaz.
  if (select count(*) from public.requests
      where created_at > now() - interval '1 day'
        and public.person_key(created_by) = public.person_key(me)) >= 5 then
    raise exception 'Bir günde en fazla 5 başvuru gönderebilirsin.'
      using errcode = 'P0001';
  end if;
  insert into public.requests (kind, category, place_id, text, created_by)
  values (p_kind, p_category, p_place_id, btrim(p_text), me)
  returning id into new_id;
  return new_id;
end $$;

create function public.answer_request(p_id uuid, p_status text, p_reply text)
returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_staff();
  if p_status = 'declined' and btrim(coalesce(p_reply, '')) = '' then
    raise exception 'Yapılamayan başvuruya neden yazmalısın.' using errcode = 'P0001';
  end if;
  update public.requests
    set status = p_status, reply = btrim(coalesce(p_reply, '')), updated_at = now()
    where id = p_id;
  if not found then
    raise exception 'Başvuru bulunamadı.' using errcode = 'P0002';
  end if;
end $$;

-- Öğrenci yalnız kendi başvurularını, görevli hepsini görür; bekleyenler üstte.
create function public.list_requests() returns table (
  id uuid, kind text, category text, place_id text, text text, status text,
  reply text, created_at timestamptz, is_mine boolean
)
language sql stable security definer set search_path = '' as $$
  select r.id, r.kind, r.category, r.place_id, r.text, r.status, r.reply,
         r.created_at, r.created_by = auth.uid()
  from public.requests r
  where r.created_by = auth.uid() or public.is_staff()
  order by r.status in ('done', 'declined'), r.created_at desc
  limit 200
$$;

revoke execute on function
  public.require_staff(),
  public.publish_event(text, text, text, text, text, text, timestamptz, timestamptz),
  public.delete_event(uuid),
  public.submit_request(text, text, text, text),
  public.answer_request(uuid, text, text),
  public.list_requests()
from public, anon, authenticated;
grant execute on function
  public.publish_event(text, text, text, text, text, text, timestamptz, timestamptz),
  public.delete_event(uuid),
  public.submit_request(text, text, text, text),
  public.answer_request(uuid, text, text),
  public.list_requests()
to authenticated;
