// Presenza, amici, party, registro dei server e matchmaking.
// Presenza, party e server vivono in memoria: sono temporanei e si ricostruiscono da soli.
import { randomBytes, randomInt } from 'node:crypto';
import { balance } from './data.js';
import { levelFromXp } from './rules.js';
import { GameError } from './economy.js';

const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
export const code = (n) => Array.from({ length: n }, () => ALPHABET[randomInt(ALPHABET.length)]).join('');

export function social(db, clock = Date.now) {
  const presence = new Map();   // account -> {state, server, at}
  const parties = new Map();    // id -> {id, code, leader, members: Map(account -> {ready, at}), server, at}
  const partyOf = new Map();    // account -> id
  const invites = new Map();    // account -> Map(party -> {from, at})
  const servers = new Map();    // id -> {..., at}
  const tickets = new Map();    // biglietto -> {account, server, exp}
  const MAX = balance.party.max_members;
  const STATES = new Set(['online', 'editor', 'matchmaking']);

  const account = (id) => db.get('SELECT id, username, xp, avatar, friend_code, privacy FROM accounts WHERE id = ?', id);
  const privacy = (row) => { try { return JSON.parse(row.privacy); } catch { return {}; } };
  const isFriend = (a, b) => !!db.get("SELECT 1 FROM friends WHERE a = ? AND b = ? AND state = 'accepted'", a, b);
  const isBlocked = (a, b) => !!db.get("SELECT 1 FROM friends WHERE ((a = ? AND b = ?) OR (a = ? AND b = ?)) AND state = 'blocked'", a, b, b, a);

  function touch(id, state) {
    const p = presence.get(id) ?? { state: 'online', server: '' };
    if (STATES.has(state)) { if (p.state !== 'game') p.state = state; }
    p.at = clock();
    presence.set(id, p);
    const party = parties.get(partyOf.get(id));
    if (party?.members.has(id)) party.members.get(id).at = clock();
  }

  function setInGame(id, server) {
    presence.set(id, { state: server ? 'game' : 'online', server: server ?? '', at: clock() });
  }

  function presenceOf(id, viewerIsFriend = true) {
    const row = account(id);
    const p = presence.get(id);
    const alive = p && clock() - p.at < (p.state === 'game' ? 90000 : 20000);
    if (!alive || !viewerIsFriend || privacy(row).hidden) return { state: 'offline', server: '' };
    return { state: partyOf.has(id) && p.state === 'online' ? 'party' : p.state, server: privacy(row).no_join ? '' : p.server };
  }

  // --- amici ---
  function find(query) {
    const q = String(query ?? '').trim();
    if (q.length < 2 || q.length > 24) throw new GameError('ERR_QUERY');
    const row = db.get('SELECT id FROM accounts WHERE friend_code = ? OR username_key = ?', q.toUpperCase(), q.toLowerCase());
    if (!row) throw new GameError('ERR_NOT_FOUND', 404);
    return row.id;
  }

  function request(me, query) {
    const other = find(query);
    if (other === me) throw new GameError('ERR_SELF');
    if (isBlocked(me, other)) throw new GameError('ERR_NOT_FOUND', 404);
    if (isFriend(me, other)) throw new GameError('ERR_ALREADY_FRIENDS', 409);
    if (privacy(account(other)).no_requests) throw new GameError('ERR_PRIVACY', 403);
    if (db.get("SELECT COUNT(*) n FROM friends WHERE a = ? AND state = 'pending'", me).n >= 50) throw new GameError('ERR_LIMIT', 429);
    if (db.get("SELECT 1 FROM friends WHERE a = ? AND b = ? AND state = 'pending'", other, me)) return accept(me, other);
    db.run("INSERT OR IGNORE INTO friends VALUES (?,?,'pending',?)", me, other, clock());
  }

  function accept(me, other) {
    db.tx(() => {
      if (!db.get("SELECT 1 FROM friends WHERE a = ? AND b = ? AND state = 'pending'", other, me)) throw new GameError('ERR_NOT_FOUND', 404);
      db.run("INSERT OR REPLACE INTO friends VALUES (?,?,'accepted',?)", other, me, clock());
      db.run("INSERT OR REPLACE INTO friends VALUES (?,?,'accepted',?)", me, other, clock());
    });
  }

  const remove = (me, other) => db.run("DELETE FROM friends WHERE ((a = ? AND b = ?) OR (a = ? AND b = ?)) AND state != 'blocked'", me, other, other, me);

  function block(me, other) {
    if (!account(other) || other === me) throw new GameError('ERR_NOT_FOUND', 404);
    db.tx(() => { remove(me, other); db.run("INSERT OR REPLACE INTO friends VALUES (?,?,'blocked',?)", me, other, clock()); });
  }
  const unblock = (me, other) => db.run("DELETE FROM friends WHERE a = ? AND b = ? AND state = 'blocked'", me, other);

  function list(me) {
    const card = (id, extra = {}) => { const r = account(id); return { id, name: r.username, level: levelFromXp(r.xp), avatar: r.avatar, ...extra }; };
    return {
      friends: db.all("SELECT b FROM friends WHERE a = ? AND state = 'accepted'", me).map((r) => card(r.b, presenceOf(r.b))),
      incoming: db.all("SELECT a FROM friends WHERE b = ? AND state = 'pending'", me).map((r) => card(r.a)),
      outgoing: db.all("SELECT b FROM friends WHERE a = ? AND state = 'pending'", me).map((r) => card(r.b)),
      blocked: db.all("SELECT b FROM friends WHERE a = ? AND state = 'blocked'", me).map((r) => card(r.b)),
      invites: [...(invites.get(me) ?? [])].filter(([id, v]) => parties.has(id) && clock() - v.at < 120000).map(([id, v]) => ({ party: id, from: card(v.from) })),
    };
  }

  // --- party ---
  function view(id) {
    const p = parties.get(id);
    if (!p) return null;
    return { id: p.id, code: p.code, leader: p.leader, server: p.server, max: MAX,
      members: [...p.members].map(([a, m]) => { const r = account(a); return { id: a, name: r.username, level: levelFromXp(r.xp), avatar: r.avatar, ready: m.ready, state: presenceOf(a).state }; }) };
  }
  const mine = (me) => { const p = parties.get(partyOf.get(me)); if (!p) throw new GameError('ERR_NO_PARTY', 409); return p; };
  const lead = (me) => { const p = mine(me); if (p.leader !== me) throw new GameError('ERR_NOT_LEADER', 403); return p; };

  function join(me, p) {
    if (p.members.has(me)) return;
    if (p.members.size >= MAX) throw new GameError('ERR_PARTY_FULL', 409);
    if ([...p.members.keys()].some((m) => isBlocked(me, m))) throw new GameError('ERR_NOT_FOUND', 404);
    leave(me);
    p.members.set(me, { ready: false, at: clock() });
    partyOf.set(me, p.id);
    invites.get(me)?.delete(p.id);
  }

  function create(me) {
    leave(me);
    const p = { id: 'p_' + randomBytes(8).toString('hex'), code: code(6), leader: me, members: new Map(), server: '', at: clock() };
    parties.set(p.id, p);
    join(me, p);
    return p;
  }

  function joinByCode(me, c) {
    const p = [...parties.values()].find((x) => x.code === String(c ?? '').trim().toUpperCase());
    if (!p) throw new GameError('ERR_PARTY_CODE', 404);
    join(me, p);
  }

  function joinById(me, id) {
    const p = parties.get(id);
    if (!p || !invites.get(me)?.has(id)) throw new GameError('ERR_NOT_FOUND', 404);
    join(me, p);
  }

  function invite(me, other) {
    const p = partyOf.has(me) ? mine(me) : create(me);
    if (!isFriend(me, other)) throw new GameError('ERR_NOT_FRIENDS', 403);
    if (privacy(account(other)).no_invites) throw new GameError('ERR_PRIVACY', 403);
    if (!invites.has(other)) invites.set(other, new Map());
    invites.get(other).set(p.id, { from: me, at: clock() });
  }

  function leave(me) {
    const p = parties.get(partyOf.get(me));
    partyOf.delete(me);
    if (!p) return;
    p.members.delete(me);
    if (p.members.size === 0) parties.delete(p.id);
    else if (p.leader === me) p.leader = p.members.keys().next().value;
  }

  function kick(me, other) { const p = lead(me); if (other !== me && p.members.has(other)) leave(other); }
  function promote(me, other) { const p = lead(me); if (!p.members.has(other)) throw new GameError('ERR_NOT_FOUND', 404); p.leader = other; }
  function ready(me, v) { mine(me).members.get(me).ready = !!v; }

  // --- server e matchmaking ---
  function heartbeat(s) {
    if (typeof s.id !== 'string' || s.id.length > 64) throw new GameError('ERR_SERVER_ID');
    servers.set(s.id, { ...s, at: clock() });
  }
  const live = () => [...servers.values()].filter((s) => clock() - s.at < 16000 && !s.draining);

  function browser(me) {
    const friends = new Set(db.all("SELECT b FROM friends WHERE a = ? AND state = 'accepted'", me).map((r) => r.b));
    return live().map((s) => ({ id: s.id, name: s.name, region: s.region, biome: s.biome, mode: s.mode, players: s.players, bots: s.bots, capacity: s.capacity, enet: s.enet, ws: s.ws,
      friends: [...presence].filter(([a, p]) => p.server === s.id && friends.has(a) && presenceOf(a).server === s.id).map(([a]) => account(a).username) }));
  }

  // Scelta: posto per tutto il party, latenza misurata dal client, regione, popolazione utile.
  function pick(size, prefs) {
    const score = (s) => {
      const ping = Number(prefs.pings?.[s.id]);
      const fill = s.players / Math.max(s.capacity, 1);
      return (Number.isFinite(ping) ? -ping : -80) + (prefs.region && s.region === prefs.region ? 40 : 0) + fill * 60 + (prefs.biome && s.biome === prefs.biome ? 50 : 0);
    };
    return live().filter((s) => s.capacity - s.players >= size).sort((a, b) => score(b) - score(a))[0];
  }

  function play(me, prefs) {
    const p = parties.get(partyOf.get(me));
    let s;
    if (p && p.server && live().some((x) => x.id === p.server) && p.leader !== me) s = servers.get(p.server);   // i membri seguono il leader
    else if (prefs.server) s = live().find((x) => x.id === prefs.server);
    else s = pick(p ? p.members.size : 1, prefs);
    if (!s) throw new GameError(prefs.server ? 'ERR_SERVER_GONE' : 'ERR_NO_SERVER', 503);
    if (s.players >= s.capacity) throw new GameError('ERR_FULL', 409);
    if (p && p.leader === me) p.server = s.id;
    const ticket = randomBytes(24).toString('hex');
    tickets.set(ticket, { account: me, server: s.id, exp: clock() + 60000 });
    return { ticket, server: { id: s.id, name: s.name, enet: s.enet, ws: s.ws, biome: s.biome } };
  }

  // Monouso: il biglietto sparisce al primo utilizzo, quindi non può essere riutilizzato.
  function redeem(ticket, server) {
    const t = tickets.get(ticket);
    tickets.delete(ticket);
    if (!t || t.exp < clock() || t.server !== server) throw new GameError('ERR_TICKET', 403);
    setInGame(t.account, server);
    return { account: t.account, party: partyOf.get(t.account) ?? '' };
  }

  function sweep() {
    const now = clock();
    for (const [k, t] of tickets) if (t.exp < now) tickets.delete(k);
    for (const [k, s] of servers) if (now - s.at > 60000) servers.delete(k);
    for (const p of [...parties.values()]) for (const [a, m] of [...p.members]) if (now - m.at > 120000 && presence.get(a)?.state !== 'game') leave(a);
  }

  return { touch, setInGame, presenceOf, request, accept, remove, block, unblock, list, view, partyOf, create, joinByCode, joinById, invite, leave, kick, promote, ready, heartbeat, browser, play, redeem, sweep, isBlocked,
    clearPartyServer: (me) => { const p = parties.get(partyOf.get(me)); if (p && p.leader === me) p.server = ''; } };
}
