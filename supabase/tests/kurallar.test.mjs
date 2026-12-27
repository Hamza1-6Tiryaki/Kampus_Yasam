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
  assert.equal(await minutes(await report(phone3)), 720);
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
  for (const args of [`'ice', 41.0, 29.0, 3`, `'ice', 39.9, 41.245, 9`, `'yok', 39.9, 41.245, 3`,
    `'ice', 39.9, 41.245, 3, null, '/data/foto.jpg'`]) {
    await assert.rejects(as(phone1, `select public.submit_report(${args})`), /check constraint/, args);
  }
  await assert.rejects(as(phone1, `select public.add_review('p', $1, 5)`, ['ş'.repeat(141)]), /check constraint/);
  await assert.rejects(as(phone1, `select public.submit_pulse('p', 150)`), /check constraint/);
});
await test('misafir ve üniversite dışı hesap okur ama yazamaz', async () => {
  const r = await report(phone1);
  for (const user of [guest, outsider]) {
    assert.equal((await as(user, 'select id from public.reports where id = $1', [r])).length, 1);
    await assert.rejects(report(user), /üniversite e-postan/);
    await assert.rejects(vote(user, r, true), /üniversite e-postan/);
    await assert.rejects(as(user, `select public.submit_pulse('p', 10)`), /üniversite e-postan/);
    await assert.rejects(as(user, `select public.add_review('p', 'x', 5)`), /üniversite e-postan/);
    await assert.rejects(as(user, 'select public.resolve_report($1)', [r]), /üniversite e-postan/);
  }
});
await test('profil e-postası onay kodu olmadan kaydedilir ve yazma yetkisi verir', async () => {
  const anonMember = id(8);
  await db.query(`insert into auth.users (id, email) values ($1, null)`, [anonMember]);
  await assert.rejects(
    as(anonMember, `select public.set_profile_email('kisi@gmail.com')`),
    /Üniversite e-postanı yaz/,
  );
  await assert.rejects(
    as(anonMember, `insert into public.profiles values ('${anonMember}', 'a@ogr.atauni.edu.tr')`),
    /permission denied/,
  );
  const saved = (await as(anonMember, `select public.set_profile_email('  Ali.Veli@Ogr.Atauni.edu.tr ') as e`))[0].e;
  assert.equal(saved, 'ali.veli@ogr.atauni.edu.tr');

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
  const join = (user, email) => as(user, 'select public.set_profile_email($1)', [email]);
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
await test('mekân durumu güncellenir', async () => {
  await as(phone1, `select public.submit_pulse('p_fuat_sezgin', 90, false)`);
  await as(phone2, `select public.submit_pulse('p_fuat_sezgin', 25)`);
  const rows = await as(phone3, 'select * from public.place_pulses');
  assert.deepEqual([rows.length, rows[0].occupancy_percent, rows[0].has_free_outlets], [1, 25, null]);
});
await test('10 dakikada 10 ihbardan fazlası engellenir', async () => {
  for (let i = 0; i < 10; i++) await report(staff);
  await assert.rejects(report(staff), /Çok sık/);
});
await test('yemekhane katılım sayacı kişi başına günde 1 kez sayılır', async () => {
  await assert.rejects(
    as(guest, `select public.mark_dining_attendance('p_merkezi_yemekhane')`),
    /üniversite e-postan/,
  );
  const c1 = (await as(phone1, `select public.mark_dining_attendance('p_merkezi_yemekhane') as c`))[0].c;
  const c2 = (await as(phone1, `select public.mark_dining_attendance('p_merkezi_yemekhane') as c`))[0].c;
  assert.deepEqual([c1, c2], [1, 1]);
  const c3 = (await as(phone2, `select public.mark_dining_attendance('p_merkezi_yemekhane') as c`))[0].c;
  assert.equal(c3, 2);
  const today = await as(phone1, `select * from public.dining_attendance_today()`);
  const row = today.find((r) => r.place_id === 'p_merkezi_yemekhane');
  assert.deepEqual([row.attend_count, row.me_attending], [2, true]);
  await assert.rejects(
    as(phone1, `select * from public.dining_attendance`),
    /permission denied/,
  );
});
await test('my_gamification_stats puanları sunucudan doğru hesaplar', async () => {
  const stats = (await as(phone1, `select public.my_gamification_stats() as s`))[0].s;
  assert.equal(typeof stats.points, 'number');
  assert.ok(stats.points >= 20);
  assert.ok(stats.totalReportCount >= 1);
});
console.log(`${passed} kural testi geçti`);
