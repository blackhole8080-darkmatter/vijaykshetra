"use strict";

const canvas = document.querySelector("#battlefield");
const ink = canvas.getContext("2d");
const find = (id) => document.getElementById(id);
let mission = newMission();
let selected = "engineer";
let camera = 0;
let zoom = false;
let hitTiles = [];
let viewport = { scale: 1, x: 0, y: 0 };

function fitViewport(width, height) {
  const scale = Math.min(width / 1200, Math.max(1, height - 108) / 680);
  return { scale, x: (width - 1120 * scale) / 2, y: (height - 680 * scale) / 2 };
}

function project(x,y,z=0) {
  const turn = Math.PI / 4 + camera * Math.PI / 2;
  const dx = x-6, dy = y-4;
  const scale = zoom ? 1.16 : 1;
  return [
    560+(dx*Math.cos(turn)-dy*Math.sin(turn))*75*scale,
    337+((dx*Math.sin(turn)+dy*Math.cos(turn))*39-z*62)*scale,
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

function terrainTile(x,y) {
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
    ink.moveTo(...project(x-.25,y+.1,height));
    ink.lineTo(...project(x+.18,y+.1,height));
    ink.stroke();
  }
  hitTiles.push({x,y,at:project(x,y,height)});
}

function caption(x,y,z,text) {
  const [a,b] = project(x,y,z);
  ink.font="600 13px system-ui";
  ink.textAlign="center";
  const w = ink.measureText(text).width+14;
  ink.fillStyle="#151c18";
  ink.fillRect(a-w/2,b-14,w,20);
  ink.fillStyle="#f5e6ca";
  ink.fillText(text,a,b+1);
}

function draw() {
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
  for (const [x,y] of tiles) terrainTile(x,y);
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
    if (same([x,y],DEPOT)) {
      slab(x,y,.76,.66,.31,"#a99771",sandstone);
      slab(x-.26,y-.23,.24,.25,.20,"#c1ad83",sandstone,.31);
    }
    if (x>=10 && y>=2 && y<=6 && (x===12 || y===2 || y===6) && x!==11) {
      slab(x,y,.96,.96,.34,"#c1a47d",sandstone);
      if (x===12 && (y===2 || y===6)) slab(x,y,.79,.79,.35,"#d4b68a",sandstone,.34);
    }
    if (same([x,y],FORT)) {
      if (mission.unloadProgress > 0 && mission.unloadProgress < 5) {
        for (let porter = 0; porter < mission.haulers; porter++) {
          const offset = (porter - 1) * .17;
          const progress = mission.unloadProgress % 2 === 0 ? .25 : .45;
          slab(x-progress,y+.38+offset,.09,.09,.19,"#e3bd83",sandstone);
          slab(x-progress+.06,y+.38+offset,.10,.10,.08,"#b58c5a",sandstone,.12);
        }
      }
      slab(x,y,.76,.68,.47,"#ddbd92",sandstone);
      slab(x,y,.85,.82,.12,"#be8151",sandstone,.47);
      slab(x,y,.61,.58,.13,"#d89860",sandstone,.59);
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
    for (const [name,color] of [["convoy","#e8bd6d"],["engineer","#7bd0be"],["guard","#b0b9ed"]]) {
      if (!same(mission[name].at,[x,y])) continue;
      const offset = name==="convoy" ? -.15 : name==="engineer" ? .19 : -.23;
      const elevation = x===6 && y===2 ? .16 : 0;
      if (name==="convoy") {
        slab(x-.12,y+.14,.45,.32,.1,"#a17549",["#745339","#866044"],elevation+.06);
        for (const side of [-.19,.19]) slab(x-.10,y+.14+side,.16,.07,.17,"#6b4d34",["#4f3c2c","#654b34"],elevation);
        slab(x-.14,y+.14,.24,.21,.14,color,["#89643a","#996f3e"],elevation+.16);
        slab(x+.25,y+.14,.26,.15,.13,"#cfbb91",["#907751","#ab9167"],elevation);
      } else {
        for (const side of [-.065,.065]) slab(x+offset+side,y+.13,.075,.09,.19,color,["#485d59","#627575"],elevation);
      }
    }
  }
  caption(...DEPOT,.75,"WEST GRANARY");
  caption(...BRIDGE,.48,mission.bridge?"BRIDGE":"BRIDGE OUT");
  caption(...FORD,.46,"FORD");
  caption(...FORT,1.06,"JALADURGA");
}

function render() {
  const running = mission.phase==="running";
  const active = running || mission.phase==="planning";
  find("phase").textContent = {planning:"Planning",running:"Turn "+mission.turn+" / "+MISSION_LIMIT,won:"Convoy delivered",lost:"Mission failed"}[mission.phase];
  find("integrity").textContent = "Fort "+Math.max(0,mission.integrity)+"/5 · Crates "+mission.supplies;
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
canvas.onpointerdown = (event) => {
  const box=canvas.getBoundingClientRect();
  const x=(event.clientX-box.left-viewport.x)/viewport.scale;
  const y=(event.clientY-box.top-viewport.y)/viewport.scale;
  const tile=hitTiles.find((point) => Math.abs(x-point.at[0])/(zoom?62:53)+Math.abs(y-point.at[1])/(zoom?32:28)<1);
  if (tile) giveOrder(selected,[tile.x,tile.y]);
};
find("rotate").onclick = () => { camera=(camera+1)%4; draw(); };
find("zoom").onclick = () => { zoom=!zoom; find("zoom").textContent=zoom?"Zoom out":"Zoom in"; draw(); };
find("restart").onclick = () => { mission=newMission(); render(); };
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
new ResizeObserver(draw).observe(canvas);
setInterval(() => {
  if (mission.phase==="running") { advance(mission); render(); }
},850);
render();
