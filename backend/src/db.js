// Accesso ai dati. SQLite integrato in Node: nessuna dipendenza esterna per lo sviluppo locale.
import { DatabaseSync } from 'node:sqlite';
import { readdirSync, readFileSync, mkdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const sqlDir = join(dirname(fileURLToPath(import.meta.url)), '..', 'sql');

export function openDb(path) {
  if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
  const raw = new DatabaseSync(path);
  raw.exec('PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 3000; PRAGMA synchronous = NORMAL;');
  raw.exec('CREATE TABLE IF NOT EXISTS migrations (name TEXT PRIMARY KEY, applied_at INTEGER NOT NULL) STRICT');
  const done = new Set(raw.prepare('SELECT name FROM migrations').all().map((r) => r.name));
  for (const f of readdirSync(sqlDir).filter((f) => /^\d+_.*\.sql$/.test(f)).sort()) {
    if (done.has(f)) continue;
    raw.exec('BEGIN');
    try {
      raw.exec(readFileSync(join(sqlDir, f), 'utf8'));
      raw.prepare('INSERT INTO migrations VALUES (?, ?)').run(f, Date.now());
      raw.exec('COMMIT');
    } catch (e) { raw.exec('ROLLBACK'); throw e; }
  }
  const cache = new Map();
  const stmt = (sql) => { let s = cache.get(sql); if (!s) cache.set(sql, (s = raw.prepare(sql))); return s; };
  let depth = 0;
  return {
    get: (sql, ...a) => stmt(sql).get(...a),
    all: (sql, ...a) => stmt(sql).all(...a),
    run: (sql, ...a) => stmt(sql).run(...a),
    // Transazione sincrona; le chiamate annidate si fondono in quella esterna.
    tx(fn) {
      if (depth > 0) return fn();
      raw.exec('BEGIN IMMEDIATE');
      depth++;
      try { const r = fn(); raw.exec('COMMIT'); return r; } catch (e) { raw.exec('ROLLBACK'); throw e; } finally { depth--; }
    },
    close: () => raw.close(),
  };
}
