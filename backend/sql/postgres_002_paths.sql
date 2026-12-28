-- 0.7: percorso evolutivo scelto una volta sola e potenziamenti comprati con il DNA.
ALTER TABLE accounts ADD COLUMN path TEXT NOT NULL DEFAULT '' CHECK (path IN ('', 'herb', 'omni', 'carn'));
ALTER TABLE accounts ADD COLUMN upgrades JSONB NOT NULL DEFAULT '{}';
