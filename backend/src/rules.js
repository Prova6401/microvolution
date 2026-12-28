// Regole di progressione e validazione. Funzioni pure, gemelle di scripts/evolution/progression.gd
// e scripts/creatures/blueprint.gd: tests/rules_parity.py verifica che diano gli stessi risultati.
import { balance, parts, looks, missions, stages, genetics } from './data.js';

const P = balance.progression;

// GDScript roundi() arrotonda i mezzi lontano da zero: per valori positivi coincide con Math.round.
export const xpForLevel = (level) => Math.round(P.xp_base * Math.pow(level, P.xp_exponent));

export function levelFromXp(xp) {
  let level = 1;
  while (level < P.max_level && xp >= xpForLevel(level)) xp -= xpForLevel(level++);
  return level;
}

export const complexityLimit = (level) => Math.min(Math.trunc(P.complexity_base + P.complexity_per_level * (level - 1)), P.complexity_max);
export const cosmeticLimit = (level) => Math.min(Math.trunc(P.cosmetic_slots_base + P.cosmetic_slots_per_level * (level - 1)), P.cosmetic_slots_max);
export const creatureSlots = (level) => Math.min(P.creature_slots_base + P.creature_slots_per_10_levels * Math.floor(level / 10), P.creature_slots_max);
export const levelUpDna = (level) => Math.trunc(balance.economy.level_up_dna_base + balance.economy.level_up_dna_per_level * level);

// Potenziamenti comprati con il DNA: gemelli di scripts/evolution/upgrades.gd.
export const TRACKS = Object.keys(balance.upgrades.tracks);
export const PATHS = Object.keys(balance.diets);
export const upgradeCost = (n) => Math.round(balance.upgrades.cost_base * n * Math.pow(balance.upgrades.cost_growth, n - 1));
export function upgradeGain(track, n) {
  const t = balance.upgrades.tracks[track];
  return 1 + t.k * (t.curve === 'line' ? n : Math.log(1 + n / balance.upgrades.soft));
}

// La stessa creatura sul percorso evolutivo scelto (Blueprint.on_path).
export const onPath = (bp, path) => ({ ...bp, diet: path, parts: bp.parts.map((p) => (p.id === 'mouth_filter' ? { ...p, id: balance.diets[path].start } : p)) });

// Caratteri genetici permanenti: gemelli di Genetics.clean, refuse e missing (scripts/evolution/genetics.gd).
export const GENE_VERSION = 1;
export const GENE_STEPS = 4;
const trait = (id) => (typeof id === 'string' && Object.hasOwn(genetics.traits, id) ? genetics.traits[id] : null);
export function cleanGenes(raw, diet, reached = GENE_STEPS) {
  const plain = (v) => v && typeof v === 'object' && !Array.isArray(v);
  const src = plain(raw) ? (Object.hasOwn(raw, 'traits') ? raw.traits : raw) : null;
  const out = {};
  if (!plain(src)) return out;
  for (let step = 1; step <= Math.min(GENE_STEPS, reached); step++) {
    const t = Object.hasOwn(src, String(step)) ? trait(src[step]) : null;
    if (t && t.diet === diet && t.step === step) out[step] = src[step];
  }
  return out;
}
export function refuseGene(have, diet, step, id, reached) {
  const t = trait(id);
  if (!t || !Number.isInteger(step) || step < 1 || step > GENE_STEPS || t.step !== step || t.diet !== diet) return 'ERR_GENE';
  if (step > reached) return 'ERR_GENE_EARLY';
  if (Object.hasOwn(have, String(step))) return 'ERR_GENE_CHOSEN';
  if (step > 1 && !Object.hasOwn(have, String(step - 1))) return 'ERR_GENE_ORDER';
  return '';
}

export function itemInfo(item) {
  const own = (o, k) => (Object.hasOwn(o, k) ? o[k] : null);
  if (item.startsWith('pattern:')) { const p = own(looks.patterns, item.slice(8)); return p && { cost: p.cost, level: p.lvl }; }
  if (item.startsWith('material:')) { const m = own(looks.materials, item.slice(9)); return m && { cost: m.cost, level: m.lvl }; }
  if (item.startsWith('spec:')) { const s = own(balance.specializations, item.slice(5)); return s && { cost: s.dna, level: s.level }; }
  const d = own(parts, item);
  return d && { cost: d.cost, level: d.lvl };
}

export function starterItems() {
  return [
    ...Object.keys(parts).filter((id) => parts[id].cost === 0),
    ...Object.keys(looks.patterns).filter((id) => looks.patterns[id].cost === 0).map((id) => 'pattern:' + id),
    ...Object.keys(looks.materials).filter((id) => looks.materials[id].cost === 0).map((id) => 'material:' + id),
    'spec:none',
  ];
}

function spotCount(p) {
  const centered = Math.abs(p.s) < 0.04 || p.t < 0.015 || p.t > 0.985;
  if (p.sym === 1) return centered ? 1 : 2;
  if (p.sym === 2) return p.n;
  if (p.sym === 3) return p.n * (Math.abs(p.s) >= 0.04 ? 2 : 1);
  return 1;
}

function weight(p) {
  const n = spotCount(p);
  if (n > 1) return 0.5 * n;
  return Math.abs(p.s) < 0.15 || p.t < 0.015 || p.t > 0.985 ? 1 : 0.6;
}

export function complexity(bp) {
  let total = 0;
  for (const p of bp.parts) {
    const d = parts[p.id];
    if (d.cos) continue;
    total += d.cx * weight(p) * Math.sqrt(p.sc * Math.sqrt(p.len * p.wid));
  }
  return Math.ceil(total - 0.0001);
}

export const requiredItems = (bp) => [...new Set(bp.parts.map((p) => p.id)), 'pattern:' + bp.pattern.id, 'material:' + bp.material.id, 'spec:' + bp.spec];

// Uno stadio evolutivo ammette certe parti e ne pretende altre: vedi "stadi evolutivi" in blueprint.gd.
const fits = (d, era) => era >= (d.st ?? 0) && era <= (d.end ?? 99);

export function misfits(bp) {
  const out = bp.parts.map((p, i) => (fits(parts[p.id], bp.era) ? -1 : i)).filter((i) => i >= 0);
  return fits(looks.materials[bp.material.id], bp.era) ? out : [...out, 'material'];
}

function slenderness(nodes) {
  const length = nodes[0].w + nodes.at(-1).w + nodes.slice(1).reduce((n, x) => n + x.g, 0);
  return length / (Math.max(1, ...nodes.map((n) => n.w)) * 2);
}

// Chi ha un piano corporeo suo (guscio, campana, braccia…) non deve avere le parti di un pesce.
export const lacks = (bp) => bp.parts.some((p) => parts[p.id].plan) ? [] : stages[bp.era].needs
  .filter((n) => (n.slender ? slenderness(bp.body.nodes) < n.slender - 0.001 : !bp.parts.some((p) => n.any.includes(p.id)))).map((n) => n.id);

// Le forme di una stirpe nei vari stadi occupano un posto solo; di ogni stadio ce n'è una.
export const lineOf = (bp) => bp.line ?? bp.id;
export function hasRoom(creatures, bp, level) {
  const kin = creatures.filter((c) => lineOf(c) === lineOf(bp));
  if (!kin.length) return new Set(creatures.map(lineOf)).size < creatureSlots(level);
  return !kin.some((c) => (c.era ?? 0) === bp.era);
}

const num = (v, lo, hi) => typeof v === 'number' && Number.isFinite(v) && v >= lo - 1e-6 && v <= hi + 1e-6;
const int = (v, lo, hi) => num(v, lo, hi) && Number.isInteger(v);
const color = (v) => typeof v === 'string' && /^#[0-9a-f]{6}$/i.test(v);

// Controllo strutturale severo: il client invia blueprint già normalizzati, tutto il resto è rifiutato.
export function validateBlueprint(bp, owned, level) {
  const L = balance.blueprint;
  if (!bp || typeof bp !== 'object' || Array.isArray(bp)) return 'ERR_BP_INVALID';
  if (bp.v !== 3) return 'ERR_BP_VERSION';
  if (JSON.stringify(bp).length > L.max_bytes) return 'ERR_BP_SIZE';
  if (typeof bp.id !== 'string' || !/^c_[0-9a-f]{18}$/.test(bp.id)) return 'ERR_BP_INVALID';
  if (typeof bp.line !== 'string' || !/^c_[0-9a-f]{18}$/.test(bp.line) || !int(bp.era, 0, stages.length - 1)) return 'ERR_BP_INVALID';
  if (typeof bp.name !== 'string' || bp.name.length < 1 || bp.name.length > 20 || /[<>[\]{}\\"\x00-\x1f]/.test(bp.name)) return 'ERR_BP_NAME';
  const nodes = bp.body?.nodes;
  if (!Array.isArray(nodes) || nodes.length < L.min_nodes || nodes.length > L.max_nodes) return 'ERR_BP_BODY';
  for (const [i, n] of nodes.entries()) {
    if (!n || !num(n.w, L.min_width, L.max_width) || !num(n.y, -L.max_offset * 2, L.max_offset * 2) || !num(n.a, -L.max_asym, L.max_asym)) return 'ERR_BP_BODY';
    if (i === 0 ? n.g !== 0 : !num(n.g, L.min_gap, L.max_gap)) return 'ERR_BP_BODY';
    if (i > 0) {
      if (Math.abs(n.y - nodes[i - 1].y) > n.g * L.max_slope + 0.05 || Math.abs(n.w - nodes[i - 1].w) > n.g * L.max_width_step + 0.05) return 'ERR_BP_BODY';
    }
  }
  if (!Array.isArray(bp.parts) || bp.parts.length > L.max_parts) return 'ERR_BP_PART';
  let mouth = false, drive = false, cosmetic = 0;
  for (const p of bp.parts) {
    if (!p || typeof p.id !== 'string' || !Object.hasOwn(parts, p.id)) return 'ERR_BP_PART';
    const ok = num(p.t, 0, 1) && num(p.s, -1, 1) && int(p.sym, 0, 3) && int(p.n, 2, 8) && num(p.rot, -180, 180) && num(p.sc, ...L.part_scale) && num(p.len, ...L.part_stretch)
      && num(p.wid, ...L.part_stretch) && num(p.cur, -1, 1) && int(p.var, 0, 3) && num(p.al, 0.4, 1) && num(p.gl, 0, 1) && int(p.z, -1, 1) && (p.col === '' || color(p.col));
    if (!ok) return 'ERR_BP_PART';
    const d = parts[p.id];
    if (d.lvl > level) return 'ERR_BP_LEVEL';
    mouth ||= d.cat === 'mouth';
    drive ||= d.cat === 'propulsion';
    if (d.cos) cosmetic++;
  }
  if (!mouth) return 'ERR_BP_MOUTH';
  if (!drive) return 'ERR_BP_DRIVE';
  for (const k of ['p', 's', 't', 'app', 'eye', 'mem', 'glow']) if (!color(bp.colors?.[k])) return 'ERR_BP_COLOR';
  if (!Object.hasOwn(looks.patterns, bp.pattern?.id ?? '') || !Object.hasOwn(looks.materials, bp.material?.id ?? '')) return 'ERR_BP_INVALID';
  if (!PATHS.includes(bp.diet) || !Object.hasOwn(balance.specializations, bp.spec ?? '')) return 'ERR_BP_INVALID';
  if (misfits(bp).length) return 'ERR_BP_ERA';
  if (lacks(bp).length) return 'ERR_BP_NEEDS';
  if (requiredItems(bp).some((i) => !owned.has(i))) return 'ERR_BP_OWNED';
  if (complexity(bp) > complexityLimit(level)) return 'ERR_BP_COMPLEXITY';
  if (cosmetic > cosmeticLimit(level)) return 'ERR_BP_COSMETIC';
  return '';
}

// Periodo di validità di una missione (UTC). Le giornaliere e settimanali ripartono da zero.
export function missionPeriod(cat, now) {
  const day = Math.floor(now / 86400000);
  if (cat === 'daily') return 'd' + day;
  if (cat === 'weekly') return 'w' + Math.floor((day + 3) / 7);
  return 'all';
}

// Ogni giorno 4 missioni giornaliere, scelte in modo deterministico e uguali per tutti.
export function dailyMissions(now) {
  const ids = Object.keys(missions).filter((id) => missions[id].cat === 'daily').sort();
  const day = Math.floor(now / 86400000);
  return Array.from({ length: Math.min(4, ids.length) }, (_, i) => ids[(day * 3 + i) % ids.length]);
}

export function activeMissions(now) {
  const daily = dailyMissions(now);
  return Object.keys(missions).filter((id) => missions[id].cat !== 'daily' || daily.includes(id));
}
