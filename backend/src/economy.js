// Registro centralizzato del DNA. Nessun altro modulo modifica accounts.dna o accounts.xp.
import { randomUUID } from 'node:crypto';
import { balance, missions, achievements, biomes, stages } from './data.js';
import { levelFromXp, levelUpDna, itemInfo, starterItems, missionPeriod, activeMissions, TRACKS, PATHS, upgradeCost, onPath, refuseGene, GENE_VERSION, lineOf, validateBlueprint } from './rules.js';

export class GameError extends Error {
  constructor(code, status = 400) { super(code); this.code = code; this.status = status; }
}

export function economy(db, clock = Date.now) {
  // Registra una transazione. Se la chiave idem esiste già non succede nulla e restituisce null.
  function record(account, amount, type, reason, idem, purchaseRef = null) {
    if (!Number.isSafeInteger(amount)) throw new GameError('ERR_AMOUNT');
    return db.tx(() => {
      if (db.get('SELECT 1 FROM ledger WHERE idem = ?', idem)) return null;
      const row = db.get('SELECT dna FROM accounts WHERE id = ?', account);
      if (!row) throw new GameError('ERR_ACCOUNT', 404);
      const after = row.dna + amount;
      if (after < 0) throw new GameError('ERR_DNA', 402);
      const entry = { id: randomUUID(), account_id: account, amount, type, reason, created_at: clock(), balance_before: row.dna, balance_after: after, purchase_ref: purchaseRef, idem };
      db.run('INSERT INTO ledger VALUES (?,?,?,?,?,?,?,?,?,?)', ...Object.values(entry));
      db.run('UPDATE accounts SET dna = ? WHERE id = ?', after, account);
      return entry;
    });
  }

  function addXp(account, amount) {
    if (!(amount > 0)) return;
    const { xp } = db.get('SELECT xp FROM accounts WHERE id = ?', account);
    const before = levelFromXp(xp);
    const after = levelFromXp(xp + amount);
    db.run('UPDATE accounts SET xp = xp + ? WHERE id = ?', amount, account);
    for (let l = before + 1; l <= after; l++) record(account, levelUpDna(l), 'level', 'level:' + l, `level:${account}:${l}`);
  }

  function signupGrant(account) {
    db.tx(() => {
      record(account, balance.economy.starting_dna, 'grant', 'signup', 'signup:' + account);
      for (const item of starterItems()) db.run('INSERT OR IGNORE INTO inventory VALUES (?,?,?)', account, item, clock());
    });
  }

  const owned = (account) => new Set(db.all('SELECT item FROM inventory WHERE account_id = ?', account).map((r) => r.item));
  const level = (account) => levelFromXp(db.get('SELECT xp FROM accounts WHERE id = ?', account)?.xp ?? 0);

  // Acquisto atomico: o tutti gli elementi richiesti, o nessuno.
  function buy(account, items) {
    if (!Array.isArray(items) || items.length < 1 || items.length > 64 || items.some((i) => typeof i !== 'string')) throw new GameError('ERR_ITEM');
    return db.tx(() => {
      const have = owned(account);
      const lvl = level(account);
      for (const item of new Set(items)) {
        if (have.has(item)) continue;
        const info = itemInfo(item);
        if (!info) throw new GameError('ERR_ITEM');
        if (info.level > lvl) throw new GameError('ERR_LEVEL', 403);
        record(account, -info.cost, 'purchase', item, `item:${account}:${item}`);
        db.run('INSERT INTO inventory VALUES (?,?,?)', account, item, clock());
        bump(account, item.startsWith('spec:') ? 'specializations' : 'parts_unlocked', 1);
      }
    });
  }

  const upgrades = (account) => JSON.parse(db.get('SELECT upgrades FROM accounts WHERE id = ?', account)?.upgrades ?? '{}');

  // Potenzia una famiglia di parti di n gradi, mai oltre il livello dell'account.
  function upgrade(account, track, n = 1) {
    if (!TRACKS.includes(track) || !Number.isInteger(n) || n < 1 || n > 1000) throw new GameError('ERR_ITEM');
    db.tx(() => {
      const have = upgrades(account);
      const from = have[track] ?? 0;
      if (from + n > level(account)) throw new GameError('ERR_UPGRADE_LEVEL', 403);
      let total = 0;
      for (let i = 1; i <= n; i++) total += upgradeCost(from + i);
      if (!record(account, -total, 'upgrade', `${track}:${from + n}`, `upgrade:${account}:${track}:${from + n}`)) throw new GameError('ERR_ITEM', 409);
      have[track] = from + n;
      db.run('UPDATE accounts SET upgrades = ? WHERE id = ?', JSON.stringify(have), account);
      bump(account, 'upgrades', n);
    });
  }

  // Razza di ogni essere, per stirpe. La bocca adatta è compresa nella scelta.
  const races = (account) => JSON.parse(db.get('SELECT races FROM accounts WHERE id = ?', account)?.races ?? '{}');
  const writeRaces = (account, all) => db.run('UPDATE accounts SET races = ? WHERE id = ?', JSON.stringify(all), account);
  function setRace(account, line, race) {
    writeRaces(account, { ...races(account), [line]: race });
    db.run('INSERT OR IGNORE INTO inventory VALUES (?,?,?)', account, balance.diets[race].start, clock());
  }
  function dropRace(account, line) {
    const all = races(account);
    delete all[line];
    writeRaces(account, all);
    const genes = genetics(account);
    delete genes[line];
    db.run('UPDATE accounts SET genetics = ? WHERE id = ?', JSON.stringify(genes), account);
  }

  // Un carattere genetico per passaggio, nell'ordine, della razza giusta e solo nei mondi già aperti: per sempre.
  const genetics = (account) => JSON.parse(db.get('SELECT genetics FROM accounts WHERE id = ?', account)?.genetics ?? '{}');
  function chooseTrait(account, line, step, id) {
    db.tx(() => {
      if (!db.all('SELECT blueprint FROM creatures WHERE account_id = ?', account).some((c) => lineOf(JSON.parse(c.blueprint)) === line)) throw new GameError('ERR_CREATURE', 404);
      const race = races(account);
      if (!Object.hasOwn(race, line)) throw new GameError('ERR_RACE_FIRST', 409);
      const all = genetics(account);
      const have = Object.hasOwn(all, line) ? all[line].traits : {};
      const error = refuseGene(have, race[line], step, id, reached(account));
      if (error) throw new GameError(error, 409);
      all[line] = { version: GENE_VERSION, traits: { ...have, [step]: id } };
      db.run('UPDATE accounts SET genetics = ? WHERE id = ?', JSON.stringify(all), account);
    });
  }
  // Mondo più avanzato aperto all'account (LocalAccount.reached).
  function reached(account) {
    const stat = (s) => db.get('SELECT value FROM stats WHERE account_id = ? AND stat = ?', account, s)?.value ?? 0;
    return Math.min(Math.max(Math.trunc(stat('world')), stat('ascensions') >= 1 ? 1 : 0), stages.length - 1);
  }

  // Un essere nato prima della 0.7 sceglie la razza una volta sola; per quelli nuovi la decide il primo salvataggio.
  function chooseRace(account, line, race) {
    if (!PATHS.includes(race)) throw new GameError('ERR_ITEM');
    db.tx(() => {
      const forms = db.all('SELECT id, blueprint FROM creatures WHERE account_id = ?', account).map((c) => ({ id: c.id, old: JSON.parse(c.blueprint) })).filter((c) => lineOf(c.old) === line);
      if (!forms.length) throw new GameError('ERR_CREATURE', 404);
      if (Object.hasOwn(races(account), line)) throw new GameError('ERR_PATH_CHOSEN', 409);
      setRace(account, line, race);
      for (const { id, old } of forms) {
        const bp = onPath(old, race);
        db.run('UPDATE creatures SET blueprint = ?, updated_at = ? WHERE id = ?', JSON.stringify(validateBlueprint(bp, owned(account), level(account)) ? { ...old, diet: race } : bp), clock(), id);
      }
    });
  }

  const MAX_STATS = new Set(['max_mass', 'best_life_s', 'world']);
  const KNOWN = new Set([...Object.values(missions), ...Object.values(achievements)].map((m) => m.stat));
  KNOWN.add('world');
  for (const b of Object.keys(biomes)) KNOWN.add(`biome_${b}_s`);

  // Aggiorna statistica totale e tutte le missioni che la osservano.
  function bump(account, stat, value) {
    if (!KNOWN.has(stat) || !Number.isFinite(value) || value <= 0) return;
    const max = MAX_STATS.has(stat);
    db.run(`INSERT INTO stats VALUES (?,?,?) ON CONFLICT DO UPDATE SET value = ${max ? 'MAX(value, excluded.value)' : 'value + excluded.value'}`, account, stat, value);
    const now = clock();
    for (const id of activeMissions(now)) {
      const m = missions[id];
      if (m.stat !== stat) continue;
      db.run(`INSERT INTO mission_progress (account_id, mission, period, progress) VALUES (?,?,?,?) ON CONFLICT DO UPDATE SET progress = ${max ? 'MAX(progress, excluded.progress)' : 'progress + excluded.progress'}`,
        account, id, missionPeriod(m.cat, now), value);
    }
  }

  function missionList(account) {
    const now = clock();
    return activeMissions(now).map((id) => {
      const m = missions[id];
      const row = db.get('SELECT progress, claimed FROM mission_progress WHERE account_id = ? AND mission = ? AND period = ?', account, id, missionPeriod(m.cat, now));
      return { id, progress: Math.min(row?.progress ?? 0, m.goal), claimed: !!row?.claimed };
    });
  }

  function claimMission(account, id) {
    return db.tx(() => {
      const now = clock();
      if (typeof id !== 'string' || !Object.hasOwn(missions, id) || !activeMissions(now).includes(id)) throw new GameError('ERR_MISSION', 404);
      const m = missions[id];
      const period = missionPeriod(m.cat, now);
      const row = db.get('SELECT progress, claimed FROM mission_progress WHERE account_id = ? AND mission = ? AND period = ?', account, id, period);
      if (!row || row.progress < m.goal) throw new GameError('ERR_MISSION_PROGRESS', 409);
      if (row.claimed) throw new GameError('ERR_MISSION_CLAIMED', 409);
      db.run('UPDATE mission_progress SET claimed = 1 WHERE account_id = ? AND mission = ? AND period = ?', account, id, period);
      record(account, m.dna, 'mission', id, `mission:${account}:${id}:${period}`);
      addXp(account, m.xp);
    });
  }

  function achievementList(account) {
    return Object.keys(achievements).map((id) => {
      const a = achievements[id];
      const v = db.get('SELECT value FROM stats WHERE account_id = ? AND stat = ?', account, a.stat)?.value ?? 0;
      return { id, progress: Math.min(v, a.goal), claimed: !!db.get('SELECT 1 FROM ledger WHERE idem = ?', `achievement:${account}:${id}`) };
    });
  }

  function claimAchievement(account, id) {
    return db.tx(() => {
      if (typeof id !== 'string' || !Object.hasOwn(achievements, id)) throw new GameError('ERR_MISSION', 404);
      const a = achievementList(account).find((x) => x.id === id);
      if (a.progress < achievements[id].goal) throw new GameError('ERR_MISSION_PROGRESS', 409);
      if (!record(account, achievements[id].dna, 'achievement', id, `achievement:${account}:${id}`)) throw new GameError('ERR_MISSION_CLAIMED', 409);
      addXp(account, achievements[id].xp);
    });
  }

  // Consolidamento ricompense dal server di gioco. Lo stesso id non viene mai applicato due volte.
  function commitMatch(b) {
    const E = balance.economy;
    const okInt = (v, max) => Number.isInteger(v) && v >= 0 && v <= max;
    if (typeof b.id !== 'string' || b.id.length > 120 || !okInt(b.dna, E.max_commit_dna) || !okInt(b.xp, E.max_commit_xp)) throw new GameError('ERR_COMMIT');
    return db.tx(() => {
      if (!db.get('SELECT 1 FROM accounts WHERE id = ?', b.account)) throw new GameError('ERR_ACCOUNT', 404);
      if (db.get('SELECT 1 FROM commits WHERE id = ?', b.id)) return false;
      db.run('INSERT INTO commits VALUES (?,?,?,?)', b.id, b.account, String(b.server ?? ''), clock());
      if (b.dna > 0) record(b.account, b.dna, 'match', 'gameplay', 'match:' + b.id);
      for (const [stat, v] of Object.entries(b.counters ?? {})) bump(b.account, stat, Number(v));
      for (const biome of b.discoveries ?? []) {
        if (Object.hasOwn(biomes, biome) && record(b.account, E.biome_discovery_dna, 'discovery', biome, `discover:${b.account}:${biome}`)) addXp(b.account, E.biome_discovery_xp);
      }
      addXp(b.account, b.xp);
      const c = b.counters ?? {};
      if (b.creature) db.run('UPDATE creatures SET xp = xp + ?, play_seconds = play_seconds + ?, best_mass = MAX(best_mass, ?) WHERE id = ? AND account_id = ?',
        Math.round(b.xp * balance.progression.creature_xp_share), Math.round(Number(c.survival_s) || 0), Number(c.max_mass) || 0, b.creature, b.account);
      const key = b.id.split(':').slice(0, 2).join(':');
      db.run(`INSERT INTO matches (account_id, server_id, match_key, started_at, updated_at, dna, xp, max_mass, kills) VALUES (?,?,?,?,?,?,?,?,?)
        ON CONFLICT DO UPDATE SET updated_at = excluded.updated_at, dna = dna + excluded.dna, xp = xp + excluded.xp, max_mass = MAX(max_mass, excluded.max_mass), kills = kills + excluded.kills`,
        b.account, String(b.server ?? ''), key, clock(), clock(), b.dna, b.xp, Number(c.max_mass) || 0, Math.round(Number(c.kills) || 0));
      return true;
    });
  }

  const discovered = (account) => db.all("SELECT reason FROM ledger WHERE account_id = ? AND type = 'discovery'", account).map((r) => r.reason);

  return { record, addXp, signupGrant, owned, level, buy, upgrades, upgrade, chooseRace, setRace, dropRace, races, genetics, chooseTrait, bump, missionList, claimMission, achievementList, claimAchievement, commitMatch, discovered };
}
