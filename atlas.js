"use strict";

const SIZE = 26;
const WORLD_SIZE = 60;
const SITES = {
  river:[28,29], jungle:[45,31], volcano:[44,14], ocean:[53,46],
  hills:[20,18], plateau:[35,17], desert:[16,35], lake:[35,33],
  wetland:[36,44], grassland:[23,42], alpine:[30,10],
};
const REGIONS = {
  world:["World Atlas","Select a region on the map or in the region list.",["#596b46","#84844e","#b09666"]],
  river: ["Jaladurga River Valley","A river separates the west granary from the fort. A bridge and a ford connect the banks.",["#51663d","#758053","#9b9767"]],
  jungle: ["Jungle","Dense canopy confines movement to riverbanks and clearings.",["#244935","#3d6946","#638055"]],
  volcano: ["Volcanic Highlands","Dark lava fields surround a steep caldera.",["#433d39","#625550","#81716a"]],
  ocean: ["Ocean and Coast","A chain of islands shelters coves along a rocky coast.",["#70694c","#998559","#cbb483"]],
  hills: ["Rolling Hills","Ridges rise above open valleys and divide the land into small basins.",["#586746","#7c8452","#a5a16a"]],
  plateau: ["Sandstone Plateau","Steep escarpments ring broad, flat uplands and a deep ravine.",["#926047","#ab7954","#c4986c"]],
  desert: ["Desert","Ridges of sand break around a small oasis.",["#a78253","#c39d64","#e0bc7f"]],
  lake: ["Lakes and Streams","A broad lake drains into a narrow stream between low ridges.",["#67764c","#879162","#a7a579"]],
  wetland: ["Wetlands and Delta","Shallow channels divide marshes, islands, and reed beds.",["#5d714d","#778463","#939a67"]],
  grassland: ["Grasslands","Open plains give way to a few rocky rises and scattered trees.",["#748044","#92934f","#aaab69"]],
  alpine: ["Snowy Mountains","High ridges hold snow while firs grow in the lower valleys.",["#526254","#768181","#a5b0ab"]],
};

function hash(x,y) {
  const value = Math.sin(x*127.1+y*311.7)*43758.5453;
  return value-Math.floor(value);
}
function smooth(value) { return value*value*(3-2*value); }
function noise(x,y) {
  const i=Math.floor(x), j=Math.floor(y), a=smooth(x-i), b=smooth(y-j);
  const low=hash(i,j)*(1-a)+hash(i+1,j)*a;
  const high=hash(i,j+1)*(1-a)+hash(i+1,j+1)*a;
  return low*(1-b)+high*b;
}

function terrain(key,x,y) {
  const u=(x-SIZE/2)/(SIZE/2), v=(y-SIZE/2)/(SIZE/2);
  const n=noise(x*.19+2,y*.19+3), detail=noise(x*.42,y*.42);
  const river=Math.abs(u-.19*Math.sin(v*4));
  const radius=Math.hypot(u,v);
  let z;
  switch (key) {
    case "river": z=.35+n*.7-Math.max(0,.29-river)*4; break;
    case "jungle": z=.23+n*1.35-Math.max(0,.16-river)*5; break;
    case "volcano": z=Math.max(.08,3.8-radius*4.4)+n*.7-Math.max(0,.25-radius)*9; break;
    case "ocean": z=(n-.43)*2.8+Math.max(0,.64-Math.hypot(u+.45,v-.14))*2.2-.45; break;
    case "hills": z=.13+n*n*2.7+detail*.25; break;
    case "plateau": z=(n>.48?1.86:n*.7)+detail*.22-Math.max(0,.11-river)*6; break;
    case "desert": z=.31+Math.sin(u*11+v*5+n*4)*.26+n*.32-Math.max(0,.19-Math.hypot(u+.36,v-.19))*3.8; break;
    case "lake": z=.18+n*.85-Math.max(0,.56-Math.hypot(u+.12,v+.08))*2.8-Math.max(0,.11-river)*3.2; break;
    case "wetland": z=(n-.415)*.88+detail*.13-Math.max(0,.11-Math.abs(Math.sin(u*7+v*3)))*2.6; break;
    case "grassland": z=.19+n*.67+Math.max(0,n-.7)*2; break;
    case "alpine": z=.26+Math.pow(n,2.1)*3.7+Math.max(0,.55-Math.abs(u+v*.45))*2.15; break;
    default: z=0;
  }
  return {z, n, lava:key==="volcano" && radius<.128};
}

function worldTerrain(x,y) {
  const shape = 1-Math.hypot((x-30)/26,(y-28)/25);
  const texture = noise(x*.13+2,y*.13+3);
  const stream = Math.abs(x-(29+4*Math.sin(y*.16)));
  const river = Math.max(0,1.15-stream)*.54;
  const z = shape*2.7 + (texture-.53)*1.8 - .45 - river;
  let biome = "grassland", closest = Infinity;
  for (const [region,[sx,sy]] of Object.entries(SITES)) {
    if (region==="ocean") continue;
    const distance = Math.hypot(sx-x,sy-y);
    if (distance<closest) { closest=distance; biome=region; }
  }
  return {z,biome,lava:biome==="volcano" && closest<1.5};
}

function regionMesh(key) {
  const size=key==="world" ? WORLD_SIZE : SIZE;
  const sample=key==="world" ? worldTerrain : (x,y)=>terrain(key,x,y);
  const rows=Array.from({length:size+1},(_,y)=>Array.from({length:size+1},(_,x)=>sample(x,y)));
  const tiles=[];
  for(let y=0;y<size;y++) for(let x=0;x<size;x++){
    const points=[rows[y][x],rows[y][x+1],rows[y+1][x+1],rows[y+1][x]];
    const z=points.reduce((sum,p)=>sum+p.z,0)/4;
    tiles.push({x,y,z,water:z<0,lava:points.some(p=>p.lava),shade:hash(x,y),points,biome:points[0].biome||key});
  }
  return tiles;
}

if(typeof module!=="undefined") module.exports={REGIONS,regionMesh,SITES,worldTerrain};
if(typeof document!=="undefined") {
  const canvas=document.querySelector("#terrain");
  const ctx=canvas.getContext("2d");
  const list=document.querySelector("#regions");
  const play=document.querySelector("#play");
  let key="world", rotation=0, perspective=false, tiles=regionMesh(key);
  let zoom=1, panX=0, panY=0, drag=null, framePending=false;
  const markers=document.querySelector("#map-markers");

  function scheduleDraw() {
    if (framePending) return;
    framePending=true;
    requestAnimationFrame(()=>{framePending=false;draw();});
  }

  function changeZoom(factor,x=canvas.clientWidth/2,y=canvas.clientHeight/2) {
    const next=Math.max(.65,Math.min(3.2,zoom*factor));
    const ratio=next/zoom;
    panX=x-canvas.clientWidth/2-(x-canvas.clientWidth/2-panX)*ratio;
    panY=y-canvas.clientHeight*.48-(y-canvas.clientHeight*.48-panY)*ratio;
    zoom=next;
    scheduleDraw();
  }

  canvas.addEventListener("pointerdown",(event)=>{
    if (event.button!==0 && event.button!==2) return;
    drag={x:event.clientX,y:event.clientY,rotate:event.button===2,id:event.pointerId};
    canvas.setPointerCapture(event.pointerId);
  });
  canvas.addEventListener("pointermove",(event)=>{
    if (!drag || drag.id!==event.pointerId) return;
    const dx=event.clientX-drag.x,dy=event.clientY-drag.y;
    if (drag.rotate) rotation+=dx*.009;
    else {panX+=dx;panY+=dy;}
    drag.x=event.clientX;drag.y=event.clientY;
    scheduleDraw();
  });
  const endDrag=(event)=>{if (drag?.id===event.pointerId) drag=null;};
  canvas.addEventListener("pointerup",endDrag);
  canvas.addEventListener("pointercancel",endDrag);
  canvas.addEventListener("contextmenu",(event)=>event.preventDefault());
  canvas.addEventListener("wheel",(event)=>{
    event.preventDefault();
    const box=canvas.getBoundingClientRect();
    changeZoom(Math.exp(-Math.max(-180,Math.min(180,event.deltaY))*.002),event.clientX-box.left,event.clientY-box.top);
  },{passive:false});

  function polygon(points,color) {
    ctx.beginPath();
    points.forEach(([x,y],i)=>i?ctx.lineTo(x,y):ctx.moveTo(x,y));
    ctx.closePath();
    ctx.fillStyle=color;
    ctx.fill();
    ctx.strokeStyle=color;
    ctx.lineWidth=.55;
    ctx.stroke();
  }

  function draw() {
    const w=canvas.clientWidth,h=canvas.clientHeight;
    if(!w||!h)return;
    const density=Math.min(devicePixelRatio||1,2);
    canvas.width=Math.round(w*density);
    canvas.height=Math.round(h*density);
    ctx.setTransform(density,0,0,density,0,0);
    const background=ctx.createRadialGradient(w*.38,h*.38,0,w*.5,h*.5,Math.max(w,h)*.69);
    background.addColorStop(0,"#59634e");
    background.addColorStop(1,"#17241f");
    ctx.fillStyle=background;ctx.fillRect(0,0,w,h);
    const angle=Math.PI/4+rotation,c=Math.cos(angle),s=Math.sin(angle);
    const size=key==="world" ? WORLD_SIZE : SIZE;
    const scale=Math.min(w/(size*1.65),h/(size*1.12))*zoom;
    const project=(x,y,z)=>{
      const dx=x-size/2,dy=y-size/2,depth=dx*s+dy*c;
      const lens=perspective?(size*2.55)/(size*2.55-depth):1;
      return [w/2+panX+(dx*c-dy*s)*scale*lens,h*.48+panY+(depth*(perspective?.45:.60)-z*2.5)*scale*lens];
    };
    const ordered=tiles.slice().sort((a,b)=>(a.x-b.x)*s+(a.y-b.y)*c);
    for(const tile of ordered){
      const {x,y,z,points,water,lava,shade}=tile;
      const heights=water?[0,0,0,0]:points.map(p=>Math.max(0,p.z));
      const corners=[[x,y],[x+1,y],[x+1,y+1],[x,y+1]];
      const screen=corners.map(([a,b],i)=>project(a,b,heights[i]));
      const land=REGIONS[tile.biome][2];
      const hue=water?(z<-.38?"#275b66":"#487f7e"):lava?"#dc7443":tile.biome==="alpine"&&z>(key==="world"?1.2:2.65)?"#dedfd3":land[Math.min(2,Math.floor(shade*3))];
      polygon(screen,hue);
      if(!water&&!lava){
        const slope=heights[0]+heights[1]-heights[2]-heights[3];
        if(Math.abs(slope)>.19)polygon(screen,slope>0?"#f1d7a026":"#19251f2b");
      }
      if(water&&shade>(key==="world"?.95:.7)){
        const [px,py]=project(x+.5,y+.5,.015);
        ctx.strokeStyle="#c2dbcd68"; ctx.lineWidth=1;
        ctx.beginPath();ctx.moveTo(px-scale*.24,py);ctx.lineTo(px+scale*.23,py);ctx.stroke();
      }
      const forest=key==="jungle"?.27:key==="alpine"?.90:key==="river"?.88:.96;
      if(key!=="world"&&!water&&!lava&&shade>forest&&z<2.1&&key!=="desert"&&key!=="volcano"){
        const [px,py]=project(x+.5,y+.5,z+.1);
        ctx.fillStyle="#23362984";ctx.beginPath();ctx.ellipse(px+scale*.13,py,scale*.21,scale*.09,0,0,2*Math.PI);ctx.fill();
        ctx.fillStyle=key==="jungle"?"#527447":"#687a4e";ctx.beginPath();
        ctx.ellipse(px,py-scale*.19,scale*.19,scale*.23,0,0,2*Math.PI);ctx.fill();
      }
    }
    if (key==="world") {
      for (const marker of markers.children) {
        const [x,y]=SITES[marker.dataset.region];
        const [left,top]=project(x,y,Math.max(0,worldTerrain(x,y).z)+.2);
        marker.style.left=left+"px";
        marker.style.top=top+"px";
      }
    }

  }

  function select(region) {
    key=region;tiles=regionMesh(key);
    zoom=1;panX=0;panY=0;
    markers.hidden=key!=="world";
    document.querySelector("#region-title").textContent=REGIONS[key][0];
    document.querySelector("#region-info").textContent=REGIONS[key][1];
    canvas.setAttribute("aria-label",REGIONS[key][0]+" terrain model");
    play.hidden=key!=="river";
    for(const button of list.children)button.setAttribute("aria-pressed",String(button.dataset.region===key));
    draw();
  }

  const shortNames = {
    world:"World overview",river:"River valley",jungle:"Jungle",volcano:"Volcano",ocean:"Ocean & coast",
    hills:"Hills",plateau:"Plateau",desert:"Desert",lake:"Lakes",wetland:"Wetlands",
    grassland:"Grasslands",alpine:"Mountains",
  };
  Object.keys(REGIONS).forEach((region)=>{
    const button=document.createElement("button");
    button.dataset.region=region;button.textContent=shortNames[region];
    button.onclick=()=>select(region);
    list.append(button);
    if (region==="world") return;
    const marker=document.createElement("button");
    marker.dataset.region=region;
    marker.setAttribute("aria-label",shortNames[region]);
    marker.title=shortNames[region];
    marker.onclick=()=>select(region);
    markers.append(marker);
  });
  document.querySelector("#zoom-in").onclick=()=>changeZoom(1.25);
  document.querySelector("#zoom-out").onclick=()=>changeZoom(.8);
  document.querySelector("#reset-view").onclick=()=>{rotation=0;zoom=1;panX=0;panY=0;draw();};
  document.querySelector("#rotate").onclick=()=>{rotation+=Math.PI/2;draw();};
  document.querySelector("#projection").onclick=(event)=>{
    perspective=!perspective;
    event.currentTarget.textContent=perspective?"2.5D view":"3D view";
    event.currentTarget.setAttribute("aria-pressed",String(perspective));
    draw();
  };
  new ResizeObserver(scheduleDraw).observe(canvas);
  select(key);
}
