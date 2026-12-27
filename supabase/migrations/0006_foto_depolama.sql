-- İhbar fotoğrafları için Supabase Storage bucket ve RLS kuralları.
-- Ek Cloudinary hesabı olmadan tek Supabase projesiyle iki telefonda fotoğraf gösterir.
-- PGlite test ortamında storage şeması yoksa güvenle atlanır; gerçek Supabase'de çalışır.

do $storage$
begin
  if to_regclass('storage.buckets') is null
     or to_regclass('storage.objects') is null then
    return;
  end if;

  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values (
    'report-photos',
    'report-photos',
    true,
    2097152, -- 2 MB üst sınır (istemci 720px / %65 ile ~80 KB gönderir)
    array['image/jpeg', 'image/png', 'image/webp']
  )
  on conflict (id) do update
    set public = excluded.public,
        file_size_limit = excluded.file_size_limit,
        allowed_mime_types = excluded.allowed_mime_types;

  execute 'drop policy if exists "ihbar_foto_okuma" on storage.objects';
  execute $p$
    create policy "ihbar_foto_okuma" on storage.objects
      for select to public
      using (bucket_id = 'report-photos')
  $p$;

  -- Yalnızca üniversite profil e-postası eklemiş (veya görevli) kullanıcı
  -- kendi klasörüne (<auth.uid()>/...) fotoğraf yükleyebilir.
  execute 'drop policy if exists "ihbar_foto_yukleme" on storage.objects';
  execute $p$
    create policy "ihbar_foto_yukleme" on storage.objects
      for insert to authenticated
      with check (
        bucket_id = 'report-photos'
        and (storage.foldername(name))[1] = auth.uid()::text
        and (
          exists (select 1 from public.staff where user_id = auth.uid())
          or exists (
            select 1 from public.profiles
            where user_id = auth.uid()
              and lower(email) ~ '^[^@[:space:]]+@(ogr\.)?atauni\.edu\.tr$'
          )
          or exists (
            select 1 from auth.users
            where id = auth.uid()
              and lower(email) ~ '^[^@[:space:]]+@(ogr\.)?atauni\.edu\.tr$'
          )
        )
      )
  $p$;

  -- Kullanıcı kendi fotoğrafını ya da görevli herhangi bir ihbar fotoğrafını silebilir.
  execute 'drop policy if exists "ihbar_foto_silme" on storage.objects';
  execute $p$
    create policy "ihbar_foto_silme" on storage.objects
      for delete to authenticated
      using (
        bucket_id = 'report-photos'
        and (
          (storage.foldername(name))[1] = auth.uid()::text
          or exists (select 1 from public.staff where user_id = auth.uid())
        )
      )
  $p$;
end $storage$;
