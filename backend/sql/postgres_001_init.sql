-- Schema iniziale per PostgreSQL 15+, equivalente a 001_init.sql. Preparato, NON ancora provato su un database reale:
-- il backend attuale usa SQLite (vedi docs/ARCHITECTURE.md, "Passaggio a PostgreSQL").
BEGIN;
CREATE TABLE accounts (
  id TEXT PRIMARY KEY, username TEXT NOT NULL, username_key TEXT NOT NULL UNIQUE, friend_code TEXT NOT NULL UNIQUE,
  email_key TEXT UNIQUE, password_hash TEXT, guest SMALLINT NOT NULL DEFAULT 1, avatar TEXT NOT NULL DEFAULT 'cell',
  created_at BIGINT NOT NULL, xp BIGINT NOT NULL DEFAULT 0 CHECK (xp >= 0), dna BIGINT NOT NULL DEFAULT 0 CHECK (dna >= 0),
  active_creature TEXT, settings JSONB NOT NULL DEFAULT '{}', privacy JSONB NOT NULL DEFAULT '{}'
);
CREATE TABLE identities (provider TEXT NOT NULL, subject TEXT NOT NULL, account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, linked_at BIGINT NOT NULL, PRIMARY KEY (provider, subject));
CREATE TABLE sessions (token_hash TEXT PRIMARY KEY, account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, created_at BIGINT NOT NULL, expires_at BIGINT NOT NULL);
CREATE INDEX sessions_account ON sessions(account_id);
-- Registro delle transazioni: sola aggiunta. idem garantisce che ogni accredito avvenga una volta sola.
CREATE TABLE ledger (
  id TEXT PRIMARY KEY, account_id TEXT NOT NULL REFERENCES accounts(id), amount BIGINT NOT NULL, type TEXT NOT NULL, reason TEXT NOT NULL,
  created_at BIGINT NOT NULL, balance_before BIGINT NOT NULL, balance_after BIGINT NOT NULL CHECK (balance_after >= 0), purchase_ref TEXT, idem TEXT NOT NULL UNIQUE
);
CREATE INDEX ledger_account ON ledger(account_id, created_at);
CREATE FUNCTION ledger_append_only() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'ledger append-only'; END $$;
CREATE TRIGGER ledger_guard BEFORE UPDATE OR DELETE ON ledger FOR EACH ROW EXECUTE FUNCTION ledger_append_only();
CREATE TABLE commits (id TEXT PRIMARY KEY, account_id TEXT NOT NULL, server_id TEXT NOT NULL, created_at BIGINT NOT NULL);
CREATE TABLE inventory (account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, item TEXT NOT NULL, acquired_at BIGINT NOT NULL, PRIMARY KEY (account_id, item));
CREATE TABLE creatures (
  id TEXT PRIMARY KEY, account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, name TEXT NOT NULL, blueprint JSONB NOT NULL, schema_version INTEGER NOT NULL,
  created_at BIGINT NOT NULL, updated_at BIGINT NOT NULL, xp BIGINT NOT NULL DEFAULT 0, play_seconds BIGINT NOT NULL DEFAULT 0, best_mass DOUBLE PRECISION NOT NULL DEFAULT 0
);
CREATE INDEX creatures_account ON creatures(account_id);
CREATE TABLE creature_versions (creature_id TEXT NOT NULL REFERENCES creatures(id) ON DELETE CASCADE, version INTEGER NOT NULL, blueprint JSONB NOT NULL, created_at BIGINT NOT NULL, PRIMARY KEY (creature_id, version));
CREATE TABLE stats (account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, stat TEXT NOT NULL, value DOUBLE PRECISION NOT NULL, PRIMARY KEY (account_id, stat));
CREATE INDEX stats_rank ON stats(stat, value DESC);
CREATE TABLE mission_progress (account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, mission TEXT NOT NULL, period TEXT NOT NULL, progress DOUBLE PRECISION NOT NULL DEFAULT 0, claimed SMALLINT NOT NULL DEFAULT 0, PRIMARY KEY (account_id, mission, period));
CREATE TABLE matches (id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, server_id TEXT NOT NULL, match_key TEXT NOT NULL, started_at BIGINT NOT NULL, updated_at BIGINT NOT NULL, dna BIGINT NOT NULL DEFAULT 0, xp BIGINT NOT NULL DEFAULT 0, max_mass DOUBLE PRECISION NOT NULL DEFAULT 0, kills INTEGER NOT NULL DEFAULT 0, UNIQUE (account_id, match_key));
CREATE TABLE friends (a TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, b TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, state TEXT NOT NULL CHECK (state IN ('pending','accepted','blocked')), created_at BIGINT NOT NULL, PRIMARY KEY (a, b));
CREATE INDEX friends_b ON friends(b);
CREATE TABLE purchases (id TEXT PRIMARY KEY, account_id TEXT NOT NULL REFERENCES accounts(id), provider TEXT NOT NULL, receipt_key TEXT NOT NULL UNIQUE, product TEXT NOT NULL, state TEXT NOT NULL, created_at BIGINT NOT NULL);
CREATE TABLE reports (id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, reporter TEXT NOT NULL, target TEXT NOT NULL, reason TEXT NOT NULL, created_at BIGINT NOT NULL);
CREATE TABLE migrations (name TEXT PRIMARY KEY, applied_at BIGINT NOT NULL);
COMMIT;
