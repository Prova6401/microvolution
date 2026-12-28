// Dati condivisi con il client Godot: gli stessi JSON di res://data.
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const dir = process.env.MV_DATA_DIR || join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'data');
const read = (f) => JSON.parse(readFileSync(join(dir, f + '.json'), 'utf8'));

export const balance = read('balance');
export const parts = read('parts');
export const looks = read('looks');
export const missions = read('missions');
export const achievements = read('achievements');
export const biomes = read('biomes');
export const shop = read('shop');
export const stages = read('stages').list;
export const genetics = read('genetics');
