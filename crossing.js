"use strict";

const canvas = document.querySelector("#battlefield");
const ink = canvas.getContext("2d");
const find = (id) => document.getElementById(id);
let mission = newMission();
let selected = "engineer";
let camera = 0;
let zoom = false;
let perspective = false;
let granaryMarked = false;
let routeGuide = {key:null, tiles:[]};
let hitTiles = [];
let viewport = { scale: 1, x: 0, y: 0 };
const TURN_MS = 850;
const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
const unitKeys = ["convoy","engineer","guard"];
let motion = new Map();

function updateMotion(before, now) {
  for (const name of unitKeys) {
    const from = before[name];
    const to = mission[name].at;
    const moved = !same(from,to);
    const previous = motion.get(name);
    motion.set(name, {
      from, to, start:now, moved,
      facing:moved ? [to[0]-from[0],to[1]-from[1]] : previous?.facing || [1,0],
      wheel: (previous?.wheel || 0) + (previous?.moved ? 4.8 : 0),
    });
  }
}

function unitPose(name, now) {
  const at = mission[name].at;
  const state = motion.get(name);
  if (!state) return { x:at[0],y:at[1],facing:[1,0],phase:0,moving:false };
  const time = Math.min(1,Math.max(0,(now-state.start)/TURN_MS));
  const progress = reduceMotion.matches ? 1 : time;
  return {
    x:state.from[0]+(state.to[0]-state.from[0])*progress,
    y:state.from[1]+(state.to[1]-state.from[1])*progress,
    facing:state.facing,
    phase:state.wheel+(state.moved ? 4.8*progress : 0),
    moving:state.moved && progress<1,
  };
}

function fitViewport(width, height) {
  const scale = Math.min(width / (perspective ? 1290 : 1200), Math.max(1, height - 108) / 680);
  return { scale, x: (width - 1120 * scale) / 2, y: (height - 680 * scale) / 2 };
}

function project(x,y,z=0) {
  const turn = Math.PI / 4 + camera * Math.PI / 2;
  const dx = x-6, dy = y-4;
  const scale = zoom ? 1.16 : 1;
  const horizontal = dx*Math.cos(turn)-dy*Math.sin(turn);
  const depth = dx*Math.sin(turn)+dy*Math.cos(turn);
  const foreshorten = perspective ? 29/(29-depth) : 1;
  return [
    560+horizontal*75*scale*foreshorten,
    337+(depth*(perspective?30:39)-z*(perspective?72:62))*scale*foreshorten,
  ];
}

function polygon(points,color,edge) {
  ink.beginPath();
  points.forEach(([x,y],i) => i ? ink.lineTo(x,y) : ink.moveTo(x,y));
  ink.closePath();
  ink.fillStyle = color;
  ink.fill();
  if (edge) {
    ink.strokeStyle = edge;
    ink.stroke();
  }
}

function slab(x,y,w,d,h,top,sides,base=0) {
  const corners = [[x-w/2,y-d/2],[x+w/2,y-d/2],[x+w/2,y+d/2],[x-w/2,y+d/2]];
  const lower = corners.map(([a,b]) => project(a,b,base));
  const upper = corners.map(([a,b]) => project(a,b,base+h));
  const depth = lower.map((point,index) => ({ index, score:(point[1]+lower[(index+1)%4][1])/2 }));
  depth.sort((a,b) => b.score-a.score);
  for (const {index} of depth.slice(0,2)) {
    const next = (index+1)%4;
    polygon([lower[index],lower[next],upper[next],upper[index]],sides[index%2],"#403a30");
  }
  polygon(upper,top,"#564d3a");
}

function groundHeight(x) {
  return x === 6 ? -0.07 : 0;
}

function terrainTile(x,y,seconds) {
  const salt = (x*29+y*17+x*y*3)%5;
  const height = groundHeight(x);
  const corners = [[-.5,-.5],[.5,-.5],[.5,.5],[-.5,.5]].map(([dx,dy]) => project(x+dx,y+dy,height));
  const soil = ["#6e7351","#737652","#777956","#747955","#6c7353"];
  const road = y===4 || ((x===5 || x===7) && y>=2 && y<=6) || (x>=4 && x<=8 && (y===2 || y===6));
  const color = x===6 ? ["#3c6f71","#3b7476","#41777a","#437b7e","#397174"][salt] : road ? "#9a8965" : soil[salt];
  polygon(corners,color,x===6 ? "#598884" : "#596147");
  if (x===6 && !same([x,y],BRIDGE) && !same([x,y],FORD)) {
    ink.strokeStyle="#87aba2";
    ink.beginPath();
    const ripple = Math.sin(seconds*2+y*1.6)*.17;
    ink.moveTo(...project(x-.28,y+ripple,height));
    ink.lineTo(...project(x+.21,y+ripple+.06,height));
    ink.stroke();
  }
  hitTiles.push({x,y,corners});
}

function caption(x,y,z,text,highlight=false) {
  const [a,b] = project(x,y,z);
  ink.font="600 13px system-ui";
  ink.textAlign="center";
  const w = ink.measureText(text).width+14;
  ink.fillStyle=highlight?"#dcb16b":"#151c18";
  ink.fillRect(a-w/2,b-14,w,20);
  ink.fillStyle=highlight?"#242019":"#f5e6ca";
  ink.fillText(text,a,b+1);
}

function draw(now=performance.now()) {
  const seconds = reduceMotion.matches ? 0 : now/1000;
  const width = canvas.clientWidth;
  const height = canvas.clientHeight;
  const density = Math.min(window.devicePixelRatio || 1, 2);
  if (!width || !height) return;
  const pixelsWide = Math.round(width * density);
  const pixelsHigh = Math.round(height * density);
  if (canvas.width !== pixelsWide || canvas.height !== pixelsHigh) {
    canvas.width = pixelsWide;
    canvas.height = pixelsHigh;
  }
  viewport = fitViewport(width, height);
  ink.setTransform(density,0,0,density,0,0);
  const sky = ink.createLinearGradient(0,0,0,height);
  sky.addColorStop(0,"#495951");
  sky.addColorStop(1,"#1d211c");
  ink.fillStyle=sky;
  ink.fillRect(0,0,width,height);
  ink.translate(viewport.x, viewport.y);
  ink.scale(viewport.scale, viewport.scale);
  hitTiles = [];
  const tiles = [];
  for (let y=0;y<HEIGHT;y++) for (let x=0;x<WIDTH;x++) tiles.push([x,y]);
  tiles.sort((a,b) => project(...a)[1]-project(...b)[1]);
  for (const [x,y] of tiles) terrainTile(x,y,seconds);
  const crossing = mission.route==="bridge" ? BRIDGE : FORD;
  const waiting = mission.route==="bridge" && !mission.bridge;
  if (!mission.convoy.crossed && mission.phase!=="lost") {
    const from = mission.convoy.at;
    const goal = waiting ? [5,2] : crossing;
    const key = [mission.route,mission.bridge,...from].join();
    if (routeGuide.key!==key) {
      const tiles = [from,...path(from,goal,mission.bridge)];
      if (!waiting) tiles.push(...path(crossing,FORT,mission.bridge));
      routeGuide = {key,tiles};
    }
    ink.setLineDash([6,5]);
    artLine(routeGuide.tiles.map(([x,y])=>project(x,y,.025)),waiting?"#c58953":"#ebc789",2);
    ink.setLineDash([]);
  }
  if (granaryMarked) {
    const [a,b]=project(...DEPOT,0);
    ink.strokeStyle="#f8d77f";
    ink.lineWidth=3;
    ink.beginPath();
    ink.ellipse(a,b,39+Math.sin(seconds*4)*4,21,0,0,2*Math.PI);
    ink.stroke();
    ink.lineWidth=1;
  }
  const actors = unitKeys.map((name) => ({name,...unitPose(name,now)}));
  const sandstone = ["#8d775b","#ad916d"];
  for (const [x,y] of tiles) {
    if (same([x,y],BRIDGE)) {
      if (mission.bridge) {
        slab(x,y,1.12,.66,.15,"#a18d70",sandstone);
        slab(x,y-.33,1.12,.06,.12,"#c9b08b",sandstone,.15);
        slab(x,y+.33,1.12,.06,.12,"#c9b08b",sandstone,.15);
      } else {
        for (const dx of [-.38,.38]) slab(x+dx,y,.25,.58,.13,"#aa9576",sandstone);
      }
    }
    if (same([x,y],FORD)) slab(x,y,1,.75,.08,"#8b967f",["#6d7868","#777c65"],-.07);
    if (same([x,y],DEPOT)) drawGranary(x,y);
    if (same([x,y],MARKET)) drawMarket(x,y);
    if (((x===1 || x===2) && (y===2 || y===6)) || (x===9 && y===6)) drawFarm(x,y,seconds);
    if ((x===2 && y===3) || (x===3 && y===5) || (x===10 && y===3)) drawDwelling(x,y);
    if (x>=10 && y>=2 && y<=6 && (x===12 || y===2 || y===6)) {
      drawRampart(x,y,x!==11 && (y===2 || y===6));
    }
    if (same([x,y],FORT)) {
      if (mission.unloadProgress > 0 && mission.unloadProgress < 5) {
        for (let porter = 0; porter < mission.haulers; porter++) {
          const offset = (porter - 1) * .17;
          const walk = .22 + .10*Math.sin(seconds*5+porter);
          drawPerson(x-walk,y+.38+offset,0,"porter",seconds*12,!reduceMotion.matches,[1,0],true);
          slab(x-walk+.08,y+.38+offset,.09,.09,.08,"#be925b",sandstone,.15);
        }
      }
      slab(x,y,.76,.68,.47,"#ddbd92",sandstone);
      slab(x,y,.85,.82,.12,"#be8151",sandstone,.47);
      slab(x,y,.61,.58,.13,"#d89860",sandstone,.59);
      drawFortDetail(x,y);
      drawFlag(x,y,.72,seconds,"#b86a42");
      const level = Math.max(0, Math.min(1, mission.fort.water / 21));
      slab(x-.31,y+.34,.31,.32,.11,"#ab9471",sandstone);
      slab(x-.31,y+.34,.22,.21,.03,"#589c9b",sandstone,.06 + .07 * level);
    }
    if (mission.checkpoint && x===10 && y===4) {
      slab(x,y-.3,.65,.2,.29,"#a99469",sandstone);
      slab(x,y+.3,.65,.2,.29,"#a99469",sandstone);
    }
    if (x!==6 && [0,8].includes(y) && (x*7+y)%3!==0) {
      slab(x,y,.19,.19,.36,"#4f6348",["#43543d","#556648"]);
      slab(x,y,.39,.39,.18,"#60764c",["#4a6244","#6b7b50"],.25);
    }
    for (const actor of actors) {
      if (Math.round(actor.x)!==x || Math.round(actor.y)!==y) continue;
      const elevation = y===2 ? Math.max(0,.15*(1-Math.abs(actor.x-6))) : 0;
      if (actor.name==="convoy") {
        drawCart(actor,elevation);
        continue;
      }
      const [u,v] = actor.facing;
      const working = actor.name==="engineer" && mission.repairProgress>0 && !mission.bridge;
      for (const side of [-.12,.12]) {
        drawPerson(actor.x-v*side,actor.y+u*side,elevation,actor.name,
          working ? seconds*10 : actor.phase+side*8,actor.moving,actor.facing,working);
      }
    }
  }
  const focus = actors.find((actor) => actor.name===selected);
  if (focus) caption(focus.x,focus.y,.49,UNIT_NAMES[selected]);
  caption(...DEPOT,.99,"WEST GRANARY · START",true);
  caption(...MARKET,.52,"MARKET");
  caption(...BRIDGE,.48,mission.bridge?"BRIDGE":"BRIDGE OUT");
  caption(...FORD,.46,"FORD");
  caption(...FORT,1.06,"JALADURGA");
}

function render() {
  const running = mission.phase==="running";
  const active = running || mission.phase==="planning";
  find("phase").textContent = {planning:"Planning",running:"Turn "+mission.turn+" / "+MISSION_LIMIT,won:"Convoy delivered",lost:"Mission failed"}[mission.phase];
  find("integrity").textContent = "Fort "+Math.max(0,mission.integrity)+"/5 · Water "+Math.max(0,mission.fort.water)+" · Grain "+Math.max(0,mission.fort.grain)+" · Timber "+mission.timber+" · Coins "+mission.treasury+" · Porters "+mission.haulers;
  find("status").textContent = mission.event;
  find("dispatch").disabled = mission.dispatched || !active;
  find("checkpoint").disabled = !active || mission.checkpoint || mission.timber===0;
  find("engineer").disabled = find("guard").disabled = find("repair").disabled = find("hold").disabled = !active;
  document.querySelectorAll('input[name="crossing"]').forEach((input) => {
    input.checked = input.value===mission.route;
    input.disabled = !active || mission.convoy.crossed;
  });
  find("manifest").value=mission.manifest;
  find("manifest").disabled=mission.dispatched;
  find("hire").disabled=!active || mission.treasury<3;
  find("buy-grain").disabled=mission.phase!=="planning" || mission.marketGrain>0 || mission.treasury<3;
  find("patron").disabled=mission.phase!=="planning" || mission.patronContract;
  find("buy-grain").textContent=mission.marketGrain ? "6 extra grain loaded" : "Buy 6 grain · 3 coins";
  find("patron").textContent=mission.patronContract ? "Patron paid · carpenters free on turn 8" : "Patron’s commission · earn 3 coins";
  draw();
}

function giveOrder(unit,at) {
  if (!order(mission,unit,at)) return;
  mission.event = (unit==="engineer"?"Carpenters":"Guards")+" ordered to "+(at[0]+1)+", "+(at[1]+1)+".";
  render();
}

for (const name of ["engineer","guard"]) find(name).onclick = () => {
  selected = name;
  find("engineer").setAttribute("aria-pressed",String(name==="engineer"));
  find("guard").setAttribute("aria-pressed",String(name==="guard"));
};
find("repair").onclick = () => giveOrder("engineer",[5,2]);
find("hold").onclick = () => giveOrder("guard",[10,4]);
find("checkpoint").onclick = () => {
  mission.checkpoint=true;
  mission.timber--;
  mission.event="Barricade built at the fort entrance.";
  render();
};
find("manifest").onchange = (event) => {
  mission.manifest=event.target.value;
  render();
};
find("buy-grain").onclick = () => { if (marketDeal(mission,"grain")) render(); };
find("patron").onclick = () => { if (marketDeal(mission,"patron")) render(); };
find("hire").onclick = () => {
  mission.treasury-=3;
  mission.haulers++;
  mission.event="A porter joined the unloading crew.";
  render();
};
find("dispatch").onclick = () => {
  mission.dispatched=true;
  mission.phase="running";
  mission.event="The ox cart left the west granary.";
  render();
};
document.querySelectorAll('input[name="crossing"]').forEach((input) => {
  input.onchange = () => {
    mission.route=input.value;
    mission.event="Convoy route set to the "+input.value+".";
    render();
  };
});
function containsPoint(corners, x, y) {
  return corners.every(([ax,ay],index) => {
    const [bx,by] = corners[(index+1)%corners.length];
    return (bx-ax)*(y-ay)-(by-ay)*(x-ax) >= -.001;
  });
}

canvas.onpointerdown = (event) => {
  const box=canvas.getBoundingClientRect();
  const x=(event.clientX-box.left-viewport.x)/viewport.scale;
  const y=(event.clientY-box.top-viewport.y)/viewport.scale;
  const tile=hitTiles.findLast((tile) => containsPoint(tile.corners,x,y));
  if (tile) giveOrder(selected,[tile.x,tile.y]);
};
find("locate-granary").onclick = (event) => {
  granaryMarked = !granaryMarked;
  event.currentTarget.setAttribute("aria-pressed",String(granaryMarked));
  if (granaryMarked && zoom) find("zoom").click();
  draw();
};
find("camera-mode").onclick = (event) => {
  perspective = !perspective;
  event.currentTarget.setAttribute("aria-pressed",String(perspective));
  event.currentTarget.textContent = perspective ? "2.5D view" : "3D view";
  draw();
};
find("rotate").onclick = () => { camera=(camera+1)%4; draw(); };
find("zoom").onclick = () => { zoom=!zoom; find("zoom").textContent=zoom?"Zoom out":"Zoom in"; draw(); };
find("restart").onclick = () => { mission=newMission(); motion.clear(); render(); };
const fullscreen = find("fullscreen");
if (document.fullscreenEnabled) {
  fullscreen.hidden = false;
  fullscreen.onclick = async () => {
    try {
      if (document.fullscreenElement) await document.exitFullscreen();
      else await document.documentElement.requestFullscreen();
    } catch {
      mission.event = "Full screen is unavailable. The map still fills the game window.";
      render();
    }
  };
  document.addEventListener("fullscreenchange", () => {
    fullscreen.textContent = document.fullscreenElement ? "Exit full screen" : "Full screen";
    draw();
  });
}
new ResizeObserver(() => draw()).observe(canvas);
setInterval(() => {
  if (mission.phase!=="running") return;
  const before = Object.fromEntries(unitKeys.map((name) => [name,mission[name].at]));
  advance(mission);
  updateMotion(before,performance.now());
  render();
},TURN_MS);
let previousFrame = 0;
function animateScene(now) {
  if (!reduceMotion.matches && now-previousFrame>=1000/30) {
    draw(now);
    previousFrame=now;
  }
  requestAnimationFrame(animateScene);
}
requestAnimationFrame(animateScene);
render();
