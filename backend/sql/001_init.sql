-- Schema iniziale (SQLite). La versione PostgreSQL equivalente è in postgres_001_init.sql.
CREATE TABLE accounts (
  id TEXT PRIMARY KEY, username TEXT NOT NULL, username_key TEXT NOT NULL UNIQUE, friend_code TEXT NOT NULL UNIQUE,
  email_key TEXT UNIQUE, password_hash TEXT, guest INTEGER NOT NULL DEFAULT 1, avatar TEXT NOT NULL DEFAULT 'cell',
  created_at INTEGER NOT NULL, xp INTEGER NOT NULL DEFAULT 0 CHECK (xp >= 0), dna INTEGER NOT NULL DEFAULT 0 CHECK (dna >= 0),
  active_creature TEXT, settings TEXT NOT NULL DEFAULT '{}', privacy TEXT NOT NULL DEFAULT '{}'
) STRICT;
CREATE TABLE identities (provider TEXT NOT NULL, subject TEXT NOT NULL, account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, linked_at INTEGER NOT NULL, PRIMARY KEY (provider, subject)) STRICT;
CREATE TABLE sessions (token_hash TEXT PRIMARY KEY, account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, created_at INTEGER NOT NULL, expires_at INTEGER NOT NULL) STRICT;
CREATE INDEX sessions_account ON sessions(account_id);
-- Registro delle transazioni: sola aggiunta. idem garantisce che ogni accredito avvenga una volta sola.
CREATE TABLE ledger (
  id TEXT PRIMARY KEY, account_id TEXT NOT NULL REFERENCES accounts(id), amount INTEGER NOT NULL, type TEXT NOT NULL, reason TEXT NOT NULL,
  created_at INTEGER NOT NULL, balance_before INTEGER NOT NULL, balance_after INTEGER NOT NULL CHECK (balance_after >= 0), purchase_ref TEXT, idem TEXT NOT NULL UNIQUE
) STRICT;
CREATE INDEX ledger_account ON ledger(account_id, created_at);
CREATE TRIGGER ledger_no_update BEFORE UPDATE ON ledger BEGIN SELECT RAISE(ABORT, 'ledger append-only'); END;
CREATE TRIGGER ledger_no_delete BEFORE DELETE ON ledger BEGIN SELECT RAISE(ABORT, 'ledger append-only'); END;
CREATE TABLE commits (id TEXT PRIMARY KEY, account_id TEXT NOT NULL, server_id TEXT NOT NULL, created_at INTEGER NOT NULL) STRICT;
CREATE TABLE inventory (account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, item TEXT NOT NULL, acquired_at INTEGER NOT NULL, PRIMARY KEY (account_id, item)) STRICT;
CREATE TABLE creatures (
  id TEXT PRIMARY KEY, account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, name TEXT NOT NULL, blueprint TEXT NOT NULL, schema_version INTEGER NOT NULL,
  created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, xp INTEGER NOT NULL DEFAULT 0, play_seconds INTEGER NOT NULL DEFAULT 0, best_mass REAL NOT NULL DEFAULT 0
) STRICT;
CREATE INDEX creatures_account ON creatures(account_id);
CREATE TABLE creature_versions (creature_id TEXT NOT NULL REFERENCES creatures(id) ON DELETE CASCADE, version INTEGER NOT NULL, blueprint TEXT NOT NULL, created_at INTEGER NOT NULL, PRIMARY KEY (creature_id, version)) STRICT;
CREATE TABLE stats (account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, stat TEXT NOT NULL, value REAL NOT NULL, PRIMARY KEY (account_id, stat)) STRICT;
CREATE INDEX stats_rank ON stats(stat, value DESC);
CREATE TABLE mission_progress (account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, mission TEXT NOT NULL, period TEXT NOT NULL, progress REAL NOT NULL DEFAULT 0, claimed INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (account_id, mission, period)) STRICT;
CREATE TABLE matches (id INTEGER PRIMARY KEY AUTOINCREMENT, account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, server_id TEXT NOT NULL, match_key TEXT NOT NULL, started_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, dna INTEGER NOT NULL DEFAULT 0, xp INTEGER NOT NULL DEFAULT 0, max_mass REAL NOT NULL DEFAULT 0, kills INTEGER NOT NULL DEFAULT 0, UNIQUE (account_id, match_key)) STRICT;
CREATE TABLE friends (a TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, b TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, state TEXT NOT NULL CHECK (state IN ('pending','accepted','blocked')), created_at INTEGER NOT NULL, PRIMARY KEY (a, b)) STRICT;
CREATE INDEX friends_b ON friends(b);
CREATE TABLE purchases (id TEXT PRIMARY KEY, account_id TEXT NOT NULL REFERENCES accounts(id), provider TEXT NOT NULL, receipt_key TEXT NOT NULL UNIQUE, product TEXT NOT NULL, state TEXT NOT NULL, created_at INTEGER NOT NULL) STRICT;
CREATE TABLE reports (id INTEGER PRIMARY KEY AUTOINCREMENT, reporter TEXT NOT NULL, target TEXT NOT NULL, reason TEXT NOT NULL, created_at INTEGER NOT NULL) STRICT;
