-- Kod incelemesinde bulunan üç hatanın düzeltmesi.

-- 1) Oy vermiş kullanıcı e-postasını başkasınınkiyle değiştirip onun oyunu da
--    çeviremesin: önce kendi oyu, yoksa aynı e-postanın eski oturumdaki oyu.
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
    where report_id = p_report_id and user_id = me;
  if not found then
    insert into public.report_votes (report_id, user_id, still_there, voter_key)
    values (p_report_id, me, p_still_there, my_key)
    on conflict (report_id, voter_key) do update set still_there = excluded.still_there;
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

-- 2) Depolama kuralları, kullanıcının okuyamadığı staff ve auth.users
--    tablolarına baktığı için her yüklemeyi reddediyordu.
create or replace function public.is_staff() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.staff where user_id = auth.uid())
$$;

create or replace function public.can_write() returns boolean
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_user();
  return true;
exception when insufficient_privilege then
  return false;
end $$;

revoke execute on function public.is_staff(), public.can_write() from public, anon;
grant execute on function public.is_staff(), public.can_write() to authenticated;

-- 3) Fotoğraflar bağlantısını bilene açıktır, ama dışarıdan listelenip toplu
--    indirilemez.
do $storage$
begin
  if to_regclass('storage.objects') is null then
    return;
  end if;
  execute 'drop policy if exists "ihbar_foto_okuma" on storage.objects';
  execute 'drop policy if exists "ihbar_foto_yukleme" on storage.objects';
  execute 'drop policy if exists "ihbar_foto_silme" on storage.objects';
  execute $p$
    create policy "ihbar_foto_okuma" on storage.objects
      for select to authenticated
      using (
        bucket_id = 'report-photos'
        and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff())
      )
  $p$;
  execute $p$
    create policy "ihbar_foto_yukleme" on storage.objects
      for insert to authenticated
      with check (
        bucket_id = 'report-photos'
        and (storage.foldername(name))[1] = auth.uid()::text
        and public.can_write()
      )
  $p$;
  execute $p$
    create policy "ihbar_foto_silme" on storage.objects
      for delete to authenticated
      using (
        bucket_id = 'report-photos'
        and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff())
      )
  $p$;
end $storage$;
