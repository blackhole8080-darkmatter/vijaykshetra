// Vijaykshetra: turns the cones of beasts.kos into smooth bodies.
//
// The shapes of one body are blended into each other and the skin is found by surface nets, as
// software/sculpt.js does for people in the kosika repository; then the mesh is thinned, coloured,
// hung on its bones and given its gaits.
import { writeGlb, euler, quaternion } from './glb.mjs';
import { thin } from './figures.mjs';

const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255);
const smin = (a, b, k) => { const h = Math.max(k - Math.abs(a - b), 0) / k; return Math.min(a, b) - h * h * k * .25; };
function toCone(p, c) { // the distance to a round cone
  const d = c.d, q = [p[0] - c.a[0], p[1] - c.a[1], p[2] - c.a[2]], t = Math.max(0, Math.min(1, (q[0] * d[0] + q[1] * d[1] + q[2] * d[2]) / c.l2));
  return Math.hypot(q[0] - d[0] * t, q[1] - d[1] * t, q[2] - d[2] * t) - (c.ra + (c.rb - c.ra) * t);
}

function skinOf(cones, step) {
  const lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
  for (const c of cones) { const r = Math.max(c.ra, c.rb) + c.melt * .3; c.lo = [0, 1, 2].map(k => Math.min(c.a[k], c.b[k]) - r); c.hi = [0, 1, 2].map(k => Math.max(c.a[k], c.b[k]) + r); for (let k = 0; k < 3; k++) { lo[k] = Math.min(lo[k], c.lo[k] - 2 * step); hi[k] = Math.max(hi[k], c.hi[k] + 2 * step); } }
  // shapes of one colour melt together; two colours meet at a clean edge
  const field = (p, near) => { const by = {}; for (const c of near) { const d = toCone(p, c); by[c.paint] = by[c.paint] === undefined ? d : smin(by[c.paint], d, c.melt || .001); } let best = 1e9, paint = near[0]?.paint; for (const k in by) if (by[k] < best) { best = by[k]; paint = k; } return [best, paint]; };
  const at = (p, pad) => cones.filter(c => [0, 1, 2].every(k => p[k] > c.lo[k] - pad && p[k] < c.hi[k] + pad));
  const N = [0, 1, 2].map(k => Math.ceil((hi[k] - lo[k]) / step) + 1), id = (i, j, k) => (k * N[1] + j) * N[0] + i, F = new Float32Array(N[0] * N[1] * N[2]).fill(1), B = 6;
  for (let k0 = 0; k0 < N[2]; k0 += B) for (let j0 = 0; j0 < N[1]; j0 += B) for (let i0 = 0; i0 < N[0]; i0 += B) {
    const mid = [lo[0] + (i0 + B / 2) * step, lo[1] + (j0 + B / 2) * step, lo[2] + (k0 + B / 2) * step], near = at(mid, B * step * .5 + .1);
    if (!near.length) continue;
    for (let k = k0; k < Math.min(N[2], k0 + B); k++) for (let j = j0; j < Math.min(N[1], j0 + B); j++) for (let i = i0; i < Math.min(N[0], i0 + B); i++) F[id(i, j, k)] = field([lo[0] + i * step, lo[1] + j * step, lo[2] + k * step], near)[0];
  }
  const vid = new Int32Array(F.length).fill(-1), pos = [], tri = [], C = [0, 1, 2, 3, 4, 5, 6, 7].map(c => [c & 1, c >> 1 & 1, c >> 2 & 1]), E = [];
  for (let a = 0; a < 8; a++) for (const b of [1, 2, 4]) if (!(a & b)) E.push([a, a | b]);
  for (let k = 0; k < N[2] - 1; k++) for (let j = 0; j < N[1] - 1; j++) for (let i = 0; i < N[0] - 1; i++) {
    const g = C.map(c => F[id(i + c[0], j + c[1], k + c[2])]), under = g.filter(v => v < 0).length; if (!under || under === 8) continue;
    const s = [0, 0, 0]; let n = 0;
    for (const [a, b] of E) if ((g[a] < 0) !== (g[b] < 0)) { const f = g[a] / (g[a] - g[b]); for (let q = 0; q < 3; q++) s[q] += C[a][q] + (C[b][q] - C[a][q]) * f; n++; }
    vid[id(i, j, k)] = pos.length / 3; pos.push(lo[0] + (i + s[0] / n) * step, lo[1] + (j + s[1] / n) * step, lo[2] + (k + s[2] / n) * step);
  }
  const quad = (a, b, c, d, turn) => { if (Math.min(a, b, c, d) < 0) return; tri.push(...(turn ? [a, c, b, a, d, c] : [a, b, c, a, c, d])); };
  for (let k = 1; k < N[2] - 1; k++) for (let j = 1; j < N[1] - 1; j++) for (let i = 1; i < N[0] - 1; i++) {
    const s = F[id(i, j, k)] < 0;
    if (s !== F[id(i + 1, j, k)] < 0) quad(vid[id(i, j - 1, k - 1)], vid[id(i, j, k - 1)], vid[id(i, j, k)], vid[id(i, j - 1, k)], !s);
    if (s !== F[id(i, j + 1, k)] < 0) quad(vid[id(i - 1, j, k - 1)], vid[id(i - 1, j, k)], vid[id(i, j, k)], vid[id(i, j, k - 1)], !s);
    if (s !== F[id(i, j, k + 1)] < 0) quad(vid[id(i - 1, j - 1, k)], vid[id(i, j - 1, k)], vid[id(i, j, k)], vid[id(i - 1, j, k)], !s);
  }
  return { pos, tri, field, at };
}

// A gait: how each leg swings and folds, and how the back, neck and tail follow. Phases are in turns.
const GAITS = {
  horse: [
    { name: 'idle', seconds: 3, leg: 0, fold: 0, neck: 5, tail: 7, bob: .006 },
    { name: 'walk', seconds: 1.15, phase: { front_l: 0, back_r: .25, front_r: .5, back_l: .75 }, leg: 19, fold: 38, neck: 4, tail: 5, bob: .018 },
    { name: 'gallop', seconds: .5, phase: { back_l: 0, back_r: .1, front_l: .48, front_r: .6 }, leg: 44, fold: 78, neck: 10, tail: 14, pitch: 6, bob: .10 },
  ],
  elephant: [
    { name: 'idle', seconds: 4, leg: 0, fold: 0, neck: 2, tail: 8, bob: .008, ears: 14, trunk: 7 },
    { name: 'walk', seconds: 1.9, phase: { front_l: .1, back_l: 0, front_r: .6, back_r: .5 }, leg: 15, fold: 22, neck: 3, tail: 8, bob: .035, ears: 10, trunk: 9 },
    { name: 'gallop', seconds: .95, phase: { front_l: .1, back_l: 0, front_r: .6, back_r: .5 }, leg: 27, fold: 40, neck: 5, tail: 14, bob: .08, ears: 24, trunk: 16, pitch: 2 },
  ],
};
GAITS.unicorn = GAITS.horse;
function clips(body) {
  const out = [], names = body.bones.map(b => b.name), at0 = body.bones[0].at, d = Math.PI * 2;
  for (const g of GAITS[body.name] || []) {
    const n = Math.max(12, Math.round(g.seconds * 16)), times = [], turns = Object.fromEntries(names.map(q => [q, []])), move = [];
    for (let i = 0; i <= n; i++) {
      const u = i / n; times.push(u * g.seconds);
      for (const q of names) {
        let x = 0, y = 0, z = 0; const leg = q.replace('shin_', ''), ph = (u + (g.phase?.[leg] || 0)) * d;
        if (/^(front|back)_/.test(q)) x = -g.leg * Math.sin(ph);
        if (/^shin_/.test(q)) x = g.fold * Math.max(0, Math.cos(ph)) * (q.includes('front') ? 1 : 1);
        if (q === 'body') x = (g.pitch || 0) * Math.sin(u * d);
        if (q === 'neck') x = g.neck * Math.sin(u * d + 2);
        if (q === 'head') x = -g.neck * .5 * Math.sin(u * d + 2);
        if (q === 'tail') { x = g.name === 'gallop' ? 34 : 6; z = g.tail * Math.sin(u * d); }
        if (q === 'ear_l') y = -(g.ears || 0) * (.5 + .5 * Math.sin(u * d));
        if (q === 'ear_r') y = (g.ears || 0) * (.5 + .5 * Math.sin(u * d));
        if (/^trunk/.test(q)) { x = -(g.trunk || 0) * .5 * (1 + Math.sin(u * d - (q === 'trunk_tip' ? 1.4 : q === 'trunk_mid' ? .7 : 0))); z = (g.trunk || 0) * .4 * Math.sin(u * d); }
        turns[q].push(quaternion(euler(x, y, z)));
      }
      move.push([at0[0], at0[1] + g.bob * Math.sin(u * d * (g.name === 'walk' ? 2 : 1)), at0[2]]);
    }
    out.push({ name: g.name, times, turns, moves: { body: move } });
  }
  return out;
}

export function beast(simplifier, body, file) {
  const paints = Object.fromEntries(body.paints.map(p => [p.name, hex(p.colour)])), names = body.bones.map(b => b.name), still = names.length === 1;
  const cones = body.cones.map(c => { const d = c.b.map((v, i) => v - c.a[i]); return { ...c, d, l2: Math.max(1e-9, d[0] ** 2 + d[1] ** 2 + d[2] ** 2) }; });
  const step = { horse: .024, unicorn: .024, elephant: .036, rock: .09 }[body.name] || .11, s = skinOf(cones, step), n = s.pos.length / 3;
  const mesh = { pos: new Float32Array(s.pos), nrm: new Float32Array(n * 3), col: new Float32Array(n * 3), joints: [], weights: [], index: s.tri }, top = Math.max(...s.pos.filter((_, i) => i % 3 === 1));
  for (let v = 0; v < n; v++) {
    const p = s.pos.slice(v * 3, v * 3 + 3), near = s.at(p, .2), e = step * .6, val = q => s.field(q, near)[0], g = [0, 1, 2].map(k => { const a = [...p], b = [...p]; a[k] += e; b[k] -= e; return val(a) - val(b); }), l = Math.hypot(...g) || 1;
    mesh.nrm.set(g.map(q => q / l), v * 3);
    const out = p.map((q, k) => q + g[k] / l * (still ? .5 : .16)), open = Math.min(1, Math.max(0, .45 + val(out) / (still ? .5 : .16) * .55)), low = still ? .78 + .22 * p[1] / top : 1;
    mesh.col.set(paints[s.field(p, near)[1]].map(q => q * (.6 + .4 * open) * low), v * 3);
    const by = {}; for (const c of near) { const d = toCone(p, c); by[c.bone] = Math.min(by[c.bone] ?? 9, d); }
    const [a, b] = Object.entries(by).sort((x, y) => x[1] - y[1]), w = b ? Math.min(1, .5 + (b[1] - a[1]) / (body.name === 'elephant' ? .34 : .16)) : 1;
    mesh.joints.push(names.indexOf(a[0]), b ? names.indexOf(b[0]) : 0, 0, 0); mesh.weights.push(w, 1 - w, 0, 0);
  }
  const small = thin(simplifier, mesh, body.triangles, still ? .2 : .02);
  if (still) return writeGlb(file, body.name, small);
  const place = Object.fromEntries(body.bones.map(b => [b.name, b.at]));
  return writeGlb(file, body.name, small, body.bones.map(b => ({ name: b.name, parent: b.parent, at: b.at.map((v, i) => v - (place[b.parent]?.[i] || 0)) })), clips(body));
}
