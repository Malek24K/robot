/**
 * Real, local Postgres/WASM tests. No hosted URL, token, HTTP or real order.
 * Install @electric-sql/pglite@0.6.0 with --ignore-scripts, or set
 * VIMO_PGLITE_MODULE to its local dist/index.js. PGlite uses one connection;
 * advisory-lock acquisition is checked, not multi-backend race timing.
 */
import assert from 'node:assert/strict';
import { randomUUID, createHash } from 'node:crypto';
import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { dirname, resolve, isAbsolute } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const modulePath = process.env.VIMO_PGLITE_MODULE ?? '@electric-sql/pglite';
const { PGlite } = await import(isAbsolute(modulePath) ? pathToFileURL(modulePath).href : modulePath);
const output = resolve(process.env.VIMO_SHOP_TEST_OUTPUT ?? resolve(here, '../validation/backend'));
await mkdir(output, { recursive: true });
const migration = await readFile(resolve(here, 'shop_orders.sql'), 'utf8');
const db = new PGlite();
const records = [];
const fixtures = [];
const customer = Object.freeze({ name: 'مستخدم تجريبي', phone: '+15555550123', city: 'مدينة تجريبية', note: '' });
const catalog = ['vimo_robot', 'headset', 'camping_backpack', 'backpack', 'phone_holder', 'head_bow', 'necktie', 'boots_pink', 'boots_black'];
const rpcSql = 'SELECT public.create_shop_order_request($1::uuid, $2::text[], $3::jsonb) AS receipt';
const sha = (text) => createHash('sha256').update(text).digest('hex');

async function asRole(role, user, run) {
  assert.ok(['anon', 'authenticated', 'service_role'].includes(role));
  return db.transaction(async (tx) => {
    await tx.exec(`SET LOCAL ROLE ${role}`);
    await tx.query("SELECT pg_catalog.set_config('request.jwt.claim.sub', $1, true)", [user ?? '']);
    return run(tx);
  });
}
async function request(user, requestId = randomUUID(), products = ['vimo_robot'], details = customer, role = 'authenticated') {
  return asRole(role, user, async (tx) => (await tx.query(rpcSql, [requestId, products, JSON.stringify(details)])).rows[0].receipt);
}
async function count(user) {
  return Number((await db.query('SELECT count(*) AS total FROM public.vimo_shop_orders WHERE buyer_id = $1::uuid', [user])).rows[0].total);
}
function errorIs(receipt, code) {
  assert.deepEqual(receipt, { ok: false, error: code });
}
function receiptIs(receipt, requestId, products) {
  assert.equal(receipt.ok, true);
  assert.match(receipt.order_id, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i);
  assert.match(receipt.reference, /^VIMO-[1-9][0-9]*$/);
  assert.equal(receipt.status, 'requested');
  assert.equal(receipt.request_id, requestId);
  assert.deepEqual(receipt.product_ids, [...products].sort());
  assert.deepEqual(Object.keys(receipt).sort(), ['ok', 'order_id', 'product_ids', 'reference', 'request_id', 'status'].sort());
}
async function denied(run) {
  await assert.rejects(run, (error) => error.code === '42501', 'Postgres must reject permission, not silently accept the operation');
}
async function test(name, run) {
  const start = Date.now();
  try {
    await run();
    records.push({ name, status: 'passed', milliseconds: Date.now() - start });
    console.log('PASS', name);
  } catch (error) {
    records.push({ name, status: 'failed', milliseconds: Date.now() - start, error: String(error) });
    console.error('FAIL', name, error);
  }
}

let version;
try {
  await db.exec(`
    CREATE ROLE anon NOLOGIN NOINHERIT;
    CREATE ROLE authenticated NOLOGIN NOINHERIT;
    CREATE ROLE service_role NOLOGIN NOINHERIT BYPASSRLS;
    CREATE SCHEMA auth;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
      $$ SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    GRANT USAGE ON SCHEMA auth TO anon, authenticated, service_role;
    GRANT EXECUTE ON FUNCTION auth.uid() TO anon, authenticated, service_role;
  `);
  version = (await db.query('SELECT version() AS version')).rows[0].version;
  await db.exec(migration);

  await test('migration seeds exactly the nine approved products', async () => {
    const rows = (await db.query('SELECT id, name, accepting_orders FROM public.vimo_shop_products ORDER BY sort_order')).rows;
    assert.deepEqual(rows.map((row) => row.id), catalog);
    assert.ok(rows.every((row) => row.name.length > 0 && row.accepting_orders));
  });

  await test('RPC is security definer with empty search path and authenticated-only execute', async () => {
    const row = (await db.query(`SELECT p.prosecdef, p.proconfig,
      has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_execute,
      has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_execute,
      has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_execute
      FROM pg_proc p WHERE p.oid = 'public.create_shop_order_request(uuid,text[],jsonb)'::regprocedure`)).rows[0];
    assert.equal(row.prosecdef, true);
    assert.ok(row.proconfig.some((value) => value === 'search_path=""' || value === 'search_path='));
    assert.equal(row.anon_execute, false);
    assert.equal(row.authenticated_execute, true);
    assert.equal(row.service_execute, false);
  });

  await test('anonymous RPC is denied even with a spoofed local UID setting', async () => {
    await denied(() => request(randomUUID(), randomUUID(), ['vimo_robot'], customer, 'anon'));
  });

  await test('authenticated caller without server identity receives AUTH_REQUIRED', async () => {
    errorIs(await request(null), 'AUTH_REQUIRED');
  });

  await test('null request UUID is rejected without a write', async () => {
    const user = randomUUID();
    errorIs(await request(user, null), 'INVALID_REQUEST');
    assert.equal(await count(user), 0);
  });

  await test('robot is mandatory and duplicate, unknown, empty, null and oversized product lists are rejected', async () => {
    const user = randomUUID();
    for (const ids of [[], null, ['backpack'], ['vimo_robot', 'vimo_robot'], ['vimo_robot', null], ['vimo_robot', 'unknown'], [...catalog, 'extra']]) {
      errorIs(await request(user, randomUUID(), ids), 'INVALID_PRODUCTS');
    }
    const receipt = await asRole('authenticated', user, async (tx) => (await tx.query(
      `SELECT public.create_shop_order_request($1::uuid, ARRAY[['vimo_robot','backpack']], $2::jsonb) AS receipt`,
      [randomUUID(), JSON.stringify(customer)],
    )).rows[0].receipt);
    errorIs(receipt, 'INVALID_PRODUCTS');
    assert.equal(await count(user), 0);
  });

  await test('customer must be an object of known string fields', async () => {
    const user = randomUUID();
    for (const details of [null, [], 'text', {}, { ...customer, name: 12 }, { ...customer, phone: null }, { ...customer, note: null }, { ...customer, buyer_id: randomUUID() }]) {
      errorIs(await request(user, randomUUID(), ['vimo_robot'], details), 'INVALID_CUSTOMER');
    }
    assert.equal(await count(user), 0);
  });

  await test('name and city enforce two to eighty Unicode characters', async () => {
    const user = randomUUID();
    for (const field of ['name', 'city']) {
      for (const value of ['م', 'م'.repeat(81), '😀'.repeat(81), '   ']) {
        errorIs(await request(user, randomUUID(), ['vimo_robot'], { ...customer, [field]: value }), 'INVALID_CUSTOMER');
      }
    }
    const id = randomUUID();
    receiptIs(await request(user, id, ['vimo_robot'], { ...customer, name: 'م'.repeat(80), city: '😀'.repeat(80) }), id, ['vimo_robot']);
    assert.equal(await count(user), 1);
  });

  await test('Arabic and Persian phone digits and spacing normalize to the same stored values', async () => {
    const user = randomUUID(), id = randomUUID();
    const result = await request(user, id, ['vimo_robot'], {
      name: '  مستخدم\t  تجريبي  ', city: '\u00a0مدينة\nتجريبية\u00a0',
      phone: ' +١ (٥٥٥) ۵۵۵-۰۱۲۳ ', note: '  سطر أول\nسطر ثانٍ\tملاحظة  ',
    });
    receiptIs(result, id, ['vimo_robot']);
    const row = (await db.query('SELECT customer FROM public.vimo_shop_orders WHERE id = $1::uuid', [result.order_id])).rows[0];
    assert.deepEqual(row.customer, { name: customer.name, city: customer.city, phone: customer.phone, note: 'سطر أول\nسطر ثانٍ\tملاحظة' });
  });

  await test('malformed phones fail and seven- and fifteen-digit bounds pass', async () => {
    const user = randomUUID();
    for (const phone of ['123456', '1'.repeat(16), '++12345678', '1234+5678', 'abc1234567', '١٢٣٤٥٦\u0001٧']) {
      errorIs(await request(user, randomUUID(), ['vimo_robot'], { ...customer, phone }), 'INVALID_CUSTOMER');
    }
    for (const phone of ['1234567', '+123456789012345']) {
      const id = randomUUID();
      receiptIs(await request(user, id, ['vimo_robot'], { ...customer, phone }), id, ['vimo_robot']);
    }
  });

  await test('notes preserve newline and tab, count Unicode and reject controls or more than five hundred characters', async () => {
    const user = randomUUID();
    for (const note of ['م'.repeat(501), '😀'.repeat(501), 'نص\u0007', 'نص\u007f']) {
      errorIs(await request(user, randomUUID(), ['vimo_robot'], { ...customer, note }), 'INVALID_CUSTOMER');
    }
    for (const field of ['name', 'city']) {
      errorIs(await request(user, randomUUID(), ['vimo_robot'], { ...customer, [field]: 'نص\u000bتجريبي' }), 'INVALID_CUSTOMER');
    }
    const id = randomUUID();
    receiptIs(await request(user, id, ['vimo_robot'], { ...customer, note: '😀'.repeat(500) }), id, ['vimo_robot']);
  });

  await test('valid base robot creates a full UUID and identity-based reference without contact data in its receipt', async () => {
    const user = randomUUID(), id = randomUUID();
    const result = await request(user, id);
    receiptIs(result, id, ['vimo_robot']);
    const row = (await db.query('SELECT * FROM public.vimo_shop_orders WHERE id = $1::uuid', [result.order_id])).rows[0];
    assert.equal(row.buyer_id, user);
    assert.equal(row.reference, `VIMO-${row.order_number}`);
    assert.deepEqual(row.items, [{ id: 'vimo_robot', name: 'فيمو' }]);
    assert.equal(await count(user), 1);
    fixtures.push({ name: 'created_base_request', receipt: result });
  });

  await test('all nine unique approved products can be requested together', async () => {
    const id = randomUUID();
    receiptIs(await request(randomUUID(), id, [...catalog].reverse()), id, catalog);
  });

  await test('same canonical payload replays across reordered IDs and normalized customer text', async () => {
    const user = randomUUID(), id = randomUUID(), ids = ['vimo_robot', 'backpack', 'headset'];
    const first = await request(user, id, ids, { ...customer, note: 'تجربة' });
    const again = await request(user, id, [...ids].reverse(), { name: '  مستخدم\tتجريبي ', phone: '+١٥٥٥٥٥٥٠١٢٣', city: 'مدينة  تجريبية', note: ' تجربة ' });
    assert.deepEqual(again, first);
    assert.equal(await count(user), 1);
    fixtures.push({ name: 'replayed_request', receipt: again });
  });

  await test('same request UUID with different customer details is rejected', async () => {
    const user = randomUUID(), id = randomUUID();
    await request(user, id);
    errorIs(await request(user, id, ['vimo_robot'], { ...customer, city: 'مدينة أخرى' }), 'ID_CONFLICT');
    assert.equal(await count(user), 1);
  });

  await test('same request UUID with different product selection is rejected', async () => {
    const user = randomUUID(), id = randomUUID();
    await request(user, id);
    errorIs(await request(user, id, ['vimo_robot', 'backpack']), 'ID_CONFLICT');
    assert.equal(await count(user), 1);
  });

  await test('two users can use the same request UUID without sharing requests or receipts', async () => {
    const id = randomUUID(), a = randomUUID(), b = randomUUID();
    const first = await request(a, id), second = await request(b, id);
    assert.notEqual(first.order_id, second.order_id);
    assert.notEqual(first.reference, second.reference);
    assert.equal(await count(a), 1);
    assert.equal(await count(b), 1);
  });

  await test('disabled accessory prevents new requests while an existing canonical replay still succeeds', async () => {
    const user = randomUUID(), id = randomUUID(), ids = ['vimo_robot', 'backpack'];
    const first = await request(user, id, ids);
    await db.exec("UPDATE public.vimo_shop_products SET accepting_orders = false WHERE id = 'backpack'");
    try {
      assert.deepEqual(await request(user, id, ids), first);
      errorIs(await request(user, randomUUID(), ids), 'PRODUCT_UNAVAILABLE');
      assert.equal(await count(user), 1);
    } finally {
      await db.exec("UPDATE public.vimo_shop_products SET accepting_orders = true WHERE id = 'backpack'");
    }
  });

  await test('disabled robot prevents any new request', async () => {
    const user = randomUUID();
    await db.exec("UPDATE public.vimo_shop_products SET accepting_orders = false WHERE id = 'vimo_robot'");
    try {
      errorIs(await request(user), 'PRODUCT_UNAVAILABLE');
      assert.equal(await count(user), 0);
    } finally {
      await db.exec("UPDATE public.vimo_shop_products SET accepting_orders = true WHERE id = 'vimo_robot'");
    }
  });

  await test('stored item names come from the approved server catalog', async () => {
    const original = (await db.query("SELECT name FROM public.vimo_shop_products WHERE id = 'headset'")).rows[0].name;
    await db.query("UPDATE public.vimo_shop_products SET name = $1 WHERE id = 'headset'", ['اسم يحدده المالك']);
    try {
      const result = await request(randomUUID(), randomUUID(), ['vimo_robot', 'headset']);
      const row = (await db.query('SELECT items FROM public.vimo_shop_orders WHERE id = $1::uuid', [result.order_id])).rows[0];
      assert.equal(row.items.find((item) => item.id === 'headset').name, 'اسم يحدده المالك');
    } finally {
      await db.query("UPDATE public.vimo_shop_products SET name = $1 WHERE id = 'headset'", [original]);
    }
  });

  await test('RLS lets each authenticated user read only their own contact and order data', async () => {
    const a = randomUUID(), b = randomUUID();
    const mine = await request(a, randomUUID(), ['vimo_robot'], { ...customer, name: 'العميل الأول' });
    const theirs = await request(b, randomUUID(), ['vimo_robot'], { ...customer, name: 'العميل الثاني' });
    const rows = await asRole('authenticated', a, async (tx) => (await tx.query('SELECT id, buyer_id, customer FROM public.vimo_shop_orders')).rows);
    assert.equal(rows.length, 1);
    assert.equal(rows[0].id, mine.order_id);
    assert.equal(rows[0].buyer_id, a);
    assert.equal(rows[0].customer.name, 'العميل الأول');
    assert.ok(!JSON.stringify(rows).includes(theirs.order_id));
    assert.ok(!JSON.stringify(rows).includes('العميل الثاني'));
    const hidden = await asRole('authenticated', a, async (tx) => (await tx.query('SELECT id FROM public.vimo_shop_orders WHERE id = $1::uuid', [theirs.order_id])).rows);
    assert.deepEqual(hidden, []);
  });

  await test('anonymous and identity-less callers cannot read customer orders', async () => {
    await denied(() => asRole('anon', null, (tx) => tx.query('SELECT * FROM public.vimo_shop_orders')));
    const rows = await asRole('authenticated', null, async (tx) => (await tx.query('SELECT * FROM public.vimo_shop_orders')).rows);
    assert.deepEqual(rows, []);
  });

  await test('authenticated callers cannot directly insert, update, delete or truncate requests', async () => {
    const user = randomUUID();
    await request(user);
    for (const sql of [
      `INSERT INTO public.vimo_shop_orders (buyer_id,request_id,product_ids,items,customer,canonical_request) VALUES ('${user}',gen_random_uuid(),ARRAY['vimo_robot'],'[]','{}','{}')`,
      "UPDATE public.vimo_shop_orders SET customer = '{}'::jsonb",
      'DELETE FROM public.vimo_shop_orders',
      'TRUNCATE public.vimo_shop_orders',
    ]) await denied(() => asRole('authenticated', user, (tx) => tx.exec(sql)));
    assert.equal(await count(user), 1);
  });

  await test('authenticated callers cannot write product names or availability', async () => {
    for (const sql of [
      "UPDATE public.vimo_shop_products SET accepting_orders = false",
      "INSERT INTO public.vimo_shop_products(id,name,sort_order) VALUES ('fake','Fake',99)",
      'DELETE FROM public.vimo_shop_products',
    ]) await denied(() => asRole('authenticated', randomUUID(), (tx) => tx.exec(sql)));
  });

  await test('three requests per rolling hour are allowed and replays do not consume a fourth slot', async () => {
    const user = randomUUID(), ids = [randomUUID(), randomUUID(), randomUUID()];
    const first = await request(user, ids[0]);
    for (let i = 0; i < 5; i++) assert.deepEqual(await request(user, ids[0]), first);
    receiptIs(await request(user, ids[1]), ids[1], ['vimo_robot']);
    receiptIs(await request(user, ids[2]), ids[2], ['vimo_robot']);
    errorIs(await request(user), 'RATE_LIMITED');
    assert.deepEqual(await request(user, ids[0]), first);
    assert.equal(await count(user), 3);
  });

  await test('hourly quota is independent for another buyer', async () => {
    const a = randomUUID(), b = randomUUID();
    for (let i = 0; i < 3; i++) assert.equal((await request(a)).ok, true);
    errorIs(await request(a), 'RATE_LIMITED');
    assert.equal((await request(b)).ok, true);
  });

  await test('ten requests per rolling day are enforced when older entries leave the hourly window', async () => {
    const user = randomUUID();
    for (let i = 0; i < 10; i++) {
      assert.equal((await request(user)).ok, true);
      await db.query("UPDATE public.vimo_shop_orders SET created_at = clock_timestamp() - interval '2 hours' WHERE buyer_id = $1::uuid", [user]);
    }
    errorIs(await request(user), 'RATE_LIMITED');
    assert.equal(await count(user), 10);
    await db.query("UPDATE public.vimo_shop_orders SET created_at = clock_timestamp() - interval '25 hours' WHERE buyer_id = $1::uuid", [user]);
    assert.equal((await request(user)).ok, true);
    assert.equal(await count(user), 11);
  });

  await test('RPC acquires a real transaction advisory lock which is released at commit', async () => {
    await asRole('authenticated', randomUUID(), async (tx) => {
      const result = (await tx.query(rpcSql, [randomUUID(), ['vimo_robot'], JSON.stringify(customer)])).rows[0].receipt;
      assert.equal(result.ok, true);
      const locks = (await tx.query("SELECT count(*) AS n FROM pg_locks WHERE locktype = 'advisory' AND pid = pg_backend_pid() AND granted")).rows[0];
      assert.ok(Number(locks.n) >= 1);
    });
    const after = (await db.query("SELECT count(*) AS n FROM pg_locks WHERE locktype = 'advisory' AND pid = pg_backend_pid() AND granted")).rows[0];
    assert.equal(Number(after.n), 0);
  });

  await test('rolling back the transaction leaves no request and allows a later retry', async () => {
    const user = randomUUID(), id = randomUUID();
    await assert.rejects(() => asRole('authenticated', user, async (tx) => {
      const result = (await tx.query(rpcSql, [id, ['vimo_robot'], JSON.stringify(customer)])).rows[0].receipt;
      assert.equal(result.ok, true);
      throw new Error('intentional local rollback');
    }), /intentional local rollback/);
    assert.equal(await count(user), 0);
    receiptIs(await request(user, id), id, ['vimo_robot']);
  });

  await test('migration rerun preserves requests and owner product names and availability', async () => {
    const user = randomUUID(), id = randomUUID();
    const first = await request(user, id, ['vimo_robot', 'necktie']);
    await db.exec("UPDATE public.vimo_shop_products SET name = 'اسم المالك المحفوظ', accepting_orders = false WHERE id = 'necktie'");
    const before = (await db.query('SELECT * FROM public.vimo_shop_orders ORDER BY order_number')).rows;
    await db.exec(migration);
    const after = (await db.query('SELECT * FROM public.vimo_shop_orders ORDER BY order_number')).rows;
    assert.deepEqual(after, before);
    const product = (await db.query("SELECT name, accepting_orders FROM public.vimo_shop_products WHERE id = 'necktie'")).rows[0];
    assert.deepEqual(product, { name: 'اسم المالك المحفوظ', accepting_orders: false });
    assert.deepEqual(await request(user, id, ['vimo_robot', 'necktie']), first);
    errorIs(await request(user, randomUUID(), ['vimo_robot', 'necktie']), 'PRODUCT_UNAVAILABLE');
  });
} catch (error) {
  records.push({ name: 'setup or migration', status: 'failed', error: String(error) });
  console.error('SETUP FAILED', error);
} finally {
  await db.close();
}

const result = {
  status: records.every((row) => row.status === 'passed') ? 'passed' : 'failed',
  passed: records.filter((row) => row.status === 'passed').length,
  failed: records.filter((row) => row.status === 'failed').length,
  engine: { package: '@electric-sql/pglite', tested_version: /PGlite ([0-9.]+)/.exec(version ?? '')?.[1] ?? 'unknown', postgres: version, local_in_memory: true, connections: 1 },
  scope: { hosted_database_touched: false, real_customer_data: false, real_orders_submitted: false, independent_multi_connection_race_test: false },
  sources: { migration_sha256: sha(migration), harness_sha256: sha(await readFile(fileURLToPath(import.meta.url), 'utf8')) },
  tests: records,
};
await writeFile(resolve(output, 'results.json'), JSON.stringify(result, null, 2) + '\n');
await writeFile(resolve(output, 'receipt_fixtures.json'), JSON.stringify({ synthetic: true, source: 'actual local Postgres execution', fixtures }, null, 2) + '\n');
await writeFile(resolve(output, 'execution.log'), [
  'Local PostgreSQL test results; rendered from the actual recorded run.',
  version ?? 'Engine setup failed', '',
  ...records.map((row) => `${row.status.toUpperCase()} ${row.name} (${row.milliseconds ?? 0} ms)${row.error ? ': ' + row.error : ''}`),
  `\nPassed: ${result.passed}; failed: ${result.failed}. Hosted database touched: false.`,
].join('\n') + '\n');
console.log(`\n${result.passed}/${records.length} local Postgres tests passed; ${result.failed} failed.`);
process.exitCode = result.failed ? 1 : 0;
