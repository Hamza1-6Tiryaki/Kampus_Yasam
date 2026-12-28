-- Etkinlikleri artık görevliler değil öğrenciler ekler; her etkinliği yalnızca
-- ekleyen kaldırır. Uygunsuz bir etkinlik panelden silinir:
--   delete from public.events where title = '...';

create or replace function public.publish_event(
  p_title text, p_description text, p_category text, p_place_id text,
  p_location_note text, p_organizer text,
  p_starts_at timestamptz, p_ends_at timestamptz
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
  new_id uuid;
begin
  if public.is_staff() then
    raise exception 'Etkinlikleri yalnızca öğrenciler ekler.' using errcode = '42501';
  end if;
  if p_ends_at <= now() then
    raise exception 'Etkinliğin bitiş saati geçmiş.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.events
      where created_at > now() - interval '1 day'
        and public.person_key(created_by) = public.person_key(me)) >= 3 then
    raise exception 'Bir günde en fazla 3 etkinlik ekleyebilirsin.'
      using errcode = 'P0001';
  end if;
  insert into public.events (title, description, category, place_id,
      location_note, organizer, starts_at, ends_at, created_by)
  values (btrim(p_title), btrim(p_description), p_category, p_place_id,
      btrim(p_location_note), btrim(p_organizer), p_starts_at, p_ends_at, me)
  returning id into new_id;
  return new_id;
end $$;

-- Çıkıp aynı hesapla yeniden giren de kendi etkinliğini kaldırabilir.
create or replace function public.delete_event(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
begin
  delete from public.events
    where id = p_id and public.person_key(created_by) = public.person_key(me);
  if not found then
    raise exception 'Yalnızca kendi eklediğin etkinliği kaldırabilirsin.'
      using errcode = '42501';
  end if;
end $$;

create function public.list_events() returns table (
  id uuid, title text, description text, category text, place_id text,
  location_note text, organizer text, starts_at timestamptz,
  ends_at timestamptz, is_mine boolean
)
language sql stable security definer set search_path = '' as $$
  select e.id, e.title, e.description, e.category, e.place_id, e.location_note,
         e.organizer, e.starts_at, e.ends_at,
         coalesce(public.person_key(e.created_by) = public.person_key(auth.uid()), false)
  from public.events e
  where e.ends_at > now()
  order by e.starts_at
  limit 100
$$;
revoke execute on function public.list_events() from public, anon, authenticated;
grant execute on function public.list_events() to authenticated;
