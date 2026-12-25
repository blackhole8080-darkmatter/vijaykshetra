// Writes a .glb (the open 3D file Godot reads) from plain arrays. Only what the game needs:
// one mesh with a colour on every vertex, an optional skeleton, and its animations.
import { writeFileSync } from 'node:fs';

const FLOAT = 5126, U32 = 5125, U16 = 5123, U8 = 5121;

// mesh: {pos, nrm, col, index, joints?, weights?}; bones: [{name, parent, at, turn}] (parents first);
// clips: [{name, times, turns: {bone: [quaternions]}, moves: {bone: [positions]}}]
export function writeGlb(file, name, mesh, bones = null, clips = []) {
  const chunks = [], views = [], accessors = [];
  let size = 0;
  const add = (array, type, componentType, bounds, target) => {
    const bytes = Buffer.from(array.buffer, array.byteOffset, array.byteLength);
    const pad = (4 - (bytes.length % 4)) % 4;
    const view = { buffer: 0, byteOffset: size, byteLength: bytes.length };
    if (target) view.target = target;
    views.push(view);
    chunks.push(bytes, Buffer.alloc(pad));
    size += bytes.length + pad;
    const width = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 }[type];
    const acc = { bufferView: views.length - 1, componentType, count: array.length / width, type };
    if (componentType === U8 && type === 'VEC4' && bounds === 'colour') acc.normalized = true;
    if (bounds === true) {
      acc.min = Array(width).fill(Infinity); acc.max = Array(width).fill(-Infinity);
      for (let i = 0; i < array.length; i++) { const k = i % width; acc.min[k] = Math.min(acc.min[k], array[i]); acc.max[k] = Math.max(acc.max[k], array[i]); }
    }
    accessors.push(acc);
    return accessors.length - 1;
  };
  const n = mesh.pos.length / 3, colour = new Uint8Array(n * 4);
  for (let i = 0; i < n; i++) { for (let k = 0; k < 3; k++) colour[i * 4 + k] = Math.round(255 * Math.min(1, Math.max(0, mesh.col[i * 3 + k]))); colour[i * 4 + 3] = 255; }
  const attributes = {
    POSITION: add(new Float32Array(mesh.pos), 'VEC3', FLOAT, true, 34962),
    NORMAL: add(new Float32Array(mesh.nrm), 'VEC3', FLOAT, false, 34962),
    COLOR_0: add(colour, 'VEC4', U8, 'colour', 34962),
  };
  if (bones) {
    attributes.JOINTS_0 = add(new Uint8Array(mesh.joints), 'VEC4', U8, false, 34962);
    attributes.WEIGHTS_0 = add(new Float32Array(mesh.weights), 'VEC4', FLOAT, false, 34962);
  }
  const big = n > 65535, indices = add(big ? new Uint32Array(mesh.index) : new Uint16Array(mesh.index), 'SCALAR', big ? U32 : U16, false, 34963);
  const gltf = {
    asset: { version: '2.0', generator: 'Vijaykshetra, from Kosika' }, scene: 0, scenes: [{ nodes: [0] }], nodes: [],
    meshes: [{ name, primitives: [{ attributes, indices, material: 0 }] }],
    materials: [{ name: 'painted', pbrMetallicRoughness: { metallicFactor: 0, roughnessFactor: 1 } }],
  };
  if (!bones) gltf.nodes.push({ name, mesh: 0 });
  else {
    const at = new Map(bones.map((b, i) => [b.name, i + 2]));
    gltf.nodes.push({ name, children: [1, 2] }, { name: 'Body', mesh: 0, skin: 0 });
    for (const b of bones) {
      const node = { name: b.name, translation: b.at };
      if (b.turn) node.rotation = b.turn;
      const kids = bones.filter(c => c.parent === b.name).map(c => at.get(c.name));
      if (kids.length) node.children = kids;
      gltf.nodes.push(node);
    }
    // inverse bind matrices: the game's rest pose is the one the mesh was cut in
    const world = {}, inv = new Float32Array(bones.length * 16);
    bones.forEach((b, i) => {
      const local = { r: matrix(b.turn || [0, 0, 0, 1]), t: b.at }, up = world[b.parent];
      const w = world[b.name] = up ? { r: times(up.r, local.r), t: apply(up, local.t) } : local, r = w.r, t = w.t;
      const back = [-(r[0] * t[0] + r[3] * t[1] + r[6] * t[2]), -(r[1] * t[0] + r[4] * t[1] + r[7] * t[2]), -(r[2] * t[0] + r[5] * t[1] + r[8] * t[2])];
      inv.set([r[0], r[1], r[2], 0, r[3], r[4], r[5], 0, r[6], r[7], r[8], 0, ...back, 1], i * 16);
    });
    gltf.skins = [{ joints: bones.map(b => at.get(b.name)), skeleton: 2, inverseBindMatrices: add(inv, 'MAT4', FLOAT) }];
    if (clips.length) gltf.animations = clips.map(c => {
      const input = add(new Float32Array(c.times), 'SCALAR', FLOAT, true), channels = [], samplers = [];
      const put = (bone, path, data, type) => { samplers.push({ input, output: add(new Float32Array(data), type, FLOAT), interpolation: 'LINEAR' }); channels.push({ sampler: samplers.length - 1, target: { node: at.get(bone), path } }); };
      for (const [bone, q] of Object.entries(c.turns)) put(bone, 'rotation', q.flat(), 'VEC4');
      for (const [bone, p] of Object.entries(c.moves || {})) put(bone, 'translation', p.flat(), 'VEC3');
      return { name: c.name, channels, samplers };
    });
  }
  gltf.bufferViews = views; gltf.accessors = accessors; gltf.buffers = [{ byteLength: size }];
  let json = Buffer.from(JSON.stringify(gltf)); json = Buffer.concat([json, Buffer.alloc((4 - (json.length % 4)) % 4, 0x20)]);
  const head = Buffer.alloc(12), jh = Buffer.alloc(8), bh = Buffer.alloc(8);
  head.writeUInt32LE(0x46546c67, 0); head.writeUInt32LE(2, 4); head.writeUInt32LE(28 + json.length + size, 8);
  jh.writeUInt32LE(json.length, 0); jh.writeUInt32LE(0x4e4f534a, 4); bh.writeUInt32LE(size, 0); bh.writeUInt32LE(0x004e4942, 4);
  writeFileSync(file, Buffer.concat([head, jh, json, bh, ...chunks]));
  return { bytes: 28 + json.length + size, triangles: mesh.index.length / 3, vertices: n };
}

// ---- small matrix helpers (3x3 rows and a place, the form Kosika Software uses)
export const times = (a, b) => { const o = []; for (let i = 0; i < 3; i++) for (let j = 0; j < 3; j++) o.push(a[i * 3] * b[j] + a[i * 3 + 1] * b[3 + j] + a[i * 3 + 2] * b[6 + j]); return o; };
export const apply = (m, p) => [0, 1, 2].map(i => m.r[i * 3] * p[0] + m.r[i * 3 + 1] * p[1] + m.r[i * 3 + 2] * p[2] + m.t[i]);
export const flip = r => [r[0], r[3], r[6], r[1], r[4], r[7], r[2], r[5], r[8]];
export function euler(x, y, z) { // degrees, turned about x, then y, then z
  const d = Math.PI / 180, [cx, sx, cy, sy, cz, sz] = [Math.cos(x * d), Math.sin(x * d), Math.cos(y * d), Math.sin(y * d), Math.cos(z * d), Math.sin(z * d)];
  return times([cz, -sz, 0, sz, cz, 0, 0, 0, 1], times([cy, 0, sy, 0, 1, 0, -sy, 0, cy], [1, 0, 0, 0, cx, -sx, 0, sx, cx]));
}
export function quaternion(m) {
  const t = m[0] + m[4] + m[8]; let q;
  if (t > 0) { const s = Math.sqrt(t + 1) * 2; q = [(m[7] - m[5]) / s, (m[2] - m[6]) / s, (m[3] - m[1]) / s, s / 4]; }
  else if (m[0] > m[4] && m[0] > m[8]) { const s = Math.sqrt(1 + m[0] - m[4] - m[8]) * 2; q = [s / 4, (m[1] + m[3]) / s, (m[2] + m[6]) / s, (m[7] - m[5]) / s]; }
  else if (m[4] > m[8]) { const s = Math.sqrt(1 + m[4] - m[0] - m[8]) * 2; q = [(m[1] + m[3]) / s, s / 4, (m[5] + m[7]) / s, (m[2] - m[6]) / s]; }
  else { const s = Math.sqrt(1 + m[8] - m[0] - m[4]) * 2; q = [(m[2] + m[6]) / s, (m[5] + m[7]) / s, s / 4, (m[3] - m[1]) / s]; }
  const l = Math.hypot(...q); return q.map(v => v / l);
}
export function matrix([x, y, z, w]) { return [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]; }
// neighbouring keys take the short way round
export function smoothTurns(list) { for (let i = 1; i < list.length; i++) if (list[i].reduce((s, v, k) => s + v * list[i - 1][k], 0) < 0) list[i] = list[i].map(v => -v); return list; }
