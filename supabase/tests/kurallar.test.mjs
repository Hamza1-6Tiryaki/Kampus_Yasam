// Veritabanı kurallarını bellekte çalışan gerçek Postgres'te sınar.
// Çalıştırma: npm i @electric-sql/pglite && node supabase/tests/kurallar.test.mjs
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';

const require = createRequire(pathToFileURL(process.cwd() + '/'));
const { PGlite } = await import(pathToFileURL(require.resolve('@electric-sql/pglite')));
const db = new PGlite();
const folder = new URL('../migrations/', import.meta.url);
const sql = readdirSync(folder).sort().map((f) => readFileSync(new URL(f, folder), 'utf8')).join('\n');

// Supabase'in hazır verdiği parçaların taklidi
const setup = `
  create role anon; create role authenticated;
  create schema auth; grant usage on schema auth to anon, authenticated;
  create table auth.users (id uuid primary key, email text, email_change text default '',
    created_at timestamptz default now(), last_sign_in_at timestamptz);
  create function auth.uid() returns uuid language sql stable as
    $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
  create publication supabase_realtime;
  create schema storage; grant usage on schema storage to anon, authenticated;
  create table storage.buckets (id text primary key, name text, public boolean,
    file_size_limit bigint, allowed_mime_types text[]);
  create table storage.objects (id uuid default gen_random_uuid(), bucket_id text, name text);
  alter table storage.objects enable row level security;
  grant all on storage.objects to anon, authenticated;
  create function storage.foldername(name text) returns text[] language sql immutable as
    $$ select (string_to_array(name, '/'))[1:array_length(string_to_array(name, '/'), 1) - 1] $$;
  alter default privileges in schema public grant all on tables to anon, authenticated;
  alter default privileges in schema public grant execute on functions to anon, authenticated;
`;
await db.exec(setup);
await db.exec(sql);

const id = (n) => `00000000-0000-0000-0000-00000000000${n}`;
const [phone1, phone2, phone3, staff, guest, outsider] = [1, 2, 3, 4, 5, 6].map(id);
// Görevli bilerek e-postasız: panelden eklenmiş olması yeter.
await db.exec(`insert into auth.users (id, email) values ('${phone1}', 'a@ogr.atauni.edu.tr'),
    ('${phone2}', 'B.C@Ogr.Atauni.edu.tr'), ('${phone3}', 'hoca@atauni.edu.tr'),
    ('${staff}', null), ('${guest}', null), ('${outsider}', 'x@atauni.edu.tr.kotu.com');
  insert into public.staff values ('${staff}');`);

async function as(user, query, params = [], role = 'authenticated') {
  await db.exec(`set role ${role}; select set_config('request.jwt.claim.sub', '${user ?? ''}', false);`);
  try { return (await db.query(query, params)).rows; } finally { await db.exec('reset role'); }
}
const report = async (user, type = 'ice') => (await as(user,
  `select public.submit_report($1, 39.9, 41.245, 4, 'e_01') as id`, [type]))[0].id;
const vote = (user, r, yes) => as(user, 'select public.vote_report($1, $2)', [r, yes]);
const read = async (r) => (await as(phone3, 'select * from public.reports where id = $1', [r]))[0];

let passed = 0;
async function test(name, run) { await run(); passed++; console.log('ok', name); }

await test('ihbar 1 onayla başlar, kendi oyu artırmaz, ikinci kişi doğrular', async () => {
  const r = await report(phone2);
  await vote(phone2, r, true);
  assert.equal((await read(r)).confirm_count, 1);
  await vote(phone1, r, true);
  await vote(phone1, r, true);
  assert.equal((await read(r)).confirm_count, 2);
});
await test('oyunu değiştirenin eski onayı düşer; 2 "Temizlendi" kapatır', async () => {
  const r = await report(phone2);
  await vote(phone1, r, true);
  await vote(phone1, r, false);
  let row = await read(r);
  assert.deepEqual([row.confirm_count, row.dismiss_count, row.status], [1, 1, 'active']);
  await vote(phone3, r, false);
  assert.equal((await read(r)).status, 'resolved');
  await assert.rejects(vote(phone1, r, true), /kapandı/);
});
await test('yalnızca görevli çözer', async () => {
  const r = await report(phone2);
  await assert.rejects(as(phone1, 'select public.resolve_report($1)', [r]), /görevli/);
  await as(staff, 'select public.resolve_report($1)', [r]);
  assert.equal((await read(r)).status, 'resolved');
});
await test('süreler sunucuda belirlenir, dolan ihbar oy almaz', async () => {
  const minutes = async (r) => { const x = await read(r); return Math.round((x.expires_at - x.created_at) / 60000); };
  const ring = await report(phone3, 'ringSighting');
  assert.equal(await minutes(ring), 10);
  assert.equal(await minutes(await report(phone3)), 240);
  await db.query(`update public.reports set expires_at = now() - interval '1 second' where id = $1`, [ring]);
  await assert.rejects(vote(phone1, ring, true), /kapandı/);
});
await test('istemci tablolara doğrudan yazamaz, kendini görevli yapamaz', async () => {
  const r = await report(phone2);
  for (const q of [
    `update public.reports set confirm_count = 99 where id = '${r}'`,
    `delete from public.reports`,
    `insert into public.staff values ('${phone1}')`,
    `insert into public.report_votes values ('${r}', '${phone3}', true)`,
    `insert into public.reviews (place_id, text, rating, created_by) values ('p', 'x', 5, '${phone1}')`,
  ]) await assert.rejects(as(phone1, q), /permission denied/, q);
});
await test('oylar ve yorum sahibi okunamaz', async () => {
  await assert.rejects(as(phone1, 'select * from public.report_votes'), /permission denied/);
  await as(phone1, `select public.add_review('p_garaj_okuma', ' iyi ', 5)`);
  await assert.rejects(as(phone2, 'select created_by from public.reviews'), /permission denied/);
  assert.equal((await as(phone2, 'select text from public.reviews'))[0].text, 'iyi');
});
await test('girişsiz erişim kapalı', async () => {
  await assert.rejects(as(null, 'select * from public.reports', [], 'anon'), /permission denied/);
  await assert.rejects(as(null, `select public.submit_report('ice', 39.9, 41.245, 3)`, [], 'anon'), /permission denied/);
  await assert.rejects(as(null, `select public.submit_report('ice', 39.9, 41.245, 3)`), /Giriş gerekli/);
});
await test('geçersiz değerler ve kampüs dışı reddedilir', async () => {
  for (const args of [`'ice', 41.0, 29.0, 3`, `'ice', 39.9, 41.245, 9`, `'yok', 39.9, 41.245, 3`]) {
    await assert.rejects(as(phone1, `select public.submit_report(${args})`), /check constraint/, args);
  }
  await assert.rejects(as(phone1, `select public.add_review('p', $1, 5)`, ['ş'.repeat(141)]), /check constraint/);
});
await test('ihbar fotoğrafı yalnızca gönderenin kendi yüklediği dosyadır', async () => {
  const send = (photo) => as(phone1,
    `select public.submit_report('ice', 39.9, 41.245, 3, null, $1) as id`, [photo]);
  const url = (user) => `https://abc.supabase.co/storage/v1/object/public/report-photos/${user}/1_a.jpg`;
  for (const bad of ['https://kotu.com/a.jpg', '/data/foto.jpg', url(phone2), url(phone1) + '?x=1',
    url(phone1).replace('https://', 'http://'),
    url(phone1).replace('abc.supabase.co', 'abc.supabase.co.kotu.com')]) {
    await assert.rejects(send(bad), /fotoğrafı geçersiz/, bad);
  }
  const [{ id: r }] = await send(url(phone1));
  assert.equal((await read(r)).photo_url, url(phone1));
});
await test('misafir ve üniversite dışı hesap okur ama yazamaz', async () => {
  const r = await report(phone1);
  for (const user of [guest, outsider]) {
    assert.equal((await as(user, 'select id from public.reports where id = $1', [r])).length, 1);
    await assert.rejects(report(user), /üniversite e-postan/);
    await assert.rejects(vote(user, r, true), /üniversite e-postan/);
    await assert.rejects(as(user, `select public.submit_request('request', 'other', null, 'uzun bir metin')`), /üniversite e-postan/);
    await assert.rejects(as(user, `select public.add_review('p', 'x', 5)`), /üniversite e-postan/);
    await assert.rejects(as(user, 'select public.resolve_report($1)', [r]), /üniversite e-postan/);
  }
});
await test('öğrenci şifreyle kayıt olur ve giriş yapar; şifresiz profil değişimi kapalıdır', async () => {
  const anonMember = id(8);
  await db.query(`insert into auth.users (id, email) values ($1, null)`, [anonMember]);
  await assert.rejects(
    as(anonMember, `select public.set_profile_email('ali@ogr.atauni.edu.tr')`),
    /permission denied/,
  );
  await assert.rejects(
    as(anonMember, `select public.student_register('kisi@gmail.com', 'Sifre123')`),
    /Öğrenci e-postanı yaz/,
  );
  await assert.rejects(
    as(anonMember, `select public.student_register('hoca@atauni.edu.tr', 'Sifre123')`),
    /Öğrenci e-postanı yaz/,
  );
  await assert.rejects(
    as(anonMember, `select public.student_register('ali.veli@ogr.atauni.edu.tr', '12345')`),
    /en az 6 karakter/,
  );
  await assert.rejects(
    as(anonMember, `insert into public.profiles values ('${anonMember}', 'a@ogr.atauni.edu.tr')`),
    /permission denied/,
  );
  await assert.rejects(
    as(anonMember, 'select * from public.student_accounts'),
    /permission denied/,
  );

  const reg = (await as(anonMember, `select public.student_register('  Ali.Veli@Ogr.Atauni.edu.tr ', 'Sifre123') as r`))[0].r;
  assert.equal(reg, 'ok');
  const dup = (await as(anonMember, `select public.student_register('ali.veli@ogr.atauni.edu.tr', 'Baska123') as r`))[0].r;
  assert.equal(dup, 'exists');

  // Yanlış şifre reddedilir, doğru şifre başka oturumda giriş yaptırır.
  const otherSession = '00000000-0000-0000-0000-000000000088';
  await db.query(`insert into auth.users (id, email) values ($1, null)`, [otherSession]);
  assert.equal(
    (await as(otherSession, `select public.student_sign_in('ali.veli@ogr.atauni.edu.tr', 'yanlis') as r`))[0].r,
    'wrong',
  );
  assert.equal(
    (await as(otherSession, `select public.student_sign_in('ali.veli@ogr.atauni.edu.tr', 'Sifre123') as r`))[0].r,
    'ok',
  );

  // Yalnızca kendi profilini okuyabilir; başkasının profilini okuyamaz.
  const own = await as(anonMember, 'select user_id, email from public.profiles');
  assert.deepEqual(own.map((r) => r.email), ['ali.veli@ogr.atauni.edu.tr']);
  const otherView = await as(phone1, 'select user_id, email from public.profiles');
  assert.equal(otherView.length, 0);

  // Profil e-postasıyla ihbar gönderebilir.
  const reportId = await report(anonMember);
  assert.equal((await read(reportId)).confirm_count, 1);

  // Ekip görünümü profil e-postasını üye olarak gösterir.
  const rows = (await db.query('select * from public.kullanicilar')).rows;
  const row = rows.find((r) => r.kullanici_id === anonMember);
  assert.deepEqual([row.eposta, row.durum], ['ali.veli@ogr.atauni.edu.tr', 'üye']);
});
await test('kullanıcı listesi ekibe e-postaları gösterir, uygulamaya kapalıdır', async () => {
  const pending = id(7);
  await db.query(`insert into auth.users (id, email_change) values ($1, 'bekleyen@ogr.atauni.edu.tr')`, [pending]);
  const rows = (await db.query('select * from public.kullanicilar')).rows;
  const of = (user) => rows.find((r) => r.kullanici_id === user);
  assert.deepEqual([of(phone1).eposta, of(phone1).durum, of(phone1).gorevli], ['a@ogr.atauni.edu.tr', 'üye', false]);
  assert.deepEqual([of(pending).eposta, of(pending).durum], ['bekleyen@ogr.atauni.edu.tr', 'e-posta onayı bekliyor']);
  assert.deepEqual([of(guest).eposta, of(guest).durum], [null, 'misafir']);
  assert.equal(of(staff).gorevli, true);
  for (const role of ['anon', 'authenticated']) {
    await assert.rejects(as(phone1, 'select * from public.kullanicilar', [], role), /permission denied/);
  }
});
await test('çıkıp yeniden giren kişi ikinci oy veremez', async () => {
  const [old, again, changed, tagged, real] = ['a1', 'a2', 'a3', 'a4', 'a5']
    .map((x) => `00000000-0000-0000-0000-0000000000${x}`);
  const join = async (user, email) => {
    const r = (await as(user, 'select public.student_register($1, $2) as r', [email, 'Sifre123']))[0].r;
    if (r === 'exists') await as(user, 'select public.student_sign_in($1, $2)', [email, 'Sifre123']);
  };
  const counts = async (r) => { const x = await read(r); return [x.confirm_count, x.dismiss_count, x.status]; };
  for (const user of [old, again, changed, tagged, real]) {
    await db.query('insert into auth.users (id) values ($1)', [user]);
  }
  await join(old, 'can@ogr.atauni.edu.tr');
  const r = await report(old);

  // Aynı e-posta, yeni oturum
  await join(again, ' CAN@ogr.atauni.edu.tr');
  await vote(again, r, true);
  assert.deepEqual(await counts(r), [1, 0, 'active']);
  // Aynı posta kutusunun etiketli hâli
  await join(tagged, 'can+2@ogr.atauni.edu.tr');
  await vote(tagged, r, true);
  assert.deepEqual(await counts(r), [1, 0, 'active']);
  // Eski oturumun e-postası değişse de verdiği oy ilk adrese bağlı kalır
  await join(old, 'baska@ogr.atauni.edu.tr');
  await vote(old, r, true);
  await vote(again, r, true);
  assert.deepEqual(await counts(r), [1, 0, 'active']);
  // Tek başına kapatamaz da; yalnızca oyunu değiştirmiş olur
  await vote(old, r, false);
  await vote(again, r, false);
  assert.deepEqual(await counts(r), [0, 1, 'active']);
  await vote(again, r, true);
  // Gerçekten farklı kişi doğrular
  await join(real, 'ece@ogr.atauni.edu.tr');
  await vote(real, r, true);
  assert.deepEqual(await counts(r), [2, 0, 'active']);
  await assert.rejects(as(real, `select public.person_key('${old}')`), /permission denied/);
});
await test('e-postasını başkasınınkine çeviren onun oyunu değiştiremez', async () => {
  const [a, b, c] = ['b1', 'b2', 'b3'].map((x) => `00000000-0000-0000-0000-0000000000${x}`);
  const join = async (user, email) => {
    const r = (await as(user, 'select public.student_register($1, $2) as r', [email, 'Sifre123']))[0].r;
    if (r === 'exists') await as(user, 'select public.student_sign_in($1, $2)', [email, 'Sifre123']);
  };
  for (const user of [a, b, c]) await db.query('insert into auth.users (id) values ($1)', [user]);
  await join(a, 'ali@ogr.atauni.edu.tr');
  await join(b, 'banu@ogr.atauni.edu.tr');
  const r = await report(a);
  await vote(b, r, true);
  await join(a, 'banu@ogr.atauni.edu.tr');
  await vote(a, r, false);
  const x = await read(r);
  assert.deepEqual([x.confirm_count, x.dismiss_count, x.status], [1, 1, 'active']);
});
await test('fotoğrafı yalnızca üye, kendi klasörüne yükler; dışarıdan listelenemez', async () => {
  const add = (user, folder, role) => as(user,
    `insert into storage.objects (bucket_id, name) values ('report-photos', '${folder}/x.jpg')`, [], role);
  await add(phone1, phone1);
  await add(staff, staff);
  await assert.rejects(add(phone1, phone2), /row-level security/);
  await assert.rejects(add(guest, guest), /row-level security/);
  await assert.rejects(add(null, 'x', 'anon'), /permission denied|row-level security/);
  const list = async (user, role) => (await as(user, 'select name from storage.objects', [], role)).length;
  assert.deepEqual([await list(null, 'anon'), await list(phone2), await list(phone1), await list(staff)], [0, 0, 1, 2]);
  await as(phone2, 'delete from storage.objects');
  assert.equal(await list(staff), 2);
});
await test('görevli kendi koduyla girer, kod silinince yetkisi düşer', async () => {
  const user = '00000000-0000-0000-0000-0000000000d9';
  await db.query('insert into auth.users (id) values ($1)', [user]);
  const enter = async (email, code) => (await as(user,
    'select public.staff_sign_in($1, $2) as r', [email, code]))[0].r;
  const isStaff = async () => (await as(user, 'select public.is_staff() as r'))[0].r;
  await assert.rejects(as(user, "select public.create_staff_code('ben')"), /permission denied/);
  await assert.rejects(as(user, 'select * from public.staff_codes'), /permission denied/);
  const code = (await db.query("select public.create_staff_code('Ali Usta') as c")).rows[0].c;
  assert.match(code, /^[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$/);
  await assert.rejects(enter('ali@ogr.atauni.edu.tr', code), /Kurum e-postanı/);
  assert.equal(await enter('ali@atauni.edu.tr', 'AAAA-BBBB-CCCC'), 'wrong');
  assert.equal(await isStaff(), false);
  assert.equal(await enter('ali@atauni.edu.tr', ` ${code.toLowerCase().replaceAll('-', ' ')} `), 'ok');
  assert.equal(await isStaff(), true);
  await db.exec("delete from public.staff_codes where label = 'Ali Usta'");
  assert.equal(await isStaff(), false);
  assert.equal((await db.query('select count(*)::int as n from public.staff')).rows[0].n, 1);
  for (let i = 0; i < 4; i++) assert.equal(await enter('ali@atauni.edu.tr', 'yanlis'), 'wrong');
  assert.equal(await enter('ali@atauni.edu.tr', code), 'wait');
});
await test('görevli @atauni.edu.tr ve şifreyle kayıt olup giriş yapabilir, @ogr. reddedilir', async () => {
  const staffReg = '00000000-0000-0000-0000-0000000000e1';
  const staffReLogin = '00000000-0000-0000-0000-0000000000e2';
  for (const u of [staffReg, staffReLogin]) {
    await db.query('insert into auth.users (id) values ($1)', [u]);
  }
  await assert.rejects(
    as(staffReg, `select public.staff_register('ogrenci@ogr.atauni.edu.tr', 'Sifre123')`),
    /Kurum e-postanı/,
  );
  await assert.rejects(
    as(staffReg, `select public.staff_register('personel@atauni.edu.tr', '123')`),
    /en az 6 karakter/,
  );
  assert.equal(
    (await as(staffReg, `select public.staff_register('Personel@Atauni.edu.tr', 'Gorevli123') as r`))[0].r,
    'pending',
  );
  assert.equal((await as(staffReg, 'select public.is_staff() as r'))[0].r, false);
  await assert.rejects(report(staffReg), /üniversite e-postan/, 'onaysız kayıt üye de yapmaz');
  assert.equal(
    (await as(staffReLogin, `select public.staff_sign_in('personel@atauni.edu.tr', 'Gorevli123') as r`))[0].r,
    'pending',
  );
  await db.exec(`update public.staff_accounts set approved = true where email = 'personel@atauni.edu.tr'`);
  assert.equal(
    (await as(staffReg, `select public.staff_register('personel@atauni.edu.tr', 'Baska123') as r`))[0].r,
    'exists',
  );
  assert.equal(
    (await as(staffReLogin, `select public.staff_sign_in('personel@atauni.edu.tr', 'yanlis') as r`))[0].r,
    'wrong',
  );
  assert.equal(
    (await as(staffReLogin, `select public.staff_sign_in('personel@atauni.edu.tr', 'Gorevli123') as r`))[0].r,
    'ok',
  );
  assert.equal((await as(staffReLogin, 'select public.is_staff() as r'))[0].r, true);
  await assert.rejects(
    as(staffReg, 'select * from public.staff_accounts'),
    /permission denied/,
  );
});
await test('ihbar doğrulandıkça yaşar, tek kişi uzatamaz, ilgisiz kalan düşer', async () => {
  const hours = async (r) => Number((await db.query(
    'select extract(epoch from expires_at - now()) / 3600 as h from public.reports where id = $1', [r])).rows[0].h);
  const age = (r) => db.query("update public.reports set expires_at = now() + interval '1 hour' where id = $1", [r]);
  await db.exec("update public.reports set created_at = created_at - interval '1 hour'");
  const r = await report(phone1);
  assert.ok(Math.abs(await hours(r) - 4) < 0.1);
  await vote(phone1, r, true);
  assert.ok(await hours(r) < 4.1, 'ihbarı açan kendi süresini uzatamaz');
  await vote(phone2, r, true);
  assert.ok(Math.abs(await hours(r) - 12) < 0.1);
  await age(r);
  await vote(phone2, r, true);
  assert.ok(await hours(r) < 1.1, 'aynı kişi art arda uzatamaz');
  await vote(phone3, r, true);
  assert.ok(Math.abs(await hours(r) - 12) < 0.1);
  await age(r);
  await vote(phone1, r, false);
  assert.ok(await hours(r) < 1.1, 'Temizlendi oyu süreyi uzatmaz');
  const ring = await report(phone1, 'ringSighting');
  await vote(phone2, ring, true);
  assert.ok(await hours(ring) < 0.2);
});
await test('eski oylar geçişte korunur', async () => {
  const old = new PGlite();
  await old.exec(setup);
  const files = readdirSync(folder).sort();
  for (const f of files.filter((f) => f < '0005')) await old.exec(readFileSync(new URL(f, folder), 'utf8'));
  await old.exec(`insert into auth.users (id) values ('${phone1}'), ('${phone2}');
    insert into public.reports (id, type, lat, lng, severity, created_by, expires_at, confirm_count)
      values ('${phone1}', 'ice', 39.9, 41.245, 3, '${phone1}', now() + interval '1 hour', 2);
    insert into public.report_votes values ('${phone1}', '${phone1}', true), ('${phone1}', '${phone2}', true);`);
  await old.exec(readFileSync(new URL(files.find((f) => f.startsWith('0005')), folder), 'utf8'));
  assert.equal((await old.query('select * from public.report_votes')).rows.length, 2);
});
await test('mekân durumu bildirimi kapalıdır', async () => {
  await assert.rejects(as(phone1, `select public.submit_pulse('p', 10)`), /permission denied/);
});
const event = (user, start = '1 hour', end = '3 hours', place = 'p_fuat_sezgin') => as(user,
  `select public.publish_event(' Konser ', '', 'culture', $1, 'Salon', 'Müzik Topluluğu',
    now() + $2::interval, now() + $3::interval) as id`, [place, start, end]);
await test('etkinliği öğrenci ekler, yalnızca ekleyen kaldırır, herkes görür', async () => {
  const list = (user) => as(user, 'select * from public.list_events()');
  const remove = (user, e) => as(user, 'select public.delete_event($1)', [e]);
  await assert.rejects(event(staff), /yalnızca öğrenciler/);
  await assert.rejects(event(guest), /üniversite e-postan/);
  const [{ id: e }] = await event(phone1);
  const [mine] = await list(phone1);
  assert.deepEqual([mine.id, mine.title, mine.is_mine], [e, 'Konser', true]);
  for (const user of [phone2, staff, guest]) assert.equal((await list(user))[0].is_mine, false);
  assert.ok(!('created_by' in mine));
  await assert.rejects(as(phone1, 'select created_by from public.events'), /permission denied/);
  await assert.rejects(as(phone1, 'delete from public.events'), /permission denied/);
  for (const user of [phone2, staff]) await assert.rejects(remove(user, e), /kendi eklediğin/);
  await assert.rejects(as(null, 'select * from public.list_events()', [], 'anon'), /permission denied/);
  await assert.rejects(event(phone1, '-3 hours', '-1 hour'), /geçmiş/);
  await assert.rejects(event(phone1, '3 hours', '1 hour'), /check constraint/);
  await assert.rejects(event(phone1, '1 hour', '15 days 2 hours'), /check constraint/);
  for (let i = 0; i < 2; i++) await event(phone1);
  await assert.rejects(event(phone1), /en fazla 3/);
  await remove(phone1, e);
  assert.equal((await list(phone1)).length, 2);
});
await test('etkinlik görseli yalnızca ekleyenin kendi yüklediği dosyadır', async () => {
  const publish = (image) => as(phone2, `select public.publish_event('Sergi', '', 'culture', 'p',
    '', 'Resim Topluluğu', now(), now() + interval '1 hour', $1)`, [image]);
  const url = (user) => `https://abc.supabase.co/storage/v1/object/public/report-photos/${user}/1_a.jpg`;
  for (const bad of ['https://kotu.com/a.jpg', url(phone1), url(phone2) + '?x=1', '/data/afis.jpg']) {
    await assert.rejects(publish(bad), /görseli geçersiz/, bad);
  }
  await publish(url(phone2));
  const row = (await as(guest, 'select * from public.list_events()')).find((e) => e.title === 'Sergi');
  assert.equal(row.image_url, url(phone2));
});
await test('başvuruyu sahibi ve görevli okur, kimlik görünmez, yanıt ulaşır', async () => {
  const submit = (user, text = 'Kalorifer yanmıyor.') => as(user,
    `select public.submit_request('complaint', 'heating', 'p_fuat_sezgin', $1) as id`, [text]);
  const list = (user) => as(user, 'select * from public.list_requests()');
  const answer = (user, r, status, reply = '') =>
    as(user, 'select public.answer_request($1, $2, $3)', [r, status, reply]);
  const [{ id: r }] = await submit(phone1);
  assert.equal((await list(phone2)).length, 0);
  assert.equal((await list(phone1))[0].is_mine, true);
  const [seen] = await list(staff);
  assert.equal(seen.is_mine, false);
  assert.ok(!('created_by' in seen));
  for (const user of [phone1, staff]) {
    await assert.rejects(as(user, 'select * from public.requests'), /permission denied/);
  }
  await assert.rejects(as(null, 'select * from public.list_requests()', [], 'anon'), /permission denied/);
  await assert.rejects(answer(phone1, r, 'done'), /görevli/);
  await assert.rejects(answer(staff, r, 'declined', '  '), /neden/);
  await assert.rejects(answer(staff, r, 'yok'), /check constraint/);
  await answer(staff, r, 'done', 'Onarıldı');
  const [mine] = await list(phone1);
  assert.deepEqual([mine.status, mine.reply], ['done', 'Onarıldı']);
  await assert.rejects(submit(phone1, ' kısa      '), /check constraint/);
  for (let i = 0; i < 4; i++) await submit(phone1);
  await assert.rejects(submit(phone1), /en fazla 5/);
  assert.equal((await list(staff)).at(-1).id, r, 'kapanan başvuru sona iner');
});
await test('kayıp kart: ad gizli, yeri yalnızca adı eşleşen görür, alınca silinir', async () => {
  const [finder, owner, thief] = ['d1', 'd2', 'd3'].map((x) => `00000000-0000-0000-0000-0000000000${x}`);
  for (const [u, mail] of [[finder, 'bulan@ogr.atauni.edu.tr'],
    [owner, 'sukru.ozcelik21@ogr.atauni.edu.tr'], [thief, 'kotu.niyet@ogr.atauni.edu.tr']]) {
    await db.query('insert into auth.users (id, email) values ($1, $2)', [u, mail]);
  }
  const found = (user, name, note = 'Danışma', kind = 'student') => as(user,
    'select public.report_found_card($1, $2, $3, $4, $5)', [kind, name, 'p_a', 'p_b', note]);
  const search = (user, name) => as(user, 'select public.search_lost_card($1)', [name]);
  const list = (user) => as(user, 'select * from public.list_lost_cards()');
  const close = (user, c) => as(user, 'select public.close_lost_card($1)', [c]);

  await assert.rejects(found(guest, 'Ali Veli'), /üniversite e-postan/);
  await assert.rejects(found(finder, 'Ali'), /adı ve soyadı/);
  await assert.rejects(found(finder, 'Ali Veli 123'), /rakam/);
  await assert.rejects(found(finder, 'Ali Veli', 'Ara: 0555 123 45 67'), /numarası/);
  await assert.rejects(found(finder, 'Ali Veli', 'Danışma', 'pasaport'), /check constraint/);
  await found(finder, 'Şükrü Can ÖZÇELİK', 'Kat 2 oda 214');

  // Listede tam ad ve bırakıldığı yer yoktur.
  const [seen] = await list(thief);
  assert.equal(seen.masked_name, 'Ş••• C••• Ö•••');
  assert.deepEqual([seen.is_match, seen.may_be_mine, seen.delivered_place_id, seen.delivery_note],
    [false, false, null, null]);
  assert.ok(!('tokens' in seen) && !('created_by' in seen));
  await assert.rejects(as(thief, 'select * from public.lost_cards'), /permission denied/);
  await assert.rejects(as(thief, 'select * from public.lost_card_searches'), /permission denied/);
  await assert.rejects(as(null, 'select * from public.list_lost_cards()', [], 'anon'), /permission denied/);
  await assert.rejects(close(thief, seen.id), /kapatamazsın/);

  // E-posta yalnızca ipucu verir; yer, ad yazılınca açılır.
  let [mine] = await list(owner);
  assert.deepEqual([mine.may_be_mine, mine.delivered_place_id], [true, null]);
  await assert.rejects(close(owner, mine.id), /kapatamazsın/);
  await search(owner, 'sukru özçelik');
  [mine] = await list(owner);
  assert.deepEqual([mine.is_match, mine.may_be_mine, mine.delivered_place_id, mine.delivery_note],
    [true, false, 'p_b', 'Kat 2 oda 214']);
  assert.equal((await as(owner, 'select * from public.my_lost_card_search()'))[0].name, 'sukru özçelik');
  assert.equal((await list(staff))[0].delivered_place_id, 'p_b');

  // Ad deneyerek avlanma sınırlıdır; tek kelime ya da ad yığını olmaz.
  await assert.rejects(search(thief, 'Şükrü'), /adı ve soyadı/);
  await assert.rejects(search(thief, 'Ali Veli Şükrü Can Özçelik'), /bir kişinin/);
  for (const name of ['Ali Veli', 'Ayşe Fatma', 'Can Demir']) await search(thief, name);
  await assert.rejects(search(thief, 'Şükrü Özçelik'), /en fazla 3/);
  assert.equal((await list(thief))[0].is_match, false);

  await close(owner, mine.id);
  assert.equal((await db.query('select * from public.lost_cards')).rows.length, 0);
  // Arama sürer: sonradan bulunan kart da eşleşir, durdurunca eşleşmez.
  await found(finder, 'ŞÜKRÜ ÖZÇELİK', 'Güvenlik', 'bank');
  assert.equal((await list(owner))[0].is_match, true);
  await as(owner, 'select public.stop_lost_card_search()');
  assert.equal((await list(owner))[0].is_match, false);
  await db.query(`update public.lost_cards set created_at = now() - interval '31 days'`);
  assert.equal((await list(finder)).length, 0);
  await found(finder, 'Işıl İnce');
  const all = (await db.query('select masked_name from public.lost_cards')).rows;
  assert.deepEqual(all, [{ masked_name: 'I••• İ•••' }], 'eski kayıt silinir');
  for (let i = 0; i < 4; i++) await found(finder, 'Işıl İnce');
  await assert.rejects(found(finder, 'Işıl İnce'), /en fazla 5/);
});
await test('yönetici: e-posta ve şifreyle girer, görevli onaylar, içerik kaldırır, engeller, duyurur', async () => {
  const [admin, person, bad, badAgain] = ['f1', 'f2', 'f3', 'f4'].map((x) => `00000000-0000-0000-0000-0000000000${x}`);
  for (const [u, mail] of [[admin, 'yonet@ogr.atauni.edu.tr'], [person, null],
    [bad, 'kotu@ogr.atauni.edu.tr'], [badAgain, 'kotu+2@ogr.atauni.edu.tr']]) {
    await db.query('insert into auth.users (id, email) values ($1, $2)', [u, mail]);
  }
  const call = async (user, sql, params = []) => Object.values((await as(user, `select public.${sql}`, params))[0])[0];
  const [mail, pass] = ['Admin@Example.com', 'Cok-Gizli-1'];
  const enterAdmin = (user, e, p) => call(user, 'admin_sign_in($1, $2)', [e, p]);
  await assert.rejects(call(admin, 'create_admin($1, $2)', [mail, pass]), /permission denied/);
  await assert.rejects(db.query(`select public.create_admin('a@b', '...')`), /en az 8/);
  await db.query('select public.create_admin($1, $2)', [mail, pass]);

  // Yetkisiz kimse, görevli de, panel işlemi yapamaz.
  const x = phone1;
  for (const user of [bad, staff, guest]) {
    for (const [sql, params] of [['admin_overview()'], ['admin_set_staff($1, $2)', ['a', 'approve']],
      ['admin_remove($1, $2)', ['event', x]], ['admin_unblock($1)', [x]], ['admin_announce($1, 1)', ['Selam']]]) {
      await assert.rejects(call(user, sql, params), /yönetici olmalısın/, sql);
    }
  }
  for (const t of ['admins', 'admin_accounts', 'admin_log', 'blocked_people', 'announcements']) {
    await assert.rejects(as(admin, `select * from public.${t}`), /permission denied/);
  }
  await assert.rejects(as(admin, 'select * from public.admin_content()'), /permission denied/);
  assert.equal(await enterAdmin(bad, 'yok@example.com', pass), 'wrong');
  for (let i = 0; i < 4; i++) assert.equal(await enterAdmin(bad, mail, 'yanlis'), 'wrong');
  assert.equal(await enterAdmin(bad, mail, pass), 'wait');
  assert.equal(await enterAdmin(admin, ' admin@example.com', pass), 'ok', 'başkası kilitlemez');
  assert.equal(await call(admin, 'is_admin()'), true);

  // Görevli onayı ve yetki alma
  assert.equal(await call(person, `staff_register('usta@atauni.edu.tr', 'Sifre123')`), 'pending');
  const enter = () => call(person, `staff_sign_in('usta@atauni.edu.tr', 'Sifre123')`);
  let o = await call(admin, 'admin_overview()');
  assert.equal(o.staff.find((s) => s.email === 'usta@atauni.edu.tr').approved, false);
  await call(admin, `admin_set_staff('usta@atauni.edu.tr', 'approve')`);
  assert.equal(await enter(), 'ok');
  assert.equal(await call(person, 'is_staff()'), true);
  await call(admin, `admin_set_staff('usta@atauni.edu.tr', 'revoke')`);
  assert.equal(await call(person, 'is_staff()'), false);
  assert.equal(await enter(), 'pending');
  await assert.rejects(call(admin, `admin_set_staff('yok@atauni.edu.tr', 'approve')`), /bulunamadı/);

  // İçerik kaldırma ve engelleme
  const fake = await report(bad);
  await as(bad, `select public.add_review('p_a', 'küfür', 1)`);
  o = await call(admin, 'admin_overview()');
  const review = o.content.find((c) => c.detail === 'küfür');
  assert.ok(o.content.some((c) => c.id === fake && c.kind === 'report'));
  assert.ok(!JSON.stringify(o.content).includes('kotu@'), 'içerikte yazanın kimliği yok');
  await call(admin, 'admin_remove($1, $2)', ['report', fake]);
  assert.equal(await read(fake), undefined);
  assert.equal((await call(bad, 'my_gamification_stats()')).points, 15, 'sahte ihbar puan bırakmaz');
  await call(admin, 'admin_remove($1, $2, true)', ['review', review.id]);
  await assert.rejects(call(admin, 'admin_remove($1, $2)', ['review', review.id]), /zaten kaldırılmış/);
  for (const user of [bad, badAgain]) await assert.rejects(report(user), /engellendi/);
  assert.ok((await as(bad, 'select id from public.reports')).length >= 0, 'engelli okuyabilir');
  const staffReport = (await db.query(`insert into public.reports (type, lat, lng, severity, created_by, expires_at)
    values ('ice', 39.9, 41.245, 3, '${staff}', now() + interval '1 hour') returning id`)).rows[0].id;
  await assert.rejects(call(admin, 'admin_remove($1, $2, true)', ['report', staffReport]), /görevli engellenemez/);
  assert.ok(await read(staffReport), 'engellenemeyince içerik de silinmez');
  await call(admin, 'admin_remove($1, $2)', ['report', staffReport]);
  o = await call(admin, 'admin_overview()');
  assert.equal(o.blocked[0].person, 'kotu@ogr.atauni.edu.tr');
  await call(admin, 'admin_unblock($1)', [o.blocked[0].id]);
  await report(bad);

  // Duyuru
  const current = (user) => as(user, 'select text from public.active_announcement()');
  await assert.rejects(call(admin, `admin_announce('Kar tatili', 999)`), /7 gün/);
  await call(admin, `admin_announce('Kar tatili', 5)`);
  await call(admin, `admin_announce(' Yemekhane kapalı ', 5)`);
  assert.deepEqual(await current(guest), [{ text: 'Yemekhane kapalı' }]);
  await call(admin, `admin_announce('', 1)`);
  assert.equal((await current(guest)).length, 0);
  o = await call(admin, 'admin_overview()');
  assert.equal(o.log[0].action, 'Duyuru kaldırıldı');
  assert.equal(o.log[0].admin, 'admin@example.com');

  // Şifre değişince ve hesap silinince yetki düşer.
  await db.query('select public.create_admin($1, $2)', [mail, 'Yeni-Sifre-2']);
  assert.equal(await call(admin, 'is_admin()'), false);
  assert.equal(await enterAdmin(admin, mail, pass), 'wrong');
  assert.equal(await enterAdmin(admin, mail, 'Yeni-Sifre-2'), 'ok');
  await db.exec('delete from public.admin_accounts');
  await assert.rejects(call(admin, 'admin_overview()'), /yönetici olmalısın/);
});
await test('başvurular çıkıp aynı e-postayla yeniden girince kaybolmaz', async () => {
  const [first, again, other] = ['01', '02', '03'].map((x) => `00000000-0000-0000-0000-0000000001${x}`);
  for (const u of [first, again, other]) await db.query('insert into auth.users (id) values ($1)', [u]);
  await as(first, `select public.student_register('basvuru@ogr.atauni.edu.tr', 'Sifre123')`);
  const [{ id: r }] = await as(first,
    `select public.submit_request('request', 'other', null, 'Kütüphane geç kapansın.') as id`);
  assert.equal(
    (await as(again, `select public.student_sign_in('basvuru@ogr.atauni.edu.tr', 'Sifre123') as r`))[0].r,
    'ok',
  );
  const mine = await as(again, 'select * from public.list_requests()');
  assert.deepEqual(mine.map((x) => [x.id, x.is_mine]), [[r, true]]);
  await as(other, `select public.student_register('baskasi@ogr.atauni.edu.tr', 'Sifre123')`);
  assert.equal((await as(other, 'select * from public.list_requests()')).length, 0);
  assert.equal((await as(guest, 'select * from public.list_requests()')).length, 0);
  const seen = (await as(staff, 'select * from public.list_requests()')).find((x) => x.id === r);
  assert.equal(seen.is_mine, false);
});
await test('giriş sınırı oturum ve e-posta başınadır; kimse herkesi kilitleyemez', async () => {
  const user = (n) => `00000000-0000-0000-0000-0000000002${n.toString(16).padStart(2, '0')}`;
  for (let i = 0; i < 60; i++) await db.query('insert into auth.users (id) values ($1)', [user(i)]);
  const student = async (u, email, pass) => (await as(u,
    'select public.student_sign_in($1, $2) as r', [email, pass]))[0].r;
  const staffIn = async (u, email, pass) => (await as(u,
    'select public.staff_sign_in($1, $2) as r', [email, pass]))[0].r;

  // Başka adreslere yapılan 200 deneme kimseyi kilitlemez.
  await db.exec(`insert into public.student_login_attempts (user_id, email)
      select gen_random_uuid(), 'x' || g || '@ogr.atauni.edu.tr' from generate_series(1, 200) g;
    insert into public.staff_attempts (user_id, email)
      select gen_random_uuid(), 'x' || g || '@atauni.edu.tr' from generate_series(1, 200) g;`);
  await as(user(0), `select public.student_register('hedef@ogr.atauni.edu.tr', 'Sifre123')`);
  await as(user(0), `select public.student_register('diger@ogr.atauni.edu.tr', 'Sifre123')`);
  assert.equal(await student(user(1), 'hedef@ogr.atauni.edu.tr', 'Sifre123'), 'ok');

  // Tek adrese farklı oturumlardan 25 yanlış şifre o adresi bekletir.
  for (let i = 2; i < 27; i++) {
    assert.equal(await student(user(i), ' Hedef@ogr.atauni.edu.tr', 'yanlis'), 'wrong');
  }
  assert.equal(await student(user(27), 'hedef@ogr.atauni.edu.tr', 'Sifre123'), 'wait');
  assert.equal(await student(user(27), 'diger@ogr.atauni.edu.tr', 'Sifre123'), 'ok');
  const rows = (await db.query(`select count(*)::int as n from public.student_login_attempts
    where email = 'hedef@ogr.atauni.edu.tr' and user_id = $1`, [user(2)])).rows;
  assert.equal(rows[0].n, 1, 'deneme oturum ve adresle kaydedilir');

  // Görevli girişi de aynı kurala uyar.
  await as(user(30), `select public.staff_register('usta2@atauni.edu.tr', 'Sifre123')`);
  await db.exec(`update public.staff_accounts set approved = true where email = 'usta2@atauni.edu.tr'`);
  assert.equal(await staffIn(user(31), 'usta2@atauni.edu.tr', 'Sifre123'), 'ok');
  for (let i = 32; i < 57; i++) {
    assert.equal(await staffIn(user(i), 'usta2@atauni.edu.tr', 'yanlis'), 'wrong');
  }
  assert.equal(await staffIn(user(57), 'usta2@atauni.edu.tr', 'Sifre123'), 'wait');
  assert.equal(await staffIn(user(57), 'yok2@atauni.edu.tr', 'yanlis'), 'wrong');
  await assert.rejects(as(user(1), 'select * from public.student_login_attempts'), /permission denied/);
  await assert.rejects(as(user(1), 'select * from public.staff_attempts'), /permission denied/);
});
await test('yetkisi alınan görevli, eski kod girişiyle görevli kalamaz', async () => {
  const [admin, person] = ['a0', 'a1'].map((x) => `00000000-0000-0000-0000-0000000003${x}`);
  for (const u of [admin, person]) await db.query('insert into auth.users (id) values ($1)', [u]);
  const call = async (user, sql, params = []) => Object.values((await as(user, `select public.${sql}`, params))[0])[0];
  await db.query(`select public.create_admin('guvenlik@example.com', 'Cok-Gizli-9')`);
  assert.equal(await call(admin, `admin_sign_in('guvenlik@example.com', 'Cok-Gizli-9')`), 'ok');
  const code = (await db.query("select public.create_staff_code('Veli Usta') as c")).rows[0].c;

  // Önce kodla, sonra onaylı hesapla girer; yetki alınınca görevlilik biter.
  assert.equal(await call(person, 'staff_sign_in($1, $2)', ['veli@atauni.edu.tr', code]), 'ok');
  assert.equal(await call(person, `staff_register('veli@atauni.edu.tr', 'Sifre123')`), 'pending');
  await call(admin, `admin_set_staff('veli@atauni.edu.tr', 'approve')`);
  assert.equal(await call(person, `staff_sign_in('veli@atauni.edu.tr', 'Sifre123')`), 'ok');
  assert.equal(await call(person, 'is_staff()'), true);
  await call(admin, `admin_set_staff('veli@atauni.edu.tr', 'revoke')`);
  assert.equal(await call(person, 'is_staff()'), false);
  assert.equal(await call(person, `staff_sign_in('veli@atauni.edu.tr', 'Sifre123')`), 'pending');
  await db.exec("delete from public.admin_accounts where email = 'guvenlik@example.com'");
});
await test('etkinlik tablosu doğrudan okunamaz, eski mekân yayını kalkmıştır', async () => {
  await assert.rejects(as(phone1, 'select title from public.events'), /permission denied/);
  const policies = (await db.query(
    `select policyname from pg_policies where schemaname = 'public' and tablename = 'events'`)).rows;
  assert.equal(policies.length, 0);
  const published = (await db.query(`select tablename from pg_publication_tables
    where pubname = 'supabase_realtime' order by tablename`)).rows.map((r) => r.tablename);
  assert.ok(!published.includes('place_pulses'));
  assert.ok(published.includes('reports'));
  // Yayından çıkarma adımı ikinci kez çalışınca da hata vermez.
  const migration = readFileSync(new URL('0020_guvenlik_ve_oturum.sql', folder), 'utf8');
  await db.exec(migration.slice(migration.indexOf('do $yayin$'), migration.indexOf('end $yayin$;') + 12));
  assert.ok((await as(phone1, 'select * from public.list_events()')).length >= 0);
});
await test('10 dakikada 10 ihbardan fazlası engellenir', async () => {
  for (let i = 0; i < 10; i++) await report(staff);
  await assert.rejects(report(staff), /Çok sık/);
});
await test('kampüs puanı gerçek katkılardan sunucuda hesaplanır', async () => {
  const [puan1, puan2] = ['c1', 'c2'].map(
    (x) => `00000000-0000-0000-0000-0000000000${x}`,
  );
  for (const [u, mail] of [
    [puan1, 'puan1@ogr.atauni.edu.tr'],
    [puan2, 'puan2@ogr.atauni.edu.tr'],
  ]) {
    await db.query('insert into auth.users (id, email) values ($1, $2)', [u, mail]);
  }

  const initial = (await as(puan1, 'select public.my_gamification_stats() as s'))[0].s;
  assert.equal(initial.points, 0);

  const r = await report(puan1, 'ice'); // +20
  await vote(puan2, r, true); // puan2 +5 (başkasının ihbarını doğruladı)
  await as(puan1, `select public.add_review('p_fuat_sezgin', 'Sıcak ve sakin', 5)`); // +15
  await as(staff, 'select public.resolve_report($1)', [r]); // puan1 +30 görevli bonusu

  const stats1 = (await as(puan1, 'select public.my_gamification_stats() as s'))[0].s;
  assert.deepEqual(
    [
      stats1.points,
      stats1.hazardReportCount,
      stats1.totalReportCount,
      stats1.confirmVoteCount,
      stats1.placePulseCount,
      stats1.reviewCount,
      stats1.staffResolvedBonusCount,
    ],
    [65, 1, 1, 0, 0, 1, 1],
  );

  const stats2 = (await as(puan2, 'select public.my_gamification_stats() as s'))[0].s;
  assert.deepEqual([stats2.points, stats2.confirmVoteCount], [5, 1]);

  await assert.rejects(
    as(puan1, 'select * from public.place_pulse_events'),
    /permission denied/,
  );
  await assert.rejects(
    as(null, 'select public.my_gamification_stats()', [], 'anon'),
    /permission denied/,
  );
});
console.log(`${passed} kural testi geçti`);
