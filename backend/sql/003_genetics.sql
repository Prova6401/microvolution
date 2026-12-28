-- 0.8: caratteri genetici permanenti di ogni essere (stirpe): {"stirpe": {"version": 1, "traits": {"1": "herb_algivore"}}}.
ALTER TABLE accounts ADD COLUMN genetics TEXT NOT NULL DEFAULT '{}';
