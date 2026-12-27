-- "2 farklı kişi" kuralı oturuma değil e-postaya bakar: çıkış yapıp aynı
-- e-postayla yeniden giren kişi ikinci oy veremez, yalnızca oyunu değiştirir.

-- Oyun verildiği andaki kişi anahtarı. Sonradan değişmez; böylece e-postasını
-- değiştiren kullanıcı eski adresini başka oturumda yeniden kullanamaz.
alter table public.report_votes add column voter_key text;
update public.report_votes set voter_key = user_id::text;
alter table public.report_votes alter column voter_key set not null;
create unique index report_votes_kisi_idx on public.report_votes (report_id, voter_key);

-- E-posta; "ad+etiket@" ile "ad@" aynı kişidir. E-postasız görevlide kullanıcı kimliği.
create function public.person_key(p_user_id uuid) returns text
language sql stable set search_path = '' as $$
  select coalesce(
    (select regexp_replace(lower(btrim(p.email)), '\+[^@]*@', '@')
       from public.profiles p where p.user_id = p_user_id),
    (select regexp_replace(lower(btrim(u.email)), '\+[^@]*@', '@')
       from auth.users u where u.id = p_user_id and nullif(u.email, '') is not null),
    p_user_id::text)
$$;
revoke execute on function public.person_key(uuid) from public, anon, authenticated;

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
                   else interval '12 hours' end, 1)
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
begin
  -- Satır kilidi: aynı anda gelen iki oy birbirini ezmez.
  perform 1 from public.reports
    where id = p_report_id and status = 'active' and expires_at > now()
    for update;
  if not found then
    raise exception 'Bu ihbar kapandı.' using errcode = 'P0002';
  end if;
  update public.report_votes set still_there = p_still_there
    where report_id = p_report_id and (user_id = me or voter_key = my_key);
  if not found then
    insert into public.report_votes (report_id, user_id, still_there, voter_key)
    values (p_report_id, me, p_still_there, my_key);
  end if;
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
