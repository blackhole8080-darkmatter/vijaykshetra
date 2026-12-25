// Vijaykshetra: builds everything the valley is made of, from the Kosika programs in this folder.
//
//   KOSIKA=<the kosika repository> KOSIKA_NATIVE=<its engine> node kosika/build.mjs [people] [beasts] [land]
//
// Needs Node 20+, the kosika repository beside this one (for its character sculptor) and
// `npm install` in this folder (meshoptimizer, which thins the meshes). The results are committed in
// desktop/valley/art, so nobody needs this just to play.
import { execFileSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { MeshoptSimplifier } from 'meshoptimizer';
import { PEOPLE, loadKosika, person } from './figures.mjs';
import { beast } from './sculpt.mjs';
import { writeLand } from './land.mjs';

const here = dirname(fileURLToPath(import.meta.url)), kosika = process.env.KOSIKA || join(here, '../../kosika'), engine = process.env.KOSIKA_NATIVE || 'kosika-native';
const out = join(here, '../desktop/valley/art'), parts = process.argv.slice(2), want = p => !parts.length || parts.includes(p);
const run = file => JSON.parse(execFileSync(engine, ['run', join(here, file), '--json'], { encoding: 'utf8', maxBuffer: 1 << 28, cwd: process.env.TMPDIR || '/tmp', stdio: ['ignore', 'pipe', 'ignore'] }));
mkdirSync(out, { recursive: true });
await MeshoptSimplifier.ready; MeshoptSimplifier.useExperimentalFeatures = true;
const say = (name, r) => console.log(`${name}: ${r.triangles} triangles, ${Math.round(r.bytes / 1024)} KB`);

if (want('land')) {
  const plan = run('valley.kos');
  if (plan.problems.length) { console.error('Kosika found problems in the plan:\n  ' + plan.problems.join('\n  ')); process.exit(1); }
  console.log('land:', JSON.stringify(writeLand(plan, out)));
}
if (want('beasts')) for (const b of run('beasts.kos').bodies) say(b.name, beast(MeshoptSimplifier, b, join(out, b.name + '.glb')));
if (want('people')) { const window = loadKosika(kosika), moves = run('moves.kos'); for (const p of PEOPLE) say(p.name, person(window, MeshoptSimplifier, moves, p, join(out, p.name + '.glb'))); }
