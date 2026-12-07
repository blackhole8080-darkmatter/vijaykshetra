"use strict";

const SIZE = 11;
const KEEP = [4, 5];
const ENTRIES = [[10, 3], [10, 7]];
const BUILDINGS = {
  farm: { label: "Farm", wood: 12, stone: 0, color: "#b49a54", hp: 3 },
  well: { label: "Well", wood: 0, stone: 12, color: "#70a9af", hp: 4 },
  lumber: { label: "Wood yard", wood: 8, stone: 0, color: "#927451", hp: 3 },
  wall: { label: "Wall", wood: 0, stone: 8, color: "#cdb18a", hp: 12 },
  gate: { label: "Gate", wood: 8, stone: 8, color: "#a98860", hp: 9 },
  tower: { label: "Tower", wood: 10, stone: 12, color: "#e5bd87", hp: 8 },
};

function newGame() {
  const tiles = Array.from({ length: SIZE }, () => Array(SIZE).fill(null));
  tiles[KEEP[1]][KEEP[0]] = { kind: "keep", hp: 24 };
  for (const [x, y, kind] of [[3, 5, "farm"], [3, 6, "well"], [3, 4, "lumber"]]) {
    tiles[y][x] = { kind, hp: BUILDINGS[kind].hp };
  }
  return { tiles, food: 18, water: 18, wood: 48, stone: 62, time: 0, wave: 0, enemies: [], phase: "planning" };
}

function terrain(x, y) {
  if (x === 0 || (x === 1 && (y < 3 || y > 7))) return "river";
  if (x === 10 && ENTRIES.some((entry) => entry[1] === y)) return "entry";
  return "land";
}

function place(game, x, y, kind) {
  const item = BUILDINGS[kind];
  if (!item || game.phase !== "planning" || terrain(x, y) !== "land" || !game.tiles[y] || game.tiles[y][x] !== null) return false;
  if (game.wood < item.wood || game.stone < item.stone) return false;
  game.wood -= item.wood;
  game.stone -= item.stone;
  game.tiles[y][x] = { kind, hp: item.hp };
  return true;
}

function route(game, start) {
  const queue = [{ x: start.x, y: start.y, cost: 0, step: null }];
  const visited = new Set();
  while (queue.length) {
    queue.sort((a, b) => b.cost - a.cost);
    const current = queue.pop();
    const key = current.y * SIZE + current.x;
    if (visited.has(key)) continue;
    visited.add(key);
    if (current.x === KEEP[0] && current.y === KEEP[1]) return current.step;
    for (const [dx, dy] of [[-1, 0], [0, -1], [0, 1], [1, 0]]) {
      const x = current.x + dx;
      const y = current.y + dy;
      if (x < 0 || y < 0 || x >= SIZE || y >= SIZE || terrain(x, y) === "river") continue;
      const tile = game.tiles[y][x];
      const cost = tile && tile.kind !== "keep" ? 1 + tile.hp : 1;
      queue.push({ x, y, cost: current.cost + cost, step: current.step || { x, y } });
    }
  }
  return null;
}

function tick(game) {
  if (game.phase !== "siege") return;
  game.time++;
  if ([1, 15, 29].includes(game.time)) {
    game.wave++;
    for (const [x, y] of ENTRIES) {
      for (let index = 0; index < game.wave; index++) game.enemies.push({ x, y, hp: 3 + game.wave, delay: index * 3 });
    }
  }
  const supplied = game.food > 0 && game.water > 0;
  if (game.time % 3 === 0) {
    const reachable = new Set();
    const queue = [KEEP];
    while (queue.length) {
      const [x, y] = queue.pop();
      const key = y * SIZE + x;
      if (x < 0 || y < 0 || x >= SIZE || y >= SIZE || terrain(x, y) === "river" || reachable.has(key)) continue;
      if (game.tiles[y][x]?.kind === "wall") continue;
      reachable.add(key);
      queue.push([x - 1, y], [x + 1, y], [x, y - 1], [x, y + 1]);
    }
    const connected = (kind) => game.tiles.flat().filter((tile, index) => tile?.kind === kind && reachable.has(index)).length;
    game.food = Math.max(0, game.food - 4 + connected("farm") * 3);
    game.water = Math.max(0, game.water - 4 + connected("well") * 3);
    game.wood += connected("lumber");
  }
  for (const [y, row] of game.tiles.entries()) {
    for (const [x, tile] of row.entries()) {
      if (tile?.kind !== "tower" || !supplied) continue;
      const target = game.enemies.find((enemy) => enemy.hp > 0 && enemy.delay === 0 && Math.abs(enemy.x - x) + Math.abs(enemy.y - y) <= 3);
      if (target) target.hp -= 2;
    }
  }
  for (const enemy of game.enemies) {
    if (enemy.hp <= 0) continue;
    if (enemy.delay > 0) {
      enemy.delay--;
      continue;
    }
    const next = route(game, enemy);
    if (!next) continue;
    const target = game.tiles[next.y][next.x];
    if (target) {
      target.hp--;
      if (target.kind !== "keep" && target.hp <= 0) game.tiles[next.y][next.x] = null;
    } else {
      Object.assign(enemy, next);
    }
  }
  game.enemies = game.enemies.filter((enemy) => enemy.hp > 0);
  const keep = game.tiles[KEEP[1]][KEEP[0]];
  if (keep.hp <= 0) game.phase = "lost";
  else if (game.wave === 3 && !game.enemies.length) game.phase = "won";
}

if (typeof module !== "undefined") module.exports = { newGame, place, route, tick, terrain, SIZE, KEEP };

if (typeof document !== "undefined") {
  const canvas = document.querySelector("#map");
  const ctx = canvas.getContext("2d");
  const build = document.querySelector("#build");
  const status = document.querySelector("#status");
  const start = document.querySelector("#start");
  const projected = [];
  let game = newGame();
  let selected = "tower";
  let cursor = [5, 5];
  let rotation = 0;
  let lowWalls = false;
  canvas.tabIndex = 0;

  function project(x, y) {
    for (let turn = 0; turn < rotation; turn++) [x, y] = [SIZE - 1 - y, x];
    return { x: 500 + (x - y) * 40, y: 120 + (x + y) * 22 };
  }

  function polygon(points, color, outline) {
    ctx.beginPath();
    points.forEach(([x, y], i) => i ? ctx.lineTo(x, y) : ctx.moveTo(x, y));
    ctx.closePath();
    ctx.fillStyle = color;
    ctx.fill();
    if (outline) {
      ctx.strokeStyle = outline;
      ctx.stroke();
    }
  }

  function diamond(x, y, w, h, color, outline) {
    polygon([[x, y-h], [x+w, y], [x, y+h], [x-w, y]], color, outline);
  }

  function block(x, y, w, h, height, color) {
    polygon([[x-w,y-height], [x,y+h-height], [x,y+h], [x-w,y]], "#9a7956", "#65513b");
    polygon([[x,y+h-height], [x+w,y-height], [x+w,y], [x,y+h]], "#75593e", "#65513b");
    diamond(x, y-height, w, h, color, "#e0bc8a");
  }

  function drawBuilding(x, y, tile) {
    const { kind } = tile;
    if (kind === "farm") {
      diamond(x, y, 34, 17, "#765438");
      for (let row = -2; row <= 2; row++) {
        const offset = row * 5;
        polygon([[x-20+offset,y-7-offset/2], [x-16+offset,y-9-offset/2], [x+22+offset,y+9-offset/2], [x+18+offset,y+11-offset/2]], row % 2 ? "#c39a4e" : "#b3a75d");
      }
    } else if (kind === "well") {
      block(x, y, 25, 13, 9, "#b99b6d");
      diamond(x, y-10, 15, 8, "#3b7c86");
    } else if (kind === "lumber") {
      block(x, y, 24, 12, 12, "#927451");
      for (const offset of [-9, 0, 9]) block(x + offset, y - 10, 5, 4, 6, "#ba9165");
    } else {
      const height = lowWalls ? 10 : { keep: 48, tower: 40, gate: 24, wall: 18 }[kind];
      block(x, y, kind === "wall" ? 36 : 28, 16, height, BUILDINGS[kind]?.color || "#e0bd88");
      if (kind === "tower" || kind === "keep") {
        block(x, y-11, 17, 10, height+9, "#e8c99a");
        polygon([[x-16,y-height-20], [x,y-height-42], [x+16,y-height-20]], "#995a41", "#e7ae78");
      }
      if (kind === "gate") polygon([[x-8,y+3], [x-8,y-9], [x,y-15], [x+8,y-9], [x+8,y+3], [x,y+8]], "#392d22");
    }
  }

  function draw() {
    const sky = ctx.createLinearGradient(0, 0, 0, 650);
    sky.addColorStop(0, "#35473c");
    sky.addColorStop(1, "#171e17");
    ctx.fillStyle = sky;
    ctx.fillRect(0, 0, 1000, 650);
    projected.length = 0;
    for (let y = 0; y < SIZE; y++) {
      for (let x = 0; x < SIZE; x++) projected.push({ ...project(x,y), col:x, row:y });
    }
    projected.sort((a,b) => a.y - b.y);
    for (const {x,y,col,row} of projected) {
      const land = terrain(col,row);
      const road = (row === 5 && col >= 4) || (col === 8 && row >= 3 && row <= 7) || (col >= 8 && [3,7].includes(row));
      const colors = land === "river" ? ["#427f83","#4d8c8d","#46878b"] : road ? ["#9b8559","#a28b60","#a69064"] : ["#68754c","#718055","#768356"];
      const color = colors[(col * 5 + row * 7) % colors.length];
      diamond(x,y,40,22,color,"#293e32");
      if (land === "river") {
        ctx.fillStyle = "#83b0a7";
        ctx.fillRect(x-9,y+3,18,1);
      }
      if (land === "entry") {
        ctx.fillStyle = "#efae85";
        ctx.fillText("RAID",x-14,y+3);
      }
      if (cursor[0] === col && cursor[1] === row) diamond(x,y,39,21,"#e3bd6329","#f6d789");
    }
    for (const {x,y,col,row} of projected) {
      const tile = game.tiles[row][col];
      if (tile) drawBuilding(x,y,tile);
      const group = game.enemies.filter((enemy) => enemy.x === col && enemy.y === row && !enemy.delay);
      group.forEach((enemy,index) => {
        block(x+index*8-4,y+12,4,3,8,"#e59b75");
      });
    }
  }

  function render() {
    const keep = game.tiles[KEEP[1]][KEEP[0]];
    document.querySelector("#phase").textContent = { planning:"Planning", siege:"Wave " + game.wave + " / 3", won:"Victory", lost:"Defeat" }[game.phase];
    document.querySelector("#supplies").textContent = "Food " + game.food + " · Water " + game.water + " · Wood " + game.wood + " · Stone " + game.stone + " · Keep " + Math.max(0,keep.hp) + "/24";
    start.disabled = game.phase !== "planning";
    for (const button of build.children) button.disabled = game.phase !== "planning";
    draw();
  }

  function buildAtCursor() {
    if (game.phase !== "planning") return;
    if (place(game, ...cursor, selected)) status.textContent = BUILDINGS[selected].label + " built.";
    else status.textContent = "Choose an open land tile and check the build cost.";
    render();
  }

  for (const [kind, item] of Object.entries(BUILDINGS)) {
    const button = document.createElement("button");
    button.type = "button";
    const price = [item.wood && item.wood + " wood", item.stone && item.stone + " stone"].filter(Boolean).join(" · ");
    button.append(item.label, Object.assign(document.createElement("small"), {textContent:price}));
    button.setAttribute("aria-pressed", String(kind === selected));
    button.onclick = () => {
      selected = kind;
      for (const other of build.children) other.setAttribute("aria-pressed", String(other === button));
      status.textContent = "Choose a tile for the " + item.label.toLowerCase() + ".";
    };
    build.append(button);
  }

  canvas.addEventListener("pointerdown", (event) => {
    const bounds = canvas.getBoundingClientRect();
    const x = (event.clientX - bounds.left) * canvas.width / bounds.width;
    const y = (event.clientY - bounds.top) * canvas.height / bounds.height;
    const tile = projected.find((item) => Math.abs(x-item.x)/40 + Math.abs(y-item.y)/22 <= 1);
    if (!tile) return;
    cursor = [tile.col,tile.row];
    buildAtCursor();
  });

  canvas.addEventListener("keydown", (event) => {
    if (event.key === "Enter") buildAtCursor();
    const moves = { ArrowLeft:[-1,0], ArrowRight:[1,0], ArrowUp:[0,-1], ArrowDown:[0,1] };
    const delta = moves[event.key];
    if (!delta) return;
    event.preventDefault();
    let [dx,dy] = delta;
    for (let turn = 0; turn < rotation; turn++) [dx,dy] = [dy,-dx];
    cursor = [Math.max(0,Math.min(SIZE-1,cursor[0]+dx)),Math.max(0,Math.min(SIZE-1,cursor[1]+dy))];
    draw();
  });

  start.onclick = () => {
    game.phase = "siege";
    status.textContent = "The siege has begun. Towers need both food and water to defend the keep.";
    tick(game);
    render();
  };
  document.querySelector("#restart").onclick = () => {
    game = newGame();
    cursor = [5,5];
    status.textContent = "Raids arrive from the east. Marked routes lead towards the keep.";
    render();
  };
  document.querySelector("#rotate").onclick = () => { rotation = (rotation+1)%4; draw(); };
  document.querySelector("#inspect").onclick = (event) => {
    lowWalls = !lowWalls;
    event.target.textContent = "Low walls: " + (lowWalls ? "on" : "off");
    draw();
  };
  setInterval(() => {
    if (game.phase !== "siege") return;
    tick(game);
    if (game.phase === "won") status.textContent = "The river fort held through all three waves.";
    if (game.phase === "lost") status.textContent = "The keep fell. Restart to try a different layout.";
    render();
  }, 650);
  render();
}
