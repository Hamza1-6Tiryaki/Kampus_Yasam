-- Öğrenci ve kurum e-posta ayrımı sunucuda da zorunlu olsun:
--  * Öğrenci girişi/profili yalnızca @ogr.atauni.edu.tr kabul eder.
--  * Görevli girişi/profili yalnızca @atauni.edu.tr kabul eder (@ogr. reddedilir).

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
  if public.is_staff() then
    if normalized !~ '^[^@[:space:]]+@atauni\.edu\.tr$' then
      raise exception 'Kurum e-postanı yaz: @atauni.edu.tr'
        using errcode = '22023';
    end if;
  else
    if normalized !~ '^[^@[:space:]]+@ogr\.atauni\.edu\.tr$' then
      raise exception 'Öğrenci e-postanı yaz: @ogr.atauni.edu.tr'
        using errcode = '22023';
    end if;
  end if;
  insert into public.profiles (user_id, email, updated_at)
  values (me, normalized, now())
  on conflict (user_id) do update
    set email = excluded.email,
        updated_at = excluded.updated_at;
  return normalized;
end $$;
