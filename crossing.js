"use strict";

const canvas = document.querySelector("#battlefield");
const ink = canvas.getContext("2d");
const find = (id) => document.getElementById(id);
let mission = newMission();
let selected = "engineer";
let camera = 0;
let zoom = false;
let hitTiles = [];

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
  const sky = ink.createLinearGradient(0,0,0,680);
  sky.addColorStop(0,"#495951");
  sky.addColorStop(1,"#1d211c");
  ink.fillStyle=sky;
  ink.fillRect(0,0,1120,680);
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
    if (same([x,y],FORT)) slab(x,y,.76,.68,.67,"#ddbd92",sandstone);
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
      slab(x+offset,y+.13,name==="convoy"?.43:.23,.24,.17,color,["#485d59","#627575"],x===6&&y===2?.16:0);
    }
  }
  caption(...DEPOT,.75,"WEST DEPOT");
  caption(...BRIDGE,.48,mission.bridge?"BRIDGE":"BRIDGE OUT");
  caption(...FORD,.46,"FORD");
  caption(...FORT,1.06,"RIVER FORT");
}

function render() {
  const running = mission.phase==="running";
  const active = running || mission.phase==="planning";
  find("phase").textContent = {planning:"Planning",running:"Turn "+mission.turn+" / "+MISSION_LIMIT,won:"Convoy delivered",lost:"Mission failed"}[mission.phase];
  find("integrity").textContent = "Fort "+Math.max(0,mission.integrity)+"/5 · Crates "+mission.supplies;
  find("status").textContent = mission.event;
  find("dispatch").disabled = mission.dispatched || !active;
  find("checkpoint").disabled = !active || mission.checkpoint || mission.supplies===0;
  find("engineer").disabled = find("guard").disabled = find("repair").disabled = find("hold").disabled = !active;
  document.querySelectorAll('input[name="crossing"]').forEach((input) => {
    input.checked = input.value===mission.route;
    input.disabled = !active || mission.convoy.crossed;
  });
  draw();
}

function giveOrder(unit,at) {
  if (!order(mission,unit,at)) return;
  mission.event = (unit==="engineer"?"Engineer":"Guard")+" ordered to "+(at[0]+1)+", "+(at[1]+1)+".";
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
  mission.supplies--;
  mission.event="Checkpoint built at the fort entrance.";
  render();
};
find("dispatch").onclick = () => {
  mission.dispatched=true;
  mission.phase="running";
  mission.event="Convoy departed the west depot.";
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
  const x=(event.clientX-box.left)*canvas.width/box.width;
  const y=(event.clientY-box.top)*canvas.height/box.height;
  const tile=hitTiles.find((point) => Math.abs(x-point.at[0])/(zoom?62:53)+Math.abs(y-point.at[1])/(zoom?32:28)<1);
  if (tile) giveOrder(selected,[tile.x,tile.y]);
};
find("rotate").onclick = () => { camera=(camera+1)%4; draw(); };
find("zoom").onclick = () => { zoom=!zoom; find("zoom").textContent=zoom?"Zoom out":"Zoom in"; draw(); };
find("restart").onclick = () => { mission=newMission(); render(); };
setInterval(() => {
  if (mission.phase==="running") { advance(mission); render(); }
},850);
render();
