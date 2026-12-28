-- 0.7: ogni essere (stirpe) ha la sua razza, scelta una volta sola; i potenziamenti si comprano con il DNA.
ALTER TABLE accounts ADD COLUMN races TEXT NOT NULL DEFAULT '{}';
ALTER TABLE accounts ADD COLUMN upgrades TEXT NOT NULL DEFAULT '{}';
