"use strict";

const WIDTH = 13;
const HEIGHT = 9;
const BRIDGE = [6, 2];
const FORD = [6, 6];
const DEPOT = [1, 4];
const FORT = [11, 4];
const BRIDGE_DEADLINE = 5;
const MISSION_LIMIT = 40;

function same(a, b) { return a[0] === b[0] && a[1] === b[1]; }
function distance(a, b) { return Math.abs(a[0] - b[0]) + Math.abs(a[1] - b[1]); }

function newMission() {
  return {
    phase: "planning", turn: 0, bridge: true, integrity: 5, supplies: 2,
    route: "bridge", checkpoint: false, dispatched: false,
    engineer: { at: [4, 2], target: [4, 2] },
    guard: { at: [9, 4], target: [9, 4] },
    convoy: { at: [...DEPOT], crossed: false },
    event: "The bridge is open. The ford remains available if it closes.",
  };
}

function path(start, end, bridge) {
  const frontier = [{ at: start, steps: [] }];
  const seen = new Set([start.join()]);
  for (let index = 0; index < frontier.length; index++) {
    const {at, steps} = frontier[index];
    if (same(at, end)) return steps;
    for (const [dx,dy] of [[1,0],[0,-1],[0,1],[-1,0]]) {
      const next = [at[0]+dx, at[1]+dy];
      if (next[0] < 0 || next[1] < 0 || next[0] >= WIDTH || next[1] >= HEIGHT) continue;
      if (next[0] === 6 && !same(next, FORD) && !(bridge && same(next, BRIDGE))) continue;
      if (seen.has(next.join())) continue;
      seen.add(next.join());
      frontier.push({at:next, steps:[...steps,next]});
    }
  }
  return [];
}

function order(mission, squad, at) {
  if (!["planning","running"].includes(mission.phase) || !["engineer","guard"].includes(squad)) return false;
  const [x,y] = at;
  if (!Number.isInteger(x) || !Number.isInteger(y) || x < 0 || y < 0 || x >= WIDTH || y >= HEIGHT || x === 6) return false;
  mission[squad].target = at;
  return true;
}

function advance(mission) {
  if (mission.phase !== "running") return;
  mission.turn++;
  if (mission.turn === BRIDGE_DEADLINE) {
    mission.bridge = false;
    mission.event = "The bridge is out. Send the engineer to the west abutment or switch to the ford.";
  }
  for (const squad of [mission.engineer,mission.guard]) {
    const [next] = path(squad.at,squad.target,mission.bridge);
    if (next) squad.at = next;
  }
  if (!mission.bridge && same(mission.engineer.at,[5,2]) && mission.supplies > 0) {
    mission.supplies--;
    mission.bridge = true;
    mission.event = "The engineer reopened the bridge using one supply crate.";
  }
  if (mission.dispatched) {
    const crossing = mission.route === "bridge" ? BRIDGE : FORD;
    if (mission.convoy.crossed || mission.route === "ford" || mission.bridge) {
      const destination = mission.convoy.crossed ? FORT : crossing;
      const [next] = path(mission.convoy.at,destination,mission.bridge);
      if (next) mission.convoy.at = next;
      if (same(mission.convoy.at,crossing)) mission.convoy.crossed = true;
    }
  }
  if ([10,16,24,32].includes(mission.turn)) {
    const covered = distance(mission.guard.at,FORT) <= 1;
    mission.integrity -= covered || mission.checkpoint ? 1 : 2;
    mission.event = covered ? "The guard held the fort road." : "The fort took damage. Move the guard closer to the delivery point.";
  }
  if (mission.integrity <= 0 || mission.turn >= MISSION_LIMIT) {
    mission.phase = "lost";
    mission.event = "The supply window closed. Restart and try another crossing or guard position.";
  } else if (mission.dispatched && same(mission.convoy.at,FORT)) {
    mission.phase = "won";
    mission.event = "Convoy delivered. The fort has enough supplies to hold.";
  }
}

if (typeof module !== "undefined") module.exports = { newMission, path, advance, order, BRIDGE, FORD, DEPOT, FORT };
