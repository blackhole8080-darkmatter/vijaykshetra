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

function pitchedRoof(x,y,w,d,eave,rise) {
  const [l,r,f,b]=[x-w/2,x+w/2,y-d/2,y+d/2];
  const front=project(r,y,eave+rise), back=project(l,y,eave+rise);
  polygon([project(l,b,eave),project(r,b,eave),front,back],"#a9593c","#73432e");
  polygon([project(l,f,eave),project(r,f,eave),front,back],"#cd8452","#73432e");
  polygon([project(r,f,eave),project(r,b,eave),front],"#b47552","#73432e");
  artLine([back,front],"#e0a16c",1.3);
}

function drawGranary(x,y) {
  const masonry=["#977454","#b69069"];
  slab(x,y,.94,.87,.13,"#d4ba91",masonry);
  slab(x,y,.78,.70,.38,"#c4a682",masonry,.13);
  pitchedRoof(x,y,.92,.84,.51,.29);
  for (const offset of [-.25,.25]) {
    const [a,b]=project(x+offset,y+.36,.34);
    polygon([[a-4,b+4],[a-4,b-4],[a+4,b-4],[a+4,b+4]],"#533926");
  }
  slab(x-.26,y+.41,.18,.13,.14,"#d7ad71",["#9a7046","#af8757"],.02);
  slab(x+.06,y+.46,.17,.13,.13,"#d7ad71",["#9a7046","#af8757"],.01);
}

function drawFarm(x,y,seconds) {
  polygon([project(x-.42,y-.40,.01),project(x+.42,y-.40,.01),project(x+.42,y+.40,.01),project(x-.42,y+.40,.01)],"#8f7549","#b29b6b");
  for (let row=-3;row<=3;row++) {
    const offset=row*.10;
    artLine([project(x-.36,y+offset,.018),project(x+.36,y+offset,.018)],row%2?"#bba65d":"#a69451",2);
    for (let plant=-2;plant<=2;plant++) {
      const sway=Math.sin(seconds*2+row+plant)*.015;
      artLine([project(x+plant*.14,y+offset,.02),project(x+plant*.14+sway,y+offset,.065)],"#d2b968",1);
    }
  }
}

function drawDwelling(x,y) {
  slab(x,y,.49,.43,.28,"#c6a37b",["#95744f","#ac8c68"]);
  pitchedRoof(x,y,.58,.54,.27,.15);
  const [a,b]=project(x,y+.22,.13);
  polygon([[a-3,b+4],[a-3,b-4],[a+4,b-4],[a+4,b+4]],"#67462f");
}

function roundBastion(x,y) {
  const count=16;
  const ring=(radius,z)=>Array.from({length:count},(_,index)=>{
    const angle=index*2*Math.PI/count;
    return project(x+radius*Math.cos(angle),y+radius*Math.sin(angle),z);
  });
  const base=ring(.47,.20), rim=ring(.44,.67);
  const walls=base.map((point,index)=>({index,depth:(point[1]+base[(index+1)%count][1])/2}));
  walls.sort((a,b)=>a.depth-b.depth);
  for (const {index} of walls) {
    const next=(index+1)%count;
    const shade=["#92523c","#a96346","#b57555","#a15b41"][Math.floor(index/4)];
    polygon([base[index],base[next],rim[next],rim[index]],shade);
  }
  polygon(rim,"#cc936b","#e1a97b");
  for (let index=0;index<count;index+=2) {
    const angle=index*2*Math.PI/count;
    slab(x+.35*Math.cos(angle),y+.35*Math.sin(angle),.12,.12,.13,"#d4a074",["#96553d","#b47352"],.65);
  }
}

function drawRampart(x,y,tower) {
  const stone=["#995e46","#b77c58"];
  slab(x,y,.98,.98,.30,"#cd956c",stone);
  if (tower) {
    roundBastion(x,y);
    return;
  }
  for (const [dx,dy] of [[-.35,-.35],[-.35,.35],[.35,-.35],[.35,.35]]) {
    slab(x+dx,y+dy,.14,.14,.13,"#dfae82",stone,.32);
  }
  for (let line=1;line<=2;line++) {
    const z=line*.10;
    artLine([project(x-.48,y+.495,z),project(x+.48,y+.495,z)],"#715940",.8);
    artLine([project(x+.495,y-.48,z),project(x+.495,y+.48,z)],"#715940",.8);
  }
}

function drawMarket(x,y) {
  const wood=["#805a39","#ac7b4e"];
  for (const offset of [-.22,.22]) {
    const stallX=x+offset;
    slab(stallX,y,.31,.43,.09,"#b58a54",wood,.10);
    for (const side of [-.15,.15]) {
      artLine([project(stallX+side,y-.18,0),project(stallX+side,y-.18,.40)],"#715137",1.4);
      artLine([project(stallX+side,y+.18,0),project(stallX+side,y+.18,.40)],"#715137",1.4);
    }
    for (let stripe=0;stripe<4;stripe++) {
      const left=stallX-.18+stripe*.09, right=left+.09;
      polygon([project(left,y-.23,.41),project(right,y-.23,.41),project(right,y+.23,.34),project(left,y+.23,.34)],stripe%2?"#dcaa62":"#a54e3e");
    }
    const [a,b]=project(stallX,y+.22,.15);
    artOval(a,b,3.8,3.1,"#e4be76");
  }
}

function groundGrain(x,y,road) {
  for (let fleck=0;fleck<8;fleck++) {
    const a=((x*43+y*73+fleck*37)%89)/100-.44;
    const b=((x*79+y*31+fleck*53)%83)/100-.41;
    const [px,py]=project(x+a,y+b,.008);
    const tone=road ? ["#b8a38267","#64533855"] : ["#b9ad685d","#3e513f69"];
    artOval(px,py,1+fleck%3,.65+fleck%2*.25,tone[fleck%2]);
  }
}

function riverDetail(x,y,seconds) {
  for (const bank of [-1,1]) {
    const edge=x+bank*.48;
    artLine([project(edge,y-.49,-.05),project(edge-bank*.045,y+.08,-.05),project(edge,y+.49,-.05)],"#bdac7a9c",2.4);
    artLine([project(edge-bank*.095,y-.49,-.059),project(edge-bank*.135,y+.08,-.059),project(edge-bank*.095,y+.49,-.059)],"#81a59b8c",1.3);
  }
  for (let streak=0;streak<3;streak++) {
    const stream=-.24+streak*.24;
    const drift=((seconds*.28+y*.17+streak*.31)%1)*.68-.34;
    artLine([project(x+stream,y+drift-.12,-.06),project(x+stream+.018,y+drift+.04,-.06),project(x+stream,y+drift+.12,-.06)],streak===1?"#c8d1a493":"#7dbfb1b2",streak===1?1.8:1);
  }
}

function drawTree(x,y,seconds) {
  const shape=(x*19+y*13)%5;
  const [a,b]=project(x,y,0);
  const canopy=project(x,y,.51+shape*.035);
  artOval(a+9,b+3,16+shape,6,"#232e2370");
  artLine([[a,b],project(x+.02,y,.35),canopy],"#614a32",3.3);
  const drift=Math.sin(seconds*1.6+x+y)*1.5;
  const crown=[[-9,2,9,7],[-2,-6,10,9],[7,1,11,8],[0,6,12,8],[0,-3,9,7]];
  const palette=["#47543a","#6f7745","#586b43","#3e5239","#8a894e"];
  crown.forEach(([dx,dy,w,h],i)=>artOval(canopy[0]+dx+drift,canopy[1]+dy,w+shape*.3,h,palette[i]));
  artOval(canopy[0]-3+drift,canopy[1]-7,5.5,2,"#b5a56b8c");
}

function drawTimberBridge(x,y,open) {
  const wood=["#79513c","#a4744d"];
  for (const side of [-.42,.42]) {
    slab(x+side,y,.24,.74,.15,"#b69b76",["#87735a","#a68d6e"]);
  }
  if (!open) {
    for (const side of [-1,1]) for (let plank=0;plank<3;plank++) {
      slab(x+side*(.46-plank*.065),y+plank*.055,.08,.51-plank*.09,.045,"#b88758",wood,.13-plank*.026);
    }
    return;
  }
  slab(x,y,1.14,.65,.10,"#9f704c",wood,.06);
  for (let plank=-5;plank<=5;plank++) {
    const position=x+plank*.097;
    artLine([project(position,y-.32,.164),project(position,y+.32,.164)],plank%2?"#67462f":"#d6a674",1.25);
  }
  for (const side of [-.32,.32]) {
    for (const post of [-.48,-.16,.16,.48]) slab(x+post,y+side,.045,.045,.14,"#d1a172",wood,.14);
    artLine([project(x-.50,y+side,.26),project(x+.50,y+side,.26)],"#e0ac76",2.3);
  }
}
