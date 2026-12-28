-- Kayıp kartlar: kimlik, ehliyet, öğrenci kartı, banka kartı.
--  * Fotoğraf ve kart numarası alınmaz. Bulan, karttaki adı yazar; listede
--    yalnızca baş harfler görünür: "H••• T•••".
--  * Kartın bırakıldığı yer yalnızca adı eşleşene, bulana ve görevliye
--    gösterilir. Eşleşme sunucuda yapılır, tam ad telefona hiç gitmez.
--  * Kayıt 30 gün sonra ya da kart alınınca silinir.

-- 'Şükrü  ÖZ-Çelik' -> {celik,oz,sukru}
create function public.name_tokens(p_name text) returns text[]
language sql immutable set search_path = '' as $$
  select coalesce(array_agg(distinct w order by w), '{}')
  from regexp_split_to_table(
    lower(translate(normalize(coalesce(p_name, ''), NFC),
      'İIıŞşĞğÜüÖöÇçÂâÎîÛû', 'iiissgguuooccaaiiuu')), '[^a-z]+') w
  where length(w) >= 2
$$;

-- Kartta ikinci ad yazmayabilir; en az iki kelime tutmalı.
create function public.names_match(a text[], b text[]) returns boolean
language sql immutable set search_path = '' as $$
  select least(cardinality(a), cardinality(b)) >= 2 and (a <@ b or b <@ a)
$$;

create table public.lost_cards (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('student', 'identity', 'license', 'bank', 'other')),
  masked_name text not null check (length(masked_name) <= 60),
  tokens text[] not null check (cardinality(tokens) between 2 and 6),
  found_place_id text not null check (length(found_place_id) between 1 and 60),
  delivered_place_id text not null check (length(delivered_place_id) between 1 and 60),
  delivery_note text not null check (length(delivery_note) between 3 and 80),
  created_by uuid not null references auth.users on delete cascade,
  created_at timestamptz not null default now()
);
create table public.lost_card_searches (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users on delete cascade,
  name text not null check (length(name) <= 60),
  tokens text[] not null,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.lost_cards enable row level security;
alter table public.lost_card_searches enable row level security;
revoke all on public.lost_cards, public.lost_card_searches
  from public, anon, authenticated;

create function public.checked_name_tokens(p_name text) returns text[]
language plpgsql immutable set search_path = '' as $$
declare
  t text[] := public.name_tokens(p_name);
begin
  if p_name ~ '[0-9]' then
    raise exception 'Ada rakam yazma; kart numarası istemiyoruz.' using errcode = 'P0001';
  end if;
  if cardinality(t) < 2 or length(p_name) > 60 then
    raise exception 'Karttaki adı ve soyadı yaz.' using errcode = 'P0001';
  end if;
  if cardinality(t) > 4 then
    raise exception 'Yalnızca bir kişinin adını ve soyadını yaz.' using errcode = 'P0001';
  end if;
  return t;
end $$;

create function public.report_found_card(
  p_kind text, p_name text, p_found_place_id text,
  p_delivered_place_id text, p_delivery_note text
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
  t text[] := public.checked_name_tokens(p_name);
begin
  delete from public.lost_cards where created_at < now() - interval '30 days';
  if length(regexp_replace(p_delivery_note, '[^0-9]', '', 'g')) >= 7 then
    raise exception 'Nota telefon, kart ya da kimlik numarası yazma.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.lost_cards
      where created_at > now() - interval '1 day'
        and public.person_key(created_by) = public.person_key(me)) >= 5
     and not public.is_staff() then
    raise exception 'Bir günde en fazla 5 kart bildirebilirsin.' using errcode = 'P0001';
  end if;
  insert into public.lost_cards (kind, masked_name, tokens, found_place_id,
      delivered_place_id, delivery_note, created_by)
  values (p_kind,
    (select string_agg(upper(translate(left(w, 1), 'iı', 'İI')) || '•••', ' ' order by n)
       from regexp_split_to_table(btrim(p_name), '\s+') with ordinality s(w, n)),
    t, p_found_place_id, p_delivered_place_id, btrim(p_delivery_note), me);
end $$;

-- Arama kayıtlı kalır: kart sonradan bulunsa da eşleşir. Ad deneyerek kart
-- avlanmasın diye günde 3 arama yapılabilir.
create function public.search_lost_card(p_name text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.require_user();
  t text[] := public.checked_name_tokens(p_name);
begin
  delete from public.lost_card_searches where created_at < now() - interval '30 days';
  if (select count(*) from public.lost_card_searches
      where created_at > now() - interval '1 day'
        and public.person_key(user_id) = public.person_key(me)) >= 3 then
    raise exception 'Bir günde en fazla 3 kez ad arayabilirsin.' using errcode = 'P0001';
  end if;
  update public.lost_card_searches set active = false
    where public.person_key(user_id) = public.person_key(me);
  insert into public.lost_card_searches (user_id, name, tokens)
  values (me, btrim(p_name), t);
end $$;

create function public.stop_lost_card_search() returns void
language sql security definer set search_path = '' as $$
  update public.lost_card_searches set active = false
  where public.person_key(user_id) = public.person_key(public.require_user())
$$;

create function public.my_lost_card_search() returns table (name text)
language sql stable security definer set search_path = '' as $$
  select s.name from public.lost_card_searches s
  where s.active and s.created_at > now() - interval '30 days'
    and public.person_key(s.user_id) = public.person_key(auth.uid())
  order by s.created_at desc limit 1
$$;

create function public.list_lost_cards() returns table (
  id uuid, kind text, masked_name text, found_place_id text,
  created_at timestamptz, is_mine boolean, is_match boolean, may_be_mine boolean,
  delivered_place_id text, delivery_note text
)
language sql stable security definer set search_path = '' as $$
  with me as (
    select public.person_key(auth.uid()) as key, public.is_staff() as staff,
      (select public.name_tokens(s.name) from public.my_lost_card_search() s) as searched
  ), cards as (
    select c.*, me.staff,
      public.person_key(c.created_by) = me.key as mine,
      coalesce(public.names_match(c.tokens, me.searched), false) as matched,
      -- ad.soyad@ogr... adresi yalnızca ipucudur; adres doğrulanmadığı için
      -- kartın yerini açmaz.
      me.key like '%@%' and public.names_match(c.tokens,
        public.name_tokens(split_part(me.key, '@', 1))) as hinted
    from public.lost_cards c, me
    where c.created_at > now() - interval '30 days'
  )
  select c.id, c.kind, c.masked_name, c.found_place_id, c.created_at,
    coalesce(c.mine, false), c.matched,
    coalesce(c.hinted, false) and not c.matched and not coalesce(c.mine, false),
    case when c.mine or c.matched or c.staff then c.delivered_place_id end,
    case when c.mine or c.matched or c.staff then c.delivery_note end
  from cards c
  order by c.matched desc, coalesce(c.hinted, false) desc, c.created_at desc
  limit 200
$$;

-- Kartı alan, bulan ya da görevli kaydı siler; ad da silinmiş olur.
create function public.close_lost_card(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_user();
  if not exists (select 1 from public.list_lost_cards() c
                 where c.id = p_id and c.delivered_place_id is not null) then
    raise exception 'Bu kaydı kapatamazsın.' using errcode = '42501';
  end if;
  delete from public.lost_cards where id = p_id;
end $$;

revoke execute on function
  public.name_tokens(text), public.names_match(text[], text[]),
  public.checked_name_tokens(text),
  public.report_found_card(text, text, text, text, text),
  public.search_lost_card(text), public.stop_lost_card_search(),
  public.my_lost_card_search(), public.list_lost_cards(), public.close_lost_card(uuid)
from public, anon, authenticated;
grant execute on function
  public.report_found_card(text, text, text, text, text),
  public.search_lost_card(text), public.stop_lost_card_search(),
  public.my_lost_card_search(), public.list_lost_cards(), public.close_lost_card(uuid)
to authenticated;
