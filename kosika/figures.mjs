// Vijaykshetra: Kosika's film characters, cut down for a game.
//
// The people are the same sculpts Kosika Software films with (software/sculpt.js and figure.js in the
// kosika repository), described in the character kit's words. Here each is meshed once, given a
// closed hand and a drawn face, thinned to a few thousand triangles, and written with the clips from
// moves.kos as one .glb.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import vm from 'node:vm';
import { writeGlb, euler, quaternion, times, apply, flip, smoothTurns } from './glb.mjs';

const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255);
const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t);

export const PEOPLE = [
  { name: 'hero', triangles: 11000, words: 'strong warrior, long hair, short beard, headband, necklace, armbands, brown skin, red cloth, film',
    colours: { cloth: '#b3262b', legs: '#e9dcc0', metal: '#e9b443', hair: '#22161c', shoes: '#4a2b22' }, face: { smile: 0.05, brow: -0.25 } },
  { name: 'guard', triangles: 4200, words: 'strong man, turban, thick moustache, brown skin, indigo coat, film',
    colours: { cloth: '#d9762b', coat: '#2f4a86', shirt: '#e6d9bd', legs: '#d8c8a4', metal: '#d8a640', shoes: '#4a3024' }, face: { smile: 0, brow: -0.15 } },
  { name: 'gunner', triangles: 4200, words: 'lean man, turban, short beard, wheat skin, green coat, film',
    colours: { cloth: '#e6d9bd', coat: '#3f6b47', shirt: '#e6d9bd', legs: '#c9b58c', metal: '#d8a640', shoes: '#4a3024' }, face: { smile: 0, brow: -0.1 } },
  { name: 'raider', triangles: 4200, words: 'broad warrior, topknot, full beard, dark skin, black cloth, film',
    colours: { cloth: '#3a2147', legs: '#2b2233', metal: '#aeb4c6', hair: '#120d14', shoes: '#1c1620' }, face: { smile: -0.4, brow: -0.8 } },
  { name: 'raider_gunner', triangles: 4200, words: 'lean man, short hair, stubble, brown skin, black coat, film',
    colours: { cloth: '#7c1f3c', coat: '#3a2147', shirt: '#8d7f97', legs: '#2b2233', metal: '#aeb4c6', hair: '#120d14', shoes: '#1c1620' }, face: { smile: -0.3, brow: -0.7 } },
  { name: 'chief', triangles: 7000, words: 'giant warrior, long hair, full beard, handlebar moustache, crown, armbands, necklace, dark skin, stern, film', scale: 1.22,
    colours: { cloth: '#5a1f8c', legs: '#241a33', metal: '#c9d3ea', hair: '#e2e2ee', shoes: '#1c1620' }, face: { smile: -0.5, brow: -1 } },
];
const BASE = { skin: '#c98d62', cloth: '#b3262b', legs: '#e9dcc0', metal: '#e9b443', hair: '#22161c', coat: '#2f4a86', shirt: '#e6d9bd', shoes: '#4a3024' };
const SKIN = { fair: '#eebf95', wheat: '#d29b6c', brown: '#b4774e', dark: '#8b5a3c', deep: '#6b4430' };

export function loadKosika(root) {
  const window = {}, context = vm.createContext({ window, console, Math, Float32Array, Float64Array, Uint16Array, Uint32Array, Int32Array, performance });
  for (const f of ['painted.js', 'figure.js', 'sculpt.js']) vm.runInContext(readFileSync(join(root, 'software', f), 'utf8'), context, { filename: f });
  return window;
}

// the same curve the Kosika viewport draws between keys: flat where the motion turns or holds
function sample(keys, t) {
  if (t <= keys[0].t) return keys[0].v;
  if (t >= keys.at(-1).t) return keys.at(-1).v;
  let i = 1; while (keys[i].t < t) i++;
  const a = keys[i - 1], b = keys[i], span = b.t - a.t || 1, u = (t - a.t) / span, here = (b.v - a.v) / span;
  const slope = (p, q, r) => { if (!p || !r) return here; const m = (q.v - p.v) / (q.t - p.t || 1), n = (r.v - q.v) / (r.t - q.t || 1); return m * n <= 0 ? 0 : (r.v - p.v) / (r.t - p.t || 1); };
  const m1 = slope(keys[i - 2], a, b) * span, m2 = slope(a, b, keys[i + 1]) * span, u2 = u * u, u3 = u2 * u;
  return (2 * u3 - 3 * u2 + 1) * a.v + (u3 - 2 * u2 + u) * m1 + (3 * u2 - 2 * u3) * b.v + (u3 - u2) * m2;
}

export function clipsFor(moves, fps = 20) {
  return moves.clips.map(c => {
    const n = Math.max(2, Math.round(c.seconds * fps)), at = {}, times_ = [];
    for (const t of c.tracks) at[t.part + '.' + t.axis] = t.keys;
    const turns = Object.fromEntries(moves.parts.map(p => [p.name, []])), root = [];
    const v = (part, axis, t, d) => at[part + '.' + axis] ? sample(at[part + '.' + axis], t) : d;
    for (let i = 0; i <= n; i++) {
      const t = c.seconds * i / n; times_.push(t);
      for (const p of moves.parts) turns[p.name].push(quaternion(euler(v(p.name, 'x', t, 0), v(p.name, 'y', t, 0), v(p.name, 'z', t, 0))));
      root.push([v('root', 'px', t, 0), v('root', 'py', t, 0.95), v('root', 'pz', t, 0)]);
    }
    for (const q of Object.values(turns)) smoothTurns(q);
    return { name: c.name, times: times_, turns, moves: { root } };
  });
}

// thins one skinned mesh; vertices keep their colours and joints
export function thin(simplifier, mesh, triangles, error = 0.02) {
  const attrs = new Float32Array(mesh.pos.length * 2), n = mesh.pos.length / 3;
  for (let i = 0; i < n; i++) { attrs.set(mesh.nrm.subarray(i * 3, i * 3 + 3), i * 6); attrs.set(mesh.col.subarray(i * 3, i * 3 + 3), i * 6 + 3); }
  const [index] = simplifier.simplifyWithAttributes(new Uint32Array(mesh.index), mesh.pos, 3, attrs, 6, [.3, .3, .3, .6, .6, .6], null, Math.floor(triangles) * 3, error, []);
  const map = new Int32Array(n).fill(-1), out = { pos: [], nrm: [], col: [], index: [], joints: [], weights: [] };
  for (const v of index) {
    if (map[v] < 0) { map[v] = out.pos.length / 3; for (const k of ['pos', 'nrm', 'col']) out[k].push(...mesh[k].subarray(v * 3, v * 3 + 3)); for (const k of ['joints', 'weights']) if (mesh[k]) out[k].push(...mesh[k].slice(v * 4, v * 4 + 4)); }
    out.index.push(map[v]);
  }
  return out;
}

export function person(window, simplifier, moves, who, file) {
  const S = window.KosikaSculpt, F = window.KosikaFigure, war = /\bwarrior\b/.test(who.words);
  const body = S.build(moves.parts, { costume: war ? 'warrior' : 'jacket', step: 0.0085, look: who.words });
  const c = Object.fromEntries(Object.entries({ ...BASE, ...who.colours }).map(([k, v]) => [k, hex(v)]));
  const tone = Object.keys(SKIN).find(k => who.words.includes(k + ' skin')); if (tone) c.skin = hex(SKIN[tone]);
  const paint = [null, c.skin, c.cloth, c.legs, c.metal, c.hair, c.coat, c.shirt, c.shoes, c.metal, c.metal];
  const names = moves.parts.map(p => p.name), n = body.verts, rest = body.restPose;
  // close the hands: the sculpt is cut with its fingers spread, the game holds things
  const shut = F.hands({ ...rest }, { l: [0.75, 0], r: [1, 0] });
  const move = {}; for (const b of body.parts) if (/^f[lr]\d/.test(b)) { const r = times(shut[b].r, flip(rest[b].r)); move[b] = { r, t: apply({ r, t: shut[b].t }, rest[b].t.map(v => -v)) }; }
  const pos = new Float32Array(body.pos), nrm = new Float32Array(body.nrm), col = new Float32Array(n * 3), joints = [], weights = [];
  for (let v = 0; v < n; v++) {
    const a = body.parts[body.bone[v * 2]], b = body.parts[body.bone[v * 2 + 1]], w = body.wgt[v], own = q => /^f[lr]\d/.test(q) ? (q[1] === 'l' ? 'fore_l' : 'fore_r') : q;
    if (move[a] || move[b]) {
      const p = [...pos.subarray(v * 3, v * 3 + 3)], d = [...nrm.subarray(v * 3, v * 3 + 3)], go = m => m ? apply(m, p) : p, turn = m => m ? apply({ r: m.r, t: [0, 0, 0] }, d) : d;
      pos.set(mix(go(move[b]), go(move[a]), w), v * 3); nrm.set(mix(turn(move[b]), turn(move[a]), w), v * 3);
    }
    joints.push(names.indexOf(own(a)), names.indexOf(own(b)), 0, 0); weights.push(w, 1 - w, 0, 0);
    const shade = 0.62 + 0.38 * body.ao[v]; col.set(paint[body.mat[v]].map(q => q * shade), v * 3);
  }
  const mesh = thin(simplifier, { pos, nrm, col, joints, weights, index: body.index }, who.triangles);
  // the face Kosika draws, pressed onto the sculpt
  const head = rest.head, h = names.indexOf('head'), ink = [.09, .05, .07], eyes = { white: [.96, .94, .9], iris: [.30, .16, .08], pupil: [.05, .03, .04] };
  const f = F.face({ blink: 0, open: 0, wide: 0, ...who.face, look: body.look, ...eyes, ink, hair: c.hair, skin: c.skin, dark: c.skin.map(v => v * .7), gaze: [0, 0], skew: 0, lit: 1 });
  const on = (p, dz) => apply(head, [p[0], p[1], body.faceZ(p[0], p[1]) + dz]), out = apply({ r: head.r, t: [0, 0, 0] }, [0, 0, 1]);
  const vert = (p, q) => { mesh.pos.push(...p); mesh.nrm.push(...out); mesh.col.push(...q); mesh.joints.push(h, h, 0, 0); mesh.weights.push(1, 0, 0, 0); return mesh.pos.length / 3 - 1; };
  const face4 = (a, b, d, e) => { const [p, q, r] = [a, b, d].map(i => mesh.pos.slice(i * 3, i * 3 + 3)), u = q.map((v, i) => v - p[i]), w = r.map((v, i) => v - p[i]); const z = u[0] * w[1] - u[1] * w[0]; mesh.index.push(...(z > 0 ? [a, b, d, a, d, e] : [a, d, b, a, e, d])); };
  for (const s of f.strips) { const A = s.a.map(p => vert(on(p, s.dz + .0012), s.col)), B = s.b.map(p => vert(on(p, s.dz + .0012), s.col)); for (let i = 1; i < A.length; i++) face4(A[i - 1], A[i], B[i], B[i - 1]); }
  for (const l of f.lines) for (let i = 1; i < l.pts.length; i++) { const [a, b] = [l.pts[i - 1], l.pts[i]], d = [b[0] - a[0], b[1] - a[1]], s = l.w * .00042 / (Math.hypot(...d) || 1), k = [-d[1] * s, d[0] * s];
    face4(...[[a[0] + k[0], a[1] + k[1]], [b[0] + k[0], b[1] + k[1]], [b[0] - k[0], b[1] - k[1]], [a[0] - k[0], a[1] - k[1]]].map(p => vert(on(p, .0034), ink))); }
  const local = p => p.parent ? { r: times(flip(rest[p.parent].r), rest[p.name].r) } : rest[p.name];
  const bones = moves.parts.map(p => ({ name: p.name, parent: p.parent, at: p.joint, turn: quaternion(local(p).r) }));
  return writeGlb(file, who.name, mesh, bones, clipsFor(moves));
}
