"use strict";

const UNIT_NAMES = {
  engineer: "Mitra · Carpenters",
  guard: "Vīra · Fort guards",
  convoy: "Ox cart",
};
const UNIT_COLORS = {
  engineer: ["#6cbfa9","#34776c"],
  guard: ["#bd7260","#743d3b"],
  porter: ["#d9b477","#9b754a"],
};

function artLine(points, color, width) {
  ink.beginPath();
  points.forEach(([x,y],index) => index ? ink.lineTo(x,y) : ink.moveTo(x,y));
  ink.strokeStyle = color;
  ink.lineWidth = width;
  ink.lineCap = "round";
  ink.stroke();
  ink.lineWidth = 1;
}

function artOval(x,y,rx,ry,color) {
  ink.beginPath();
  ink.ellipse(x,y,rx,ry,0,0,Math.PI*2);
  ink.fillStyle = color;
  ink.fill();
}

function actorShadow(x,y,radius,elevation) {
  const [a,b] = project(x,y,elevation);
  artOval(a+3,b+2,radius,radius*.43,"#1b241c70");
}

function drawPerson(x,y,z,role,phase,moving,facing,working=false) {
  const [u,v] = facing;
  const stride = moving ? Math.sin(phase)*.09 : 0;
  const bob = moving ? Math.abs(Math.sin(phase))*.03 : 0;
  const [light,dark] = UNIT_COLORS[role];
  actorShadow(x,y,6,z);
  for (const side of [-1,1]) {
    const sx = x-v*side*.043, sy = y+u*side*.043;
    artLine([project(sx,sy,z+.13+bob),project(sx+u*stride*side,sy+v*stride*side,z+.01)],"#533927",2.5);
    const reach=working ? .12+Math.sin(phase)*.05 : -stride*side;
    artLine([project(sx,sy,z+.25+bob),project(sx+u*reach,sy+v*reach,z+.18+bob)],"#b78158",2);
  }
  slab(x,y,.115,.115,.15,light,[dark,light],z+.10+bob);
  const [a,b] = project(x,y,z+.30+bob);
  artOval(a,b,3.8,4.2,"#b78057");
  artOval(a,b-2,4.1,2.1,role==="guard"?"#dbb983":"#eccea3");
  if (role==="guard") {
    const [sx,sy]=project(x-v*.10,y+u*.10,z+.17+bob);
    artOval(sx,sy,4.8,6.1,"#905646");
    artOval(sx,sy,1.3,1.4,"#e6be83");
  }
}

function drawCart({x,y,facing,moving,phase},z) {
  const [u,v] = facing;
  actorShadow(x,y,19,z);
  slab(x-u*.12,y-v*.12,.43,.32,.11,"#a77b51",["#795736","#98714b"],z+.07);
  slab(x-u*.16,y-v*.16,.28,.23,.12,"#d4ad72",["#8b704b","#a58054"],z+.17);
  for (const side of [-1,1]) {
    const [a,b] = project(x-u*.12-v*side*.18,y-v*.12+u*side*.18,z+.086);
    artOval(a,b,5.4,6.3,"#503324");
    artOval(a,b,4.2,5.1,"#a37b52");
    for (let spoke=0;spoke<4;spoke++) {
      const angle = spoke*Math.PI/2+phase;
      artLine([[a,b],[a+Math.cos(angle)*4.1,b+Math.sin(angle)*4.9]],"#5b3e2d",1.3);
    }
    const oxX=x+u*.33-v*side*.075, oxY=y+v*.33+u*side*.075;
    const stride=moving?Math.sin(phase+side)*.055:0;
    for (const foot of [-1,1]) {
      const legX=oxX+u*foot*.07, legY=oxY+v*foot*.07;
      artLine([project(legX,legY,z+.09),project(legX+u*stride*foot,legY+v*stride*foot,z)],"#715944",2);
    }
    slab(oxX,oxY,.14+Math.abs(u)*.10,.14+Math.abs(v)*.10,.10,"#e2cb9e",["#a88a64","#c0a27a"],z+.07);
    const head=[oxX+u*.14,oxY+v*.14];
    slab(...head,.075,.075,.08,"#e7d4af",["#a78964","#bda17d"],z+.10);
    artLine([project(head[0]-v*.055,head[1]+u*.055,z+.21),project(...head,z+.17),project(head[0]+v*.055,head[1]-u*.055,z+.21)],"#f2dfb6",1.3);
  }
}

function drawFlag(x,y,z,seconds,color) {
  artLine([project(x,y,z),project(x,y,z+.42)],"#604837",1.7);
  const wave = Math.sin(seconds*4+x)*.06;
  polygon([project(x,y,z+.41),project(x+.22,y+wave,z+.35),project(x+.38,y-wave,z+.31),project(x+.21,y+wave,z+.24),project(x,y,z+.24)],color,"#644232");
}

function drawFortDetail(x,y) {
  const stone=["#947457","#ad8a67"];
  for (const [dx,dy] of [[-.35,-.35],[-.35,.35],[.35,-.35],[.35,.35]]) {
    slab(x+dx,y+dy,.11,.11,.15,"#d4b68c",stone,.43);
  }
  const [a,b]=project(x,y+.35,.27);
  polygon([[a-7,b+8],[a-7,b-1],[a,b-7],[a+7,b-1],[a+7,b+8]],"#503a2c");
}
