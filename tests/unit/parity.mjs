// Confronta le regole GDScript (tests/output/parity.json, scritto da unit.gd) con quelle JavaScript del backend.
import { readFileSync } from 'node:fs';
import * as R from '../../backend/src/rules.js';
const p = JSON.parse(readFileSync(new URL('../output/parity.json', import.meta.url), 'utf8'));
let n = 0, bad = 0;
const same = (what, a, b) => { n++; if (JSON.stringify(a) !== JSON.stringify(b)) { bad++; if (bad < 12) console.log('FAIL', what, JSON.stringify(a), JSON.stringify(b)); } };
same('oggetti iniziali', [...p.starter].sort(), [...R.starterItems()].sort());
const starter = new Set(p.starter);
p.creatures.forEach((c, i) => {
  same(`complessità ${i}`, c.complexity, R.complexity(c.bp));
  same(`stadio ${i}`, [c.misfits, c.lacks], [R.misfits(c.bp), R.lacks(c.bp)]);
  same(`oggetti richiesti ${i}`, [...c.items].sort(), [...R.requiredItems(c.bp)].sort());
  same(`validazione con tutto ${i}`, c.owned, R.validateBlueprint(c.bp, new Set(c.items), c.level));
  same(`validazione iniziale ${i}`, c.starter, R.validateBlueprint(c.bp, starter, c.level));
});
for (const [xp, l, cx, cos, slots, dna] of p.levels) same(`livello ${xp}`, [l, cx, cos, slots, dna], [R.levelFromXp(xp), R.complexityLimit(l), R.cosmeticLimit(l), R.creatureSlots(l), R.levelUpDna(l)]);
for (const [n, cost, gains] of p.upgrades) same(`potenziamento ${n}`, [cost, gains], [R.upgradeCost(n), R.TRACKS.map((t) => Math.round(R.upgradeGain(t, n) * 1e4))]);
for (const [raw, diet, reached, have, id, step, error] of p.genes) same(`genoma ${id}`, [have, error], [R.cleanGenes(raw, diet, reached), R.refuseGene(have, diet, step, id, reached)]);
for (const [t, daily, d, w] of p.missions) same(`missioni ${t}`, [daily, d, w], [R.dailyMissions(t * 1000), R.missionPeriod('daily', t * 1000), R.missionPeriod('weekly', t * 1000)]);
console.log(`PARITY: ${n} confronti, ${bad} differenze`);
process.exit(bad ? 1 : 0);
