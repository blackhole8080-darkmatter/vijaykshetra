// Vijaykshetra: raises the ground from Kosika's plan of the valley, paints it, plants it, and
// builds each building's mesh. Everything here is worked out once, so the game only has to load it.
import { deflateSync } from 'node:zlib';
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { writeGlb } from './glb.mjs';

const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255);
const mix = (a, b, t) => a + (b - a) * t, mix3 = (a, b, t) => a.map((v, i) => mix(v, b[i], t));
const ease = (a, b, v) => { const t = Math.min(1, Math.max(0, (v - a) / (b - a))); return t * t * (3 - 2 * t); };
const dice = seed => () => { seed = (seed + 0x6d2b79f5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const speck = (x, y) => { let h = Math.imul(x, 374761393) + Math.imul(y, 668265263); h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; };
const noise = (x, y) => { const i = Math.floor(x), j = Math.floor(y), a = ease(0, 1, x - i), b = ease(0, 1, y - j); return mix(mix(speck(i, j), speck(i + 1, j), a), mix(speck(i, j + 1), speck(i + 1, j + 1), a), b); };
const waves = (x, y, n = 4) => { let s = 0, w = .5, t = 0; for (let i = 0; i < n; i++) { s += w * noise(x, y); t += w; x = x * 2 + 17.3; y = y * 2 + 9.1; w /= 2; } return s / t; };
const nearest = (x, z, path) => { let best = [1e9, 0, 0]; for (let i = 1; i < path.length; i++) { const [ax, az] = path[i - 1], [bx, bz] = path[i], dx = bx - ax, dz = bz - az, t = Math.min(1, Math.max(0, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz || 1))), d = Math.hypot(x - ax - dx * t, z - az - dz * t); if (d < best[0]) best = [d, i - 1, t]; } return best; };
// a road or river drawn as a soft curve through its points
function curve(points, each = 8) { const out = []; for (let i = 1; i < points.length; i++) { const p = [points[Math.max(0, i - 2)], points[i - 1], points[i], points[Math.min(points.length - 1, i + 1)]], n = Math.max(1, Math.ceil(Math.hypot(p[2][0] - p[1][0], p[2][1] - p[1][1]) / each)); for (let k = 0; k < n; k++) { const u = k / n; out.push([0, 1].map(q => .5 * (2 * p[1][q] + (p[2][q] - p[0][q]) * u + (2 * p[0][q] - 5 * p[1][q] + 4 * p[2][q] - p[3][q]) * u * u + (3 * p[1][q] - p[0][q] - 3 * p[2][q] + p[3][q]) * u ** 3))); } } out.push(points.at(-1)); return out; }

export function land(plan) {
  const half = plan.size / 2, step = 4, N = plan.size / step + 1, wide = plan.river_width / 2, river = plan.river, spots = plan.places.filter(p => p.kind !== 'crossing');
  const bridge = plan.places.find(p => p.name === 'Bridge'), ford = plan.places.find(p => p.name === 'Ford'), deck = 3.2;
  const wild = (x, z) => {
    const d = nearest(x, z, river)[0], away = ease(20, 260, d), edge = Math.max(Math.abs(x), Math.abs(z)), rim = ease(half - 135, half + 10, edge + 40 * (noise(x / 90 + 5, z / 90) - .5));
    let h = 3.4 + 5 * waves(x / 130, z / 130) + away * 34 * Math.pow(Math.max(0, waves(x / 210 + 3, z / 210 + 8) - .34), 1.35);
    h += rim * (26 + 78 * Math.pow(waves(x / 95 + 40, z / 95 + 11, 5), 1.6));
    for (const p of spots) { const r = Math.hypot(x - p.x, z - p.z); h = mix(p.height, h, ease(p.flat, p.flat * 1.9 + 14, r)); }
    return h;
  };
  // roads: smooth the ground along each, then lay the land to it
  const roads = plan.roads.map(r => {
    const path = curve(r.by, 6), y = path.map(([x, z]) => wild(x, z));
    const pin = path.map(([x, z]) => Math.hypot(x - bridge.x, z - bridge.z) < 24 ? deck : Math.hypot(x - ford.x, z - ford.z) < 15 ? -.35 : spots.some(p => Math.hypot(x - p.x, z - p.z) < p.flat * .9) ? wild(x, z) : null);
    for (let k = 0; k < 60; k++) for (let i = 0; i < y.length; i++) y[i] = pin[i] ?? (y[Math.max(0, i - 1)] + 2 * y[i] + y[Math.min(y.length - 1, i + 1)]) / 4;
    return { path, y };
  });
  const onRoad = (x, z) => { let best = [1e9, 0]; for (const r of roads) { const [d, i, t] = nearest(x, z, r.path); if (d < best[0]) best = [d, mix(r.y[i], r.y[i + 1] ?? r.y[i], t)]; } return best; };
  const height = (x, z) => {
    let h = wild(x, z); const [d, y] = onRoad(x, z); h = mix(y, h, ease(5, 17, d));
    const r = nearest(x, z, river)[0], f = Math.hypot(x - ford.x, z - ford.z), bed = mix(-.42, -2.7 * (1 - .5 * (r / wide) ** 2), ease(7, 20, f));
    return r < wide ? bed : mix(mix(-.42, -1.35, ease(7, 20, f)), h, ease(wide, wide + 7, r));
  };
  const H = new Float32Array(N * N); for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) H[j * N + i] = height(-half + i * step, -half + j * step);
  const at = (x, z) => { const u = Math.min(N - 1.001, Math.max(0, (x + half) / step)), v = Math.min(N - 1.001, Math.max(0, (z + half) / step)), i = Math.floor(u), j = Math.floor(v), a = u - i, b = v - j; return mix(mix(H[j * N + i], H[j * N + i + 1], a), mix(H[(j + 1) * N + i], H[(j + 1) * N + i + 1], a), b); };

  // the ground's colours, in flat patches like brushed gouache
  const P = 1024, px = Buffer.alloc(P * P * 3), green = hex('#8c9a48'), lush = hex('#667f3c'), straw = hex('#d3ad5f'), sand = hex('#dcb983'), track = hex('#c99a6b'), stone = hex('#a5775a'), high = hex('#8b6a63'), snow = hex('#efe9ea'), mud = hex('#7a6a4c'), yard = hex('#d2a577');
  const step3 = v => Math.floor(v * 4) / 4;
  for (let j = 0; j < P; j++) for (let i = 0; i < P; i++) {
    const x = -half + (i + .5) * plan.size / P, z = -half + (j + .5) * plan.size / P, h = at(x, z), slope = Math.hypot(at(x + 3, z) - at(x - 3, z), at(x, z + 3) - at(x, z - 3)) / 6, r = nearest(x, z, river)[0], n = waves(x / 46, z / 46), m = waves(x / 9 + 50, z / 9);
    let c = mix3(straw, green, step3(ease(.36, .62, n + .10 * (m - .5) + .16 * ease(160, 30, r))));
    c = mix3(c, lush, .8 * step3(ease(.56, .74, n * .7 + m * .3 + .12 * ease(110, 20, r))));
    c = mix3(c, stone, step3(ease(.42, .72, slope + .25 * (m - .5)))); c = mix3(c, high, .7 * step3(ease(40, 66, h + 10 * m))); c = mix3(c, snow, step3(ease(72, 86, h + 18 * (m - .5))));
    c = mix3(c, sand, ease(wide + 9 + 6 * m, wide + 2, r)); c = mix3(c, mud, ease(.2, -1.2, h));
    for (const p of spots) { const q = Math.hypot(x - p.x, z - p.z); if (q < p.flat + 12) c = mix3(c, yard, .85 * ease(p.flat + 8, p.flat - 14, q + 9 * (m - .5)) * (p.kind === 'temple' ? .5 : 1)); }
    const [d] = onRoad(x, z); c = mix3(c, track, ease(4.6 + 1.6 * m, 2.6, d)); c = mix3(c, mix3(track, [1, .93, .8], .3), .5 * ease(1.1, .5, Math.abs(d - 1.2)));
    const g = .93 + .14 * step3(m); for (let k = 0; k < 3; k++) px[(j * P + i) * 3 + k] = Math.min(255, Math.max(0, 255 * c[k] * g));
  }
  // trees and rocks: off the roads, out of the water, not in anybody's yard, not on a cliff
  const roll = dice(1947), trees = {};
  for (const g of plan.groves) for (let n = 0, tries = 0; n < g.n && tries < g.n * 12; tries++) {
    const a = roll() * Math.PI * 2, d = Math.sqrt(roll()) * g.r, x = g.x + d * Math.cos(a), z = g.z + d * Math.sin(a);
    if (Math.max(Math.abs(x), Math.abs(z)) > half - 30 || nearest(x, z, river)[0] < wide + 6 || onRoad(x, z)[0] < 7 || spots.some(p => Math.hypot(x - p.x, z - p.z) < p.flat + 6)) continue;
    if (Math.hypot(at(x + 3, z) - at(x - 3, z), at(x, z + 3) - at(x, z - 3)) / 6 > (g.tree === 'rock' ? .8 : .42)) continue;
    const s = g.tree === 'rock' ? .5 + 2 * roll() ** 2 : .95 + .75 * roll(), list = trees[g.tree] ||= [];
    if (list.some(t => Math.hypot(t[0] - x, t[2] - z) < (g.tree === 'rock' ? 3 : 5))) continue;
    list.push([x, at(x, z) - .12 * s, z, s, roll() * 360].map(v => +v.toFixed(2))); n++;
  }
  return { H, N, step, at, px, P, trees, roads, deck };
}

function png(file, width, height, rgb) {
  const table = Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; }), crc = b => { let c = ~0; for (const v of b) c = table[(c ^ v) & 255] ^ (c >>> 8); return ~c >>> 0; };
  const part = (type, data) => { const b = Buffer.concat([Buffer.from(type), data]), o = Buffer.alloc(8 + b.length); o.writeUInt32BE(data.length, 0); b.copy(o, 4); o.writeUInt32BE(crc(b), 4 + b.length); return o; };
  const raw = Buffer.alloc((width * 3 + 1) * height); for (let y = 0; y < height; y++) rgb.copy(raw, y * (width * 3 + 1) + 1, y * width * 3, (y + 1) * width * 3);
  const head = Buffer.alloc(13); head.writeUInt32BE(width, 0); head.writeUInt32BE(height, 4); head.set([8, 2, 0, 0, 0], 8);
  writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), part('IHDR', head), part('IDAT', deflateSync(raw)), part('IEND', Buffer.alloc(0))]));
}

// one building: its pieces as flat-shaded faces in one mesh, darker toward the foot
export function building(thing, colours) {
  const m = { pos: [], nrm: [], col: [], index: [] };
  const face = (pts, col) => { const [a, b, c] = pts, u = b.map((v, i) => v - a[i]), w = c.map((v, i) => v - a[i]); let n = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]]; const l = Math.hypot(...n); if (l < 1e-9) return; n = n.map(v => v / l); const s = m.pos.length / 3; pts.forEach(p => { m.pos.push(...p); m.nrm.push(...n); const k = thing.solids.length ? .80 + .20 * ease(-.5, 3.2, p[1]) : 1; m.col.push(...col.map(v => v * k)); }); for (let i = 2; i < pts.length; i++) m.index.push(s, s + i - 1, s + i); };
  for (const p of thing.pieces) {
    const [w, h, d] = p.size, col = colours[p.paint], t = p.turn * Math.PI / 180, c = Math.cos(t), s = Math.sin(t), put = ([x, y, z]) => [p.at[0] + x * c + z * s, p.at[1] + y, p.at[2] - x * s + z * c], f = (...q) => face(q.map(put), col);
    if (p.shape === 'box') { const [a, b] = [w / 2, d / 2]; f([-a, h, b], [a, h, b], [a, h, -b], [-a, h, -b]); f([-a, 0, b], [a, 0, b], [a, h, b], [-a, h, b]); f([a, 0, -b], [-a, 0, -b], [-a, h, -b], [a, h, -b]); f([a, 0, b], [a, 0, -b], [a, h, -b], [a, h, b]); f([-a, 0, -b], [-a, 0, b], [-a, h, b], [-a, h, -b]); if (p.at[1] > .5) f([-a, 0, -b], [a, 0, -b], [a, 0, b], [-a, 0, b]); }
    else if (p.shape === 'roof') { const [a, b] = [w / 2, d / 2], r = a * .82; f([-a, 0, b], [a, 0, b], [r, h, 0], [-r, h, 0]); f([a, 0, -b], [-a, 0, -b], [-r, h, 0], [r, h, 0]); f([a, 0, b], [a, 0, -b], [r, h, 0]); f([-a, 0, -b], [-a, 0, b], [-r, h, 0]); f([-a, 0, -b], [a, 0, -b], [a, 0, b], [-a, 0, b]); }
    else { // posts and domes are rings, one above the other
      const n = Math.max(w, d) > 1.4 ? 14 : Math.max(w, d) > .3 ? 8 : 5, rings = p.shape === 'post' ? [[w, 0], [d, h]] : [0, .25, .5, .72, .9, 1].map(u => [w * Math.cos(u * Math.PI / 2) * (1 + .12 * Math.sin(u * Math.PI)), h * Math.sin(u * Math.PI / 2)]);
      const at = (i, [r, y]) => [r * Math.sin(i / n * Math.PI * 2), y, r * Math.cos(i / n * Math.PI * 2)];
      for (let k = 1; k < rings.length; k++) for (let i = 0; i < n; i++) { const q = [at(i, rings[k - 1]), at(i + 1, rings[k - 1]), at(i + 1, rings[k]), at(i, rings[k])]; rings[k][0] < .02 ? f(q[0], q[1], q[2]) : f(...q); }
      if (rings.at(-1)[0] > .05) f(...Array.from({ length: n }, (_, i) => at(i, rings.at(-1))));
    }
  }
  return m;
}

export function writeLand(plan, out) {
  const L = land(plan), bytes = new Uint16Array(L.H.length); L.H.forEach((h, i) => { bytes[i] = Math.round((h + 10) * 400); });
  if (Math.max(...L.H) > 150) throw new Error('the mountains are too high for the height file');
  writeFileSync(join(out, 'land.bin'), Buffer.from(bytes.buffer)); png(join(out, 'land.png'), L.P, L.P, L.px);
  const colours = Object.fromEntries(plan.colours.map(c => [c.name, hex(c.colour)])), solids = [], shapes = Object.fromEntries(plan.things.map(t => [t.name, t]));
  for (const t of plan.things) writeGlb(join(out, t.name + '.glb'), t.name, building(t, colours));
  const top = Object.fromEntries(plan.things.map(t => [t.name, Math.max(...t.pieces.map(p => p.at[1] + p.size[1]))]));
  const items = plan.items.map(i => {
    const y = i.thing === 'bridge' ? L.deck : L.at(i.x, i.z), a = i.turn * Math.PI / 180, c = Math.cos(a), s = Math.sin(a);
    for (const q of shapes[i.thing].solids) solids.push([i.x + q.x * c + q.z * s, i.z - q.x * s + q.z * c, q.hx, q.hz, i.turn, y + top[i.thing]].map(v => +v.toFixed(2)));
    return { ...i, x: +i.x.toFixed(2), y: +y.toFixed(2), z: +i.z.toFixed(2) };
  });
  const world = { size: plan.size, step: L.step, side: L.N, river: curve(plan.river, 14), river_width: plan.river_width, deck: L.deck, places: plan.places.map(p => ({ ...p, y: +L.at(p.x, p.z).toFixed(2) })), roads: L.roads.map(r => r.path.map(p => p.map(v => +v.toFixed(1)))), herds: plan.herds, bands: plan.bands, rings: plan.rings, builds: plan.builds.map(b => ({ ...b, top: +top[b.thing].toFixed(2), solids: shapes[b.thing].solids })), items, trees: L.trees, solids };
  writeFileSync(join(out, 'world.json'), JSON.stringify(world));
  return { heights: [Math.min(...L.H), Math.max(...L.H)], solids: solids.length, trees: Object.fromEntries(Object.entries(L.trees).map(([k, v]) => [k, v.length])) };
}
