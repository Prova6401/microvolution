import test from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../src/app.js';
import { balance, parts } from '../src/data.js';
import { xpForLevel, complexityLimit, levelUpDna, upgradeCost } from '../src/rules.js';

const SECRET = 'test-secret';
async function boot(opts = {}) {
  const app = createApp({ serverSecret: SECRET, signupPerHour: 1000, ...opts });
  await new Promise((r) => app.server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${app.server.address().port}`;
  const call = async (method, path, body, headers = {}) => {
    const r = await fetch(base + path, { method, headers: { 'content-type': 'application/json', ...headers }, body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body) });
    return { status: r.status, ...(await r.json()) };
  };
  const user = async (name) => {
    const g = await call('POST', '/v1/auth/guest', { name });
    const h = { authorization: 'Bearer ' + g.token };
    return { id: g.account, secret: g.secret, get: (p) => call('GET', p, undefined, h), post: (p, b = {}) => call('POST', p, b, h) };
  };
  const internal = (p, b, s = SECRET) => call('POST', p, b, { 'x-server-secret': s });
  return { app, call, user, internal };
}
const part = (id, t, s, sym = 0, extra = {}) => ({ id, t, s, sym, n: 2, rot: 0, sc: 1, len: 1, wid: 1, cur: 0, var: 0, col: '', al: 1, gl: 0, z: 0, ...extra });
let serial = 0;
const bp = (over = {}) => ({
  v: 3, id: 'c_' + (++serial).toString(16).padStart(18, '0'), line: 'c_' + serial.toString(16).padStart(18, '0'), era: 0, owner: '', name: 'Primordia',
  body: { nodes: [{ g: 0, w: 20, y: 0, a: 0 }, { g: 24, w: 29, y: 0, a: 0 }, { g: 26, w: 25, y: 0, a: 0 }, { g: 24, w: 14, y: 0, a: 0 }] },
  parts: [part('mouth_filter', 0.04, 0), part('eye_simple', 0.2, 0.52, 1), part('flag_simple', 1, 0)],
  colors: { p: '#1fb8b0', s: '#0a5f86', t: '#c9fff2', app: '#4fe0c8', eye: '#0d2b3a', mem: '#9ff5ff', glow: '#5ffff0' },
  pattern: { id: 'none' }, material: { id: 'membrane' }, diet: 'herb', spec: 'none', ...over });

test('economia e account', async (t) => {
  const { app, call, user, internal } = await boot();
  t.after(() => app.close());

  await t.test('account nuovo riceve esattamente 2.000 DNA una sola volta', async () => {
    const u = await user('Nova');
    assert.equal((await u.get('/v1/profile')).profile.dna, 2000);
    const again = await call('POST', '/v1/auth/guest', { secret: u.secret });
    assert.equal(again.account, u.id);
    app.eco.signupGrant(u.id);
    const r = await u.post('/v1/auth/register', { username: 'NovaReg', password: 'password-lunga' });
    assert.equal(r.account, u.id);
    const p = (await call('GET', '/v1/profile', undefined, { authorization: 'Bearer ' + r.token })).profile;
    assert.equal(p.dna, 2000);
    assert.equal(p.guest, false);
    const ledger = (await u.get('/v1/ledger')).entries;
    assert.equal(ledger.length, 1);
    assert.deepEqual([ledger[0].amount, ledger[0].balance_before, ledger[0].balance_after, ledger[0].reason], [2000, 0, 2000, 'signup']);
  });

  await t.test('login, password errata e recupero con codice', async () => {
    const r = await call('POST', '/v1/auth/register', { username: 'Lumen', password: 'password-uno' });
    assert.ok(r.recovery);
    assert.equal((await call('POST', '/v1/auth/login', { username: 'lumen', password: 'sbagliata' })).error, 'ERR_LOGIN');
    assert.equal((await call('POST', '/v1/auth/login', { username: 'lumen', password: 'password-uno' })).ok, true);
    assert.equal((await call('POST', '/v1/auth/recover', { username: 'Lumen', code: 'AAAAA-BBBBB-CCCCC', password: 'password-due' })).error, 'ERR_RECOVERY');
    assert.equal((await call('POST', '/v1/auth/recover', { username: 'Lumen', code: r.recovery, password: 'password-due' })).ok, true);
    assert.equal((await call('GET', '/v1/profile', undefined, { authorization: 'Bearer ' + r.token })).error, 'ERR_SESSION');
    assert.equal((await call('POST', '/v1/auth/login', { username: 'Lumen', password: 'password-due' })).ok, true);
    assert.ok(!JSON.stringify(app.db.all('SELECT * FROM accounts')).includes('password-due'));
  });

  await t.test('acquisto addebita il prezzo una volta e rispetta saldo e livello', async () => {
    const u = await user('Buyer');
    let r = await u.post('/v1/shop/buy', { items: ['mouth_carn'] });
    assert.equal(r.profile.dna, 2000 - parts.mouth_carn.cost);
    r = await u.post('/v1/shop/buy', { items: ['mouth_carn'] });
    assert.equal(r.profile.dna, 2000 - parts.mouth_carn.cost);
    assert.equal((await u.post('/v1/shop/buy', { items: ['electro_organ'] })).error, 'ERR_LEVEL');
    assert.equal((await u.post('/v1/shop/buy', { items: ['__proto__'] })).error, 'ERR_ITEM');
    app.eco.record(u.id, -1700, 'test', 'svuota', 'svuota:' + u.id);
    assert.equal((await u.post('/v1/shop/buy', { items: ['mouth_herb', 'spike_short'] })).error, 'ERR_DNA');
    assert.equal((await u.get('/v1/profile')).profile.owned.includes('mouth_herb'), false, 'nessun acquisto parziale');
  });

  await t.test('il client non può modificare DNA, XP o inventario', async () => {
    const u = await user('Cheat');
    await u.post('/v1/profile', { dna: 999999, xp: 999999, owned: ['shell_dome'], settings: { dna: 5 } });
    const p = (await u.get('/v1/profile')).profile;
    assert.deepEqual([p.dna, p.xp, p.owned.includes('shell_dome')], [2000, 0, false]);
    const commit = { id: 'x:1', account: u.id, dna: 500, xp: 500 };
    assert.equal((await u.post('/internal/match/commit', commit)).status, 403);
    assert.equal((await internal('/internal/match/commit', commit, 'segreto-errato')).status, 403);
    assert.throws(() => app.db.run('UPDATE ledger SET amount = 1'), /append-only/);
  });

  await t.test('ricompense di partita idempotenti e limitate', async () => {
    const u = await user('Hunter');
    const c = { id: 'm1:s1:1', account: u.id, server: 's', dna: 120, xp: 50, counters: { food_eaten: 12, max_mass: 30, hack: 9 }, discoveries: ['surface', 'marte'] };
    assert.equal((await internal('/internal/match/commit', c)).applied, true);
    assert.equal((await internal('/internal/match/commit', c)).applied, false);
    const p = (await u.get('/v1/profile')).profile;
    assert.equal(p.dna, 2000 + 120 + balance.economy.biome_discovery_dna + (p.level > 1 ? levelUpDna(p.level) : 0));
    assert.equal(p.stats.hack, undefined);
    assert.equal(p.stats.max_mass, 30);
    assert.equal((await internal('/internal/match/commit', { ...c, id: 'm1:s1:2', dna: 1e9 })).error, 'ERR_COMMIT');
    assert.equal((await internal('/internal/match/commit', { ...c, id: 'm1:s1:3', dna: -5 })).error, 'ERR_COMMIT');
    const m = p.missions.find((x) => x.id === 'intro_feed');
    assert.equal(m.progress, 10);
    const claimed = await u.post('/v1/missions/claim', { id: 'intro_feed' });
    assert.equal(claimed.profile.dna > p.dna, true);
    assert.equal((await u.post('/v1/missions/claim', { id: 'intro_feed' })).error, 'ERR_MISSION_CLAIMED');
    assert.equal((await u.post('/v1/missions/claim', { id: 'p_giant' })).error, 'ERR_MISSION_PROGRESS');
  });

  await t.test('segnalazioni dal server di gioco registrate, mai dal client', async () => {
    const [x, y] = [await user('Segnala'), await user('Segnalato')];
    const body = { account: x.id, target: y.id, reason: 'in-game', server: 's' };
    assert.equal((await x.post('/internal/report', body)).status, 403);
    assert.equal((await internal('/internal/report', body)).ok, true);
    assert.equal((await internal('/internal/report', { ...body, target: 'nessuno' })).ok, true);
    assert.equal(app.db.get('SELECT COUNT(*) n FROM reports WHERE target = ?', y.id).n, 1);
  });

  await t.test('salire di livello premia una volta per livello', async () => {
    const u = await user('Level');
    app.eco.addXp(u.id, xpForLevel(1) + xpForLevel(2));
    assert.equal((await u.get('/v1/profile')).profile.level, 3);
    assert.equal(app.db.get("SELECT COUNT(*) n FROM ledger WHERE account_id = ? AND type = 'level'", u.id).n, 2);
  });

  await t.test('acquisti con denaro reale dichiarati non disponibili', async () => {
    const u = await user('Shop');
    const r = await u.post('/v1/purchases/verify', { receipt: 'finta' });
    assert.deepEqual([r.status, r.error], [501, 'ERR_STORE_UNAVAILABLE']);
    assert.equal((await u.get('/v1/profile')).profile.dna, 2000);
  });
});

test('percorso evolutivo e potenziamenti', async (t) => {
  const { app, user, internal } = await boot();
  t.after(() => app.close());

  await t.test('ogni essere ha la sua razza, scelta una volta sola', async () => {
    const u = await user('Razza');
    const me = async () => (await u.get('/v1/profile')).profile;
    await u.post('/v1/creatures/save', { blueprint: bp() });
    const [first] = (await me()).creatures;
    const line = first.blueprint.line;
    assert.deepEqual((await me()).races, { [line]: first.blueprint.diet });
    app.db.run("UPDATE accounts SET races = '{}' WHERE id = ?", u.id);      // come un essere nato prima della 0.7
    assert.equal((await u.post('/v1/creatures/race', { line, race: 'drago' })).error, 'ERR_ITEM');
    assert.equal((await u.post('/v1/creatures/race', { line: '__proto__', race: 'carn' })).error, 'ERR_CREATURE');
    const r = await u.post('/v1/creatures/race', { line, race: 'carn' });
    assert.deepEqual(r.profile.races, { [line]: 'carn' });
    assert.equal(r.profile.creatures[0].blueprint.diet, 'carn');
    assert.equal((await u.post('/v1/creatures/race', { line, race: 'herb' })).error, 'ERR_PATH_CHOSEN');
    // Né salvando di nuovo, né fingendo che la stessa forma sia di un altro essere.
    await u.post('/v1/creatures/save', { blueprint: { ...first.blueprint, diet: 'herb' } });
    await u.post('/v1/creatures/save', { blueprint: { ...first.blueprint, diet: 'herb', line: bp().id } });
    assert.deepEqual((await me()).races, { [line]: 'carn' });
    assert.ok((await me()).creatures.every((c) => c.blueprint.diet === 'carn' && c.blueprint.line === line));
    // Tre posti: ognuno con la sua razza. Eliminando un essere il posto torna libero, ma uno deve restare.
    const other = (diet) => { const b = bp(); return { ...b, line: b.id, diet }; };
    for (const diet of ['herb', 'omni']) assert.ok((await u.post('/v1/creatures/save', { blueprint: other(diet) })).ok);
    assert.deepEqual(Object.values((await me()).races).sort(), ['carn', 'herb', 'omni']);
    assert.equal((await u.post('/v1/creatures/save', { blueprint: other('herb') })).error, 'ERR_SLOTS');
    assert.equal(Object.keys((await me()).races).length, 3);
    await u.post('/v1/creatures/delete', { id: first.id });
    const left = await me();
    assert.deepEqual(Object.values(left.races).sort(), ['herb', 'omni']);
    assert.ok(left.creatures.some((c) => c.id === left.active));
    await u.post('/v1/creatures/delete', { id: left.creatures[0].id });
    assert.equal((await u.post('/v1/creatures/delete', { id: left.creatures[1].id })).error, 'ERR_LAST_CREATURE');
  });

  await t.test('i caratteri genetici: uno per passaggio, della razza giusta, nei mondi aperti, per sempre', async () => {
    const u = await user('Genoma');
    const me = async () => (await u.get('/v1/profile')).profile;
    const pick = (line, step, trait) => u.post('/v1/creatures/genetics', { line, step, trait });
    await u.post('/v1/creatures/save', { blueprint: { ...bp(), diet: 'herb' } });
    const line = (await me()).creatures[0].blueprint.line;
    assert.deepEqual((await me()).genetics, {});
    assert.equal((await pick(line, 1, 'herb_algivore')).error, 'ERR_GENE_EARLY');
    app.db.run("INSERT INTO stats VALUES (?, 'world', 3)", u.id);
    assert.equal((await pick('__proto__', 1, 'herb_algivore')).error, 'ERR_CREATURE');
    assert.equal((await pick(line, 1, 'carn_cannibal')).error, 'ERR_GENE');
    assert.equal((await pick(line, 1, 'constructor')).error, 'ERR_GENE');
    assert.equal((await pick(line, 2, 'herb_grazer')).error, 'ERR_GENE_ORDER');
    assert.equal((await pick(line, '1', 'herb_algivore')).error, 'ERR_GENE');
    assert.ok((await pick(line, 1, 'herb_algivore')).ok);
    assert.equal((await pick(line, 1, 'herb_colonial')).error, 'ERR_GENE_CHOSEN');
    for (const [step, id] of [[2, 'herb_grazer'], [3, 'herb_spined']]) assert.ok((await pick(line, step, id)).ok);
    assert.equal((await pick(line, 4, 'herb_mega')).error, 'ERR_GENE_EARLY');
    // Cambiare corpo non tocca il genoma, e il server di gioco lo riceve insieme alla creatura.
    await u.post('/v1/creatures/save', { blueprint: { ...(await me()).creatures[0].blueprint, name: 'Altro' } });
    assert.deepEqual((await me()).genetics, { [line]: { version: 1, traits: { 1: 'herb_algivore', 2: 'herb_grazer', 3: 'herb_spined' } } });
    const c = (await me()).creatures[0];
    // Un altro essere parte senza caratteri; eliminandone uno sparisce solo il suo genoma.
    const second = bp();
    await u.post('/v1/creatures/save', { blueprint: { ...second, line: second.id, diet: 'carn' } });
    await u.post('/v1/creatures/delete', { id: c.id });
    assert.deepEqual((await me()).genetics, {});
  });

  await t.test('i potenziamenti costano sempre di più e non superano mai il livello', async () => {
    const u = await user('Forte');
    app.eco.record(u.id, 100_000_000, 'test', 'x', 'dono:' + u.id);
    const before = (await u.get('/v1/profile')).profile.dna;
    const one = await u.post('/v1/upgrades/buy', { track: 'attack' });
    assert.equal(one.profile.upgrades.attack, 1);
    assert.equal(one.profile.dna, before - upgradeCost(1));
    assert.equal((await u.post('/v1/upgrades/buy', { track: 'attack' })).error, 'ERR_UPGRADE_LEVEL');
    for (const bad of [{ track: 'soldi' }, { track: 'health', n: -3 }, { track: 'health', n: 1.5 }, { track: 'health', n: 1e9 }, { track: ['attack'] }]) assert.ok((await u.post('/v1/upgrades/buy', bad)).error);
    app.db.run('UPDATE accounts SET xp = 60000 WHERE id = ?', u.id);
    const many = await u.post('/v1/upgrades/buy', { track: 'attack', n: 4 });
    assert.equal(many.profile.upgrades.attack, 5);
    assert.equal(many.profile.dna, one.profile.dna - [2, 3, 4, 5].reduce((s, i) => s + upgradeCost(i), 0));
    app.db.run('UPDATE accounts SET dna = 3 WHERE id = ?', u.id);
    assert.equal((await u.post('/v1/upgrades/buy', { track: 'health' })).error, 'ERR_DNA');
    assert.equal((await u.get('/v1/profile')).profile.upgrades.health, undefined);
    await u.post('/v1/creatures/save', { blueprint: bp() });
    const info = await internal('/internal/creature', { account: u.id, creature: (await u.get('/v1/profile')).profile.creatures[0]?.id });
    assert.equal(info.upgrades.attack, 5);
  });
});

test('creature', async (t) => {
  const { app, user } = await boot();
  t.after(() => app.close());
  const u = await user('Maker');

  await t.test('salvataggio, versione precedente, duplicati e furto', async () => {
    const b = bp();
    let r = await u.post('/v1/creatures/save', { blueprint: b });
    assert.equal(r.profile.creatures.length, 1);
    assert.equal(r.profile.active, b.id);
    r = await u.post('/v1/creatures/save', { blueprint: { ...b, name: 'Seconda' } });
    assert.equal(r.profile.creatures.length, 1);
    assert.equal((await u.post('/v1/creatures/history', { id: b.id })).versions[0].blueprint.name, 'Primordia');
    const thief = await user('Thief');
    assert.equal((await thief.post('/v1/creatures/save', { blueprint: b })).error, 'ERR_CREATURE');
    assert.equal((await thief.post('/v1/creatures/delete', { id: b.id })).error, 'ERR_CREATURE');
    assert.equal((await u.post('/v1/creatures/delete', { id: b.id })).error, 'ERR_LAST_CREATURE');
  });

  await t.test('parti non possedute rifiutate, acquistate solo su richiesta esplicita', async () => {
    const b = bp();
    b.parts.push(part('spike_short', 0.5, 1, 1));
    assert.equal((await u.post('/v1/creatures/save', { blueprint: b })).error, 'ERR_BP_OWNED');
    const r = await u.post('/v1/creatures/save', { blueprint: b, buy: true });
    assert.equal(r.profile.dna, 2000 - parts.spike_short.cost);
  });

  await t.test('blueprint non validi', async () => {
    const bad = async (mut, code) => { const b = bp(); mut(b); assert.equal((await u.post('/v1/creatures/save', { blueprint: b, buy: true })).error, code); };
    await bad((b) => { b.parts = b.parts.slice(1); }, 'ERR_BP_MOUTH');
    await bad((b) => { b.parts = b.parts.slice(0, 2); }, 'ERR_BP_DRIVE');
    await bad((b) => { b.body.nodes[1].w = 9999; }, 'ERR_BP_BODY');
    await bad((b) => { b.parts[0].sc = 50; }, 'ERR_BP_PART');
    await bad((b) => { b.parts[0].id = 'constructor'; }, 'ERR_BP_PART');
    await bad((b) => { b.parts.push(part('shell_dome', 0.5, 0)); }, 'ERR_BP_LEVEL');
    await bad((b) => { b.name = '<b>x</b>'; }, 'ERR_BP_NAME');
    await bad((b) => { b.v = 1; }, 'ERR_BP_VERSION');
    await bad((b) => { for (let i = 0; i < 12; i++) b.parts.push(part('flag_simple', 0.5, 1, 1)); }, 'ERR_BP_COMPLEXITY');
    assert.equal(complexityLimit(1), 22);
  });
});

test('social, party e matchmaking', async (t) => {
  let now = Date.now();
  const { app, user, internal } = await boot({ clock: () => now });
  t.after(() => app.close());
  const [a, b, c] = [await user('Anna'), await user('Bruno'), await user('Carla')];
  for (const u of [a, b, c]) { await u.post('/v1/creatures/save', { blueprint: bp() }); await u.post('/v1/social', { state: 'online' }); }

  await t.test('amicizia, presenza, privacy e blocco', async () => {
    const code = (await b.get('/v1/profile')).profile.friend_code;
    await a.post('/v1/friends/request', { query: code });
    assert.equal((await b.post('/v1/social', {})).incoming[0].name, 'Anna');
    await b.post('/v1/friends/accept', { id: a.id });
    assert.equal((await a.post('/v1/social', {})).friends[0].state, 'online');
    await b.post('/v1/profile', { privacy: { hidden: true } });
    assert.equal((await a.post('/v1/social', {})).friends[0].state, 'offline');
    await b.post('/v1/profile', { privacy: {} });
    await c.post('/v1/friends/block', { id: a.id });
    assert.equal((await a.post('/v1/friends/request', { query: 'Carla' })).error, 'ERR_NOT_FOUND');
    assert.equal((await b.post('/v1/friends/accept', { id: c.id })).error, 'ERR_NOT_FOUND');
  });

  await t.test('party: invito, codice, leader, espulsione, limite', async () => {
    const p = (await a.post('/v1/party/create')).party;
    await a.post('/v1/party/invite', { id: b.id });
    const inv = (await b.post('/v1/social', {})).invites;
    assert.equal(inv[0].party, p.id);
    assert.equal((await b.post('/v1/party/join', { party: p.id })).party.members.length, 2);
    assert.equal((await c.post('/v1/party/join', { code: p.code })).error, 'ERR_NOT_FOUND', 'bloccato');
    await c.post('/v1/friends/unblock', { id: a.id });
    assert.equal((await c.post('/v1/party/join', { code: p.code.toLowerCase() })).party.members.length, 3);
    assert.equal((await b.post('/v1/party/kick', { id: c.id })).error, 'ERR_NOT_LEADER');
    assert.equal((await a.post('/v1/party/kick', { id: c.id })).party.members.length, 2);
    await a.post('/v1/party/promote', { id: b.id });
    assert.equal((await a.post('/v1/social', {})).party.leader, b.id);
    await b.post('/v1/party/promote', { id: a.id });
    for (let i = 0; i < 3; i++) assert.ok((await (await user('Extra' + i)).post('/v1/party/join', { code: p.code })).ok);
    assert.equal((await (await user('Troppo')).post('/v1/party/join', { code: p.code })).error, 'ERR_PARTY_FULL');
  });

  await t.test('matchmaking: stesso server per il party, biglietto monouso', async () => {
    assert.equal((await a.post('/v1/play', {})).error, 'ERR_NO_SERVER');
    const srv = (id, players) => internal('/internal/servers/heartbeat', { id, name: id, region: 'eu', biome: 'surface', mode: 'ecosystem', enet: 'enet://h:1', ws: 'ws://h:2', players, bots: 9, capacity: 16 });
    await srv('s1', 14);
    await srv('s2', 3);
    const pa = await a.post('/v1/play', { pings: { s1: 5, s2: 30 } });
    assert.equal(pa.server.id, 's2', 'il party da cinque non entra in s1');
    const pb = await b.post('/v1/play', { pings: { s1: 1 } });
    assert.equal(pb.server.id, 's2');
    assert.equal((await internal('/internal/tickets/redeem', { ticket: pa.ticket, server: 's1' })).error, 'ERR_TICKET');
    const r = await internal('/internal/tickets/redeem', { ticket: pb.ticket, server: 's2' });
    assert.deepEqual([r.account, r.party.startsWith('p_'), r.blueprint.name], [b.id, true, 'Primordia']);
    assert.equal((await internal('/internal/tickets/redeem', { ticket: pb.ticket, server: 's2' })).error, 'ERR_TICKET');
    assert.equal((await a.post('/v1/social', {})).friends[0].state, 'game');
    assert.deepEqual((await a.get('/v1/servers')).servers.find((s) => s.id === 's2').friends, ['Bruno']);
    now += 20000;
    assert.equal((await a.get('/v1/servers')).servers.length, 0, 'server silenzioso rimosso');
  });
});

test('robustezza HTTP', async (t) => {
  const { app, call, user } = await boot({ signupPerHour: 3 });
  t.after(() => app.close());
  assert.equal((await call('POST', '/v1/auth/guest', '{rotto')).error, 'ERR_JSON');
  assert.equal((await call('POST', '/v1/auth/guest', '[1]')).error, 'ERR_JSON');
  assert.equal((await call('GET', '/v1/profile')).error, 'ERR_SESSION');
  const u = await user('Uno');
  assert.equal((await u.get('/v1/inesistente')).error, 'ERR_ROUTE');
  await user('Due'); await user('Tre');
  assert.equal((await call('POST', '/v1/auth/guest', {})).error, 'ERR_RATE');
});
