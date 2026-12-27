-- İhbar, oy, mekân durumu ve yorum için üniversite e-postası gerekir.
-- Misafir (anonim) kullanıcı yalnızca okur. Panelden eklenen görevliler muaftır.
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
       select 1 from auth.users
       where id = me and lower(email) ~ '^[^@[:space:]]+@(ogr\.)?atauni\.edu\.tr$'
     ) then
    raise exception 'Bunun için üniversite e-postanla giriş yapmalısın.'
      using errcode = '42501';
  end if;
  return me;
end $$;

-- Yalnızca diğer fonksiyonların içinden kullanılır.
revoke execute on function public.require_user() from public, anon, authenticated;
