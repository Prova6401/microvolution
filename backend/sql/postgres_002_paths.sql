-- 0.7: ogni essere (stirpe) ha la sua razza, scelta una volta sola; i potenziamenti si comprano con il DNA.
ALTER TABLE accounts ADD COLUMN races JSONB NOT NULL DEFAULT '{}';
ALTER TABLE accounts ADD COLUMN upgrades JSONB NOT NULL DEFAULT '{}';
