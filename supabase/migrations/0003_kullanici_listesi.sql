-- Kim hangi e-postayla kayıtlı, en son ne zaman girmiş?
-- Table Editor'de "kullanicilar" adıyla görünür. Yalnızca panele giren proje
-- ekibi okuyabilir; uygulamadan (anon, authenticated) erişim yoktur.
create view public.kullanicilar as
select
  coalesce(nullif(u.email, ''), nullif(u.email_change, '')) as eposta,
  case
    when nullif(u.email, '') is not null then 'üye'
    when nullif(u.email_change, '') is not null then 'e-posta onayı bekliyor'
    else 'misafir'
  end as durum,
  exists (select 1 from public.staff s where s.user_id = u.id) as gorevli,
  (select count(*) from public.reports r where r.created_by = u.id) as ihbar_sayisi,
  u.created_at as kayit_zamani,
  u.last_sign_in_at as son_giris,
  u.id as kullanici_id
from auth.users u
order by u.created_at desc;

revoke all on public.kullanicilar from public, anon, authenticated;
