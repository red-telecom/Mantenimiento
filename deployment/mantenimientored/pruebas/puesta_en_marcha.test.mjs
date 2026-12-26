// Cada enlace del centro de puesta en marcha lleva a una pantalla que existe (MR-047).
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const lee = (f) => readFileSync(new URL(`../../../${f}`, import.meta.url), 'utf8');

test('las pantallas enlazadas existen', () => {
  const rutas = new Set([...lee('lib/router.dart').matchAll(/path: '([^']+)'/g)].map((m) => m[1]));
  const enlaces = [...lee('supabase/migrations/20270104090000_puesta_en_marcha.sql').matchAll(/'(\/[a-z/-]+)(?:\?[^']*)?'/g)].map((m) => m[1]);
  assert.ok(enlaces.length >= 12);
  assert.deepEqual(enlaces.filter((r) => !rutas.has(r)), []);
});
