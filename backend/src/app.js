// API HTTP. Instradamento, limiti di frequenza e serializzazione; la logica sta nei moduli importati.
import { createServer } from 'node:http';
import { timingSafeEqual, createHash } from 'node:crypto';
import { openDb } from './db.js';
import { economy, GameError } from './economy.js';
import { social } from './social.js';
import { auth } from './auth.js';
import { balance } from './data.js';
import { levelFromXp, requiredItems, validateBlueprint, hasRoom, lineOf } from './rules.js';

export function createApp(options = {}) {
  const clock = options.clock ?? Date.now;
  const db = openDb(options.db ?? ':memory:');
  const eco = economy(db, clock);
  const soc = social(db, clock);
  const au = auth(db, eco, clock);
  const secret = options.serverSecret ?? '';
  const origin = options.corsOrigin ?? '*';
  const limits = { api: 600, auth: 20, signup: options.signupPerHour ?? 10 };
  const log = options.log ?? (() => {});
  const buckets = new Map();

  function limit(key, max, windowMs) {
    const now = clock();
    const b = buckets.get(key);
    if (!b || now > b.reset) { buckets.set(key, { n: 1, reset: now + windowMs }); return; }
    if (++b.n > max) throw new GameError('ERR_RATE', 429);
  }

  // --- creature ---
  const creatures = (id) => db.all('SELECT * FROM creatures WHERE account_id = ? ORDER BY created_at', id).map((c) => ({
    id: c.id, name: c.name, blueprint: JSON.parse(c.blueprint), created: c.created_at, updated: c.updated_at, xp: c.xp, seconds: c.play_seconds, best_mass: c.best_mass,
    versions: db.get('SELECT COUNT(*) n FROM creature_versions WHERE creature_id = ?', c.id).n }));

  function saveCreature(me, bp, buyMissing) {
    if (!bp || typeof bp !== 'object') throw new GameError('ERR_BP_INVALID');
    return db.tx(() => {
      const level = eco.level(me);
      const old = db.get('SELECT account_id, blueprint FROM creatures WHERE id = ?', String(bp.id ?? ''));
      if (old && old.account_id !== me) throw new GameError('ERR_CREATURE', 403);
      if (old) bp = { ...bp, line: lineOf(JSON.parse(old.blueprint)) };      // una forma non passa a un altro essere
      const line = String(lineOf(bp));
      const races = eco.races(me);
      if (Object.hasOwn(races, line)) bp = { ...bp, diet: races[line] };
      const mine = creatures(me).map((c) => c.blueprint);
      const born = !mine.some((c) => lineOf(c) === line);      // un essere nuovo: la razza con cui nasce resta la sua
      // Prima la struttura (con inventario ipotetico), poi l'acquisto, infine il controllo reale.
      const check = validateBlueprint(bp, { has: () => true }, level);
      if (check) throw new GameError(check);
      if (!old && !hasRoom(mine, bp, level)) throw new GameError('ERR_SLOTS', 409);
      if (born) eco.setRace(me, line, bp.diet);
      const missing = requiredItems(bp).filter((i) => !eco.owned(me).has(i));
      if (missing.length) {
        if (!buyMissing) throw new GameError('ERR_BP_OWNED', 403);
        eco.buy(me, missing);
      }
      const text = JSON.stringify({ ...bp, owner: me });
      if (!old) {
        db.run('INSERT INTO creatures (id, account_id, name, blueprint, schema_version, created_at, updated_at) VALUES (?,?,?,?,?,?,?)', bp.id, me, bp.name, text, bp.v, clock(), clock());
        eco.bump(me, 'species_created', 1);
      } else if (old.blueprint !== text) {
        const n = db.get('SELECT COALESCE(MAX(version), 0) n FROM creature_versions WHERE creature_id = ?', bp.id).n + 1;
        db.run('INSERT INTO creature_versions VALUES (?,?,?,?)', bp.id, n, old.blueprint, clock());
        db.run('DELETE FROM creature_versions WHERE creature_id = ? AND version <= ?', bp.id, n - 20);
        db.run('UPDATE creatures SET name = ?, blueprint = ?, updated_at = ? WHERE id = ?', bp.name, text, clock(), bp.id);
      }
      if (!db.get('SELECT active_creature a FROM accounts WHERE id = ?', me).a) db.run('UPDATE accounts SET active_creature = ? WHERE id = ?', bp.id, me);
    });
  }

  function own(me, id) {
    const c = db.get('SELECT * FROM creatures WHERE id = ? AND account_id = ?', String(id ?? ''), me);
    if (!c) throw new GameError('ERR_CREATURE', 404);
    return c;
  }

  function profile(me) {
    const a = db.get('SELECT * FROM accounts WHERE id = ?', me);
    return {
      id: a.id, name: a.username, avatar: a.avatar, guest: !!a.guest, friend_code: a.friend_code, created: a.created_at, xp: a.xp, level: levelFromXp(a.xp), dna: a.dna,
      active: a.active_creature ?? '', settings: JSON.parse(a.settings), privacy: JSON.parse(a.privacy), owned: [...eco.owned(me)], creatures: creatures(me),
      missions: eco.missionList(me), achievements: eco.achievementList(me), stats: Object.fromEntries(db.all('SELECT stat, value FROM stats WHERE account_id = ?', me).map((r) => [r.stat, r.value])), discovered: eco.discovered(me), races: JSON.parse(a.races), upgrades: JSON.parse(a.upgrades), genetics: JSON.parse(a.genetics),
    };
  }
  const withProfile = (me) => ({ profile: profile(me) });

  function leaderboard(me, stat, scope) {
    const col = { xp: null, max_mass: 'max_mass', best_life_s: 'best_life_s', kills: 'kills', algae_eaten: 'algae_eaten', zones_found: 'zones_found', party_xp: 'party_xp' };
    if (!Object.hasOwn(col, stat)) throw new GameError('ERR_STAT');
    const friends = scope === 'friends' ? 'AND (a.id = ?1 OR a.id IN (SELECT b FROM friends WHERE a = ?1 AND state = \'accepted\'))' : 'AND ?1 = ?1';
    const rows = col[stat] === null
      ? db.all(`SELECT a.id, a.username name, a.xp value FROM accounts a WHERE a.xp > 0 ${friends} ORDER BY a.xp DESC LIMIT 50`, me)
      : db.all(`SELECT a.id, a.username name, s.value FROM stats s JOIN accounts a ON a.id = s.account_id WHERE s.stat = ?2 ${friends} ORDER BY s.value DESC LIMIT 50`, me, col[stat]);
    return { rows: rows.map((r) => ({ name: r.name, value: Math.round(r.value), me: r.id === me })) };
  }

  const smallJson = (v, max) => { const t = JSON.stringify(v ?? {}); if (t.length > max || typeof v !== 'object' || Array.isArray(v)) throw new GameError('ERR_INPUT'); return t; };

  // --- rotte ---
  const open = {
    'GET /health': () => ({ version: '0.9.0' }),
    'POST /v1/auth/guest': (b, ip) => { limit('auth' + ip, limits.auth, 60000); if (b.secret === undefined) limit('signup' + ip, limits.signup, 3600000); return au.guest(b.secret, b.name); },
    'POST /v1/auth/login': (b, ip) => { limit('auth' + ip, limits.auth, 60000); limit('login' + String(b.username).toLowerCase(), 10, 300000); return au.login(b.username, b.password); },
    'POST /v1/auth/recover': (b, ip) => { limit('auth' + ip, limits.auth, 60000); limit('recover' + String(b.username).toLowerCase(), 5, 900000); return au.recover(b.username, b.code, b.password); },
  };
  const priv = {
    'POST /v1/auth/register': (me, b) => au.register(b.username, b.password, me),
    'POST /v1/auth/logout': (me, b, token) => { au.logout(token); return {}; },
    'GET /v1/profile': (me) => withProfile(me),
    'POST /v1/profile': (me, b) => db.tx(() => {
      if (b.name !== undefined) au.rename(me, b.name);
      if (b.avatar !== undefined) { if (!/^[a-z_]{2,20}$/.test(b.avatar)) throw new GameError('ERR_INPUT'); db.run('UPDATE accounts SET avatar = ? WHERE id = ?', b.avatar, me); }
      if (b.settings !== undefined) db.run('UPDATE accounts SET settings = ? WHERE id = ?', smallJson(b.settings, 8000), me);
      if (b.privacy !== undefined) { const p = b.privacy ?? {}; db.run('UPDATE accounts SET privacy = ? WHERE id = ?', JSON.stringify({ hidden: !!p.hidden, no_invites: !!p.no_invites, no_requests: !!p.no_requests, no_join: !!p.no_join }), me); }
      return withProfile(me);
    }),
    'GET /v1/ledger': (me) => ({ entries: db.all('SELECT id, amount, type, reason, created_at, balance_before, balance_after, purchase_ref FROM ledger WHERE account_id = ? ORDER BY created_at DESC, rowid DESC LIMIT 100', me) }),
    'GET /v1/matches': (me) => ({ matches: db.all('SELECT server_id, started_at, updated_at, dna, xp, max_mass, kills FROM matches WHERE account_id = ? ORDER BY updated_at DESC LIMIT 30', me) }),
    'POST /v1/shop/buy': (me, b) => { eco.buy(me, b.items); return withProfile(me); },
    'POST /v1/upgrades/buy': (me, b) => { eco.upgrade(me, b.track, b.n ?? 1); return withProfile(me); },
    'POST /v1/creatures/save': (me, b) => { saveCreature(me, b.blueprint, b.buy === true); return withProfile(me); },
    'POST /v1/creatures/active': (me, b) => { own(me, b.id); db.run('UPDATE accounts SET active_creature = ? WHERE id = ?', b.id, me); return withProfile(me); },
    'POST /v1/creatures/race': (me, b) => { eco.chooseRace(me, String(b.line ?? ''), b.race); return withProfile(me); },
    'POST /v1/creatures/genetics': (me, b) => { eco.chooseTrait(me, String(b.line ?? ''), b.step, b.trait); return withProfile(me); },
    // Si elimina l'essere con tutte le sue forme: il posto torna libero. Uno deve restare.
    'POST /v1/creatures/delete': (me, b) => db.tx(() => {
      const line = lineOf(JSON.parse(own(me, b.id).blueprint));
      const all = creatures(me);
      const gone = all.filter((c) => lineOf(c.blueprint) === line);
      if (gone.length === all.length) throw new GameError('ERR_LAST_CREATURE', 409);
      for (const c of gone) db.run('DELETE FROM creatures WHERE id = ?', c.id);
      eco.dropRace(me, line);
      const active = db.get('SELECT active_creature a FROM accounts WHERE id = ?', me).a;
      if (!active || gone.some((c) => c.id === active)) db.run('UPDATE accounts SET active_creature = (SELECT id FROM creatures WHERE account_id = ?1 LIMIT 1) WHERE id = ?1', me);
      return withProfile(me);
    }),
    'POST /v1/creatures/history': (me, b) => { own(me, b.id); return { versions: db.all('SELECT version, blueprint, created_at FROM creature_versions WHERE creature_id = ? ORDER BY version DESC', b.id).map((v) => ({ version: v.version, created: v.created_at, blueprint: JSON.parse(v.blueprint) })) }; },
    'POST /v1/missions/claim': (me, b) => { eco.claimMission(me, b.id); return withProfile(me); },
    'POST /v1/achievements/claim': (me, b) => { eco.claimAchievement(me, b.id); return withProfile(me); },
    'POST /v1/leaderboard': (me, b) => leaderboard(me, b.stat, b.scope),
    // Sondaggio unico per presenza, amici e party: una richiesta ogni pochi secondi.
    'POST /v1/social': (me, b) => { soc.touch(me, b.state); return { ...soc.list(me), party: soc.view(soc.partyOf.get(me)) }; },
    'POST /v1/friends/request': (me, b) => { limit('fr' + me, 20, 60000); soc.request(me, b.query); return soc.list(me); },
    'POST /v1/friends/accept': (me, b) => { soc.accept(me, String(b.id)); return soc.list(me); },
    'POST /v1/friends/remove': (me, b) => { soc.remove(me, String(b.id)); return soc.list(me); },
    'POST /v1/friends/block': (me, b) => { soc.block(me, String(b.id)); return soc.list(me); },
    'POST /v1/friends/unblock': (me, b) => { soc.unblock(me, String(b.id)); return soc.list(me); },
    'POST /v1/party/create': (me) => { soc.create(me); return party(me); },
    'POST /v1/party/join': (me, b) => { limit('pj' + me, 20, 60000); if (b.party) soc.joinById(me, String(b.party)); else soc.joinByCode(me, b.code); return party(me); },
    'POST /v1/party/invite': (me, b) => { limit('pi' + me, 20, 60000); soc.invite(me, String(b.id)); return party(me); },
    'POST /v1/party/leave': (me) => { soc.leave(me); return party(me); },
    'POST /v1/party/kick': (me, b) => { soc.kick(me, String(b.id)); return party(me); },
    'POST /v1/party/promote': (me, b) => { soc.promote(me, String(b.id)); return party(me); },
    'POST /v1/party/ready': (me, b) => { soc.ready(me, b.ready); return party(me); },
    'POST /v1/party/reset': (me) => { soc.clearPartyServer(me); return party(me); },
    'GET /v1/servers': (me) => ({ servers: soc.browser(me) }),
    'POST /v1/play': (me, b) => { if (!db.get('SELECT active_creature a FROM accounts WHERE id = ?', me).a) throw new GameError('ERR_NO_CREATURE', 409); return soc.play(me, b); },
    'POST /v1/report': (me, b) => { limit('rep' + me, 10, 3600000); if (!db.get('SELECT 1 FROM accounts WHERE id = ?', String(b.id))) throw new GameError('ERR_NOT_FOUND', 404); db.run('INSERT INTO reports (reporter, target, reason, created_at) VALUES (?,?,?,?)', me, String(b.id), String(b.reason ?? '').slice(0, 200), clock()); return {}; },
    // Nessun fornitore di pagamento configurato: lo dichiariamo invece di simulare un acquisto.
    'POST /v1/purchases/verify': () => { throw new GameError('ERR_STORE_UNAVAILABLE', 501); },
  };
  const party = (me) => ({ party: soc.view(soc.partyOf.get(me)) });

  const joinInfo = (account, creatureId) => {
    const a = db.get('SELECT * FROM accounts WHERE id = ?', account);
    if (!a) throw new GameError('ERR_ACCOUNT', 404);
    const c = own(account, creatureId ?? a.active_creature);
    const line = lineOf(JSON.parse(c.blueprint));
    return { account, name: a.username, level: levelFromXp(a.xp), genes: eco.genetics(account)[line]?.traits ?? {}, blueprint: JSON.parse(c.blueprint), owned: [...eco.owned(account)], discovered: eco.discovered(account), upgrades: JSON.parse(a.upgrades),
      stats: Object.fromEntries(db.all('SELECT stat, value FROM stats WHERE account_id = ?', account).map((r) => [r.stat, r.value])) };
  };
  const internal = {
    'POST /internal/servers/heartbeat': (b) => { soc.heartbeat(b); return {}; },
    'POST /internal/tickets/redeem': (b) => { const t = soc.redeem(String(b.ticket), b.server); return { ...joinInfo(t.account), party: t.party }; },
    'POST /internal/creature': (b) => joinInfo(String(b.account), String(b.creature)),
    'POST /internal/match/commit': (b) => {
      const applied = eco.commitMatch(b);
      soc.setInGame(b.account, b.server);
      const a = db.get('SELECT dna, xp FROM accounts WHERE id = ?', b.account);
      return { applied, dna: a.dna, xp: a.xp, level: levelFromXp(a.xp) };
    },
    'POST /internal/report': (b) => { if (db.get('SELECT 1 FROM accounts WHERE id = ?', String(b.target))) db.run('INSERT INTO reports (reporter, target, reason, created_at) VALUES (?,?,?,?)', String(b.account), String(b.target), String(b.reason ?? '').slice(0, 200), clock()); return {}; },
    'POST /internal/presence/leave': (b) => { soc.setInGame(String(b.account), ''); return {}; },
  };

  const digest = (s) => createHash('sha256').update(String(s)).digest();
  function route(method, path, headers, body, ip) {
    const key = `${method} ${path}`;
    if (Object.hasOwn(internal, key)) {
      if (!secret || !timingSafeEqual(digest(headers['x-server-secret'] ?? ''), digest(secret))) throw new GameError('ERR_FORBIDDEN', 403);
      return internal[key](body);
    }
    limit('api' + ip, limits.api, 60000);
    if (Object.hasOwn(open, key)) return open[key](body, ip);
    const token = (headers.authorization ?? '').replace(/^Bearer /, '');
    const me = au.identify(token);
    if (key === 'POST /v1/auth/register' && !me) { limit('signup' + ip, limits.signup, 3600000); return au.register(body.username, body.password, null); }
    if (!Object.hasOwn(priv, key)) throw new GameError('ERR_ROUTE', 404);
    if (!me) throw new GameError('ERR_SESSION', 401);
    return priv[key](me, body, token);
  }

  const server = createServer((req, res) => {
    const chunks = [];
    let size = 0;
    const reply = (status, data) => {
      if (res.headersSent) return;
      res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff', 'access-control-allow-origin': origin,
        'access-control-allow-headers': 'content-type, authorization', 'access-control-allow-methods': 'GET, POST, OPTIONS' });
      res.end(JSON.stringify(data));
    };
    if (req.method === 'OPTIONS') return reply(204, {});
    req.on('data', (c) => { size += c.length; if (size > 65536) { reply(413, { ok: false, error: 'ERR_SIZE' }); req.destroy(); } else chunks.push(c); });
    req.on('error', () => {});
    req.on('end', () => {
      try {
        let body = {};
        if (chunks.length) { try { body = JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { throw new GameError('ERR_JSON'); } }
        if (!body || typeof body !== 'object' || Array.isArray(body)) throw new GameError('ERR_JSON');
        const ip = (options.trustProxy && String(req.headers['x-forwarded-for'] ?? '').split(',')[0].trim()) || req.socket.remoteAddress;
        reply(200, { ok: true, ...route(req.method, new URL(req.url, 'http://x').pathname, req.headers, body, ip) });
      } catch (e) {
        if (e instanceof GameError) return reply(e.status, { ok: false, error: e.code });
        log('errore interno', req.method, req.url, e.stack);
        reply(500, { ok: false, error: 'ERR_SERVER' });
      }
    });
  });
  const timer = setInterval(() => { soc.sweep(); au.sweep(); const now = clock(); for (const [k, b] of buckets) if (now > b.reset) buckets.delete(k); }, 15000);
  timer.unref();
  return { server, db, eco, soc, au, profile, close: () => new Promise((r) => { clearInterval(timer); server.closeAllConnections(); server.close(() => { db.close(); r(); }); }) };
}
