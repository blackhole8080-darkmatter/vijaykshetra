"use strict";

const WIDTH = 13;
const HEIGHT = 9;
const BRIDGE = [6, 2];
const FORD = [6, 6];
const DEPOT = [1, 4];
const MARKET = [2, 4];
const FORT = [11, 4];
const BRIDGE_DEADLINE = 5;
const MISSION_LIMIT = 40;
const MANIFESTS = {
  balanced: { water: 18, grain: 12, timber: 2 },
  water: { water: 30, grain: 4, timber: 0 },
  timber: { water: 10, grain: 8, timber: 6 },
};

function same(a, b) { return a[0] === b[0] && a[1] === b[1]; }
function distance(a, b) { return Math.abs(a[0] - b[0]) + Math.abs(a[1] - b[1]); }

function newMission() {
  return {
    phase: "planning", turn: 0, bridge: true, integrity: 5, treasury: 6,
    fort: { water: 21, grain: 21 },
    timber: 3, haulers: 1, repairProgress: 0, unloadProgress: 0,
    manifest: "balanced", marketGrain: 0, patronContract: false,
    route: "bridge", checkpoint: false, dispatched: false,
    engineer: { at: [4, 2], target: [4, 2] },
    guard: { at: [9, 4], target: [9, 4] },
    convoy: { at: [...DEPOT], crossed: false, fordDelay: 0 },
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

function marketDeal(mission, deal) {
  if (mission.phase !== "planning") return false;
  if (deal === "grain" && !mission.marketGrain && mission.treasury >= 3) {
    mission.treasury -= 3;
    mission.marketGrain = 6;
    mission.event = "The market added six grain to the ox cart.";
    return true;
  }
  if (deal === "patron" && !mission.patronContract) {
    mission.patronContract = true;
    mission.treasury += 3;
    mission.event = "The patron paid three coins. Mitra’s carpenters are committed until turn eight.";
    return true;
  }
  return false;
}

function advance(mission) {
  if (mission.phase !== "running") return;
  mission.turn++;
  mission.fort.water--;
  mission.fort.grain--;
  if (mission.turn === BRIDGE_DEADLINE) {
    mission.bridge = false;
    mission.event = "The bridge is out. Send the carpenters to the west end of the bridge or switch to the ford.";
  }
  const carpenterBusy = mission.patronContract && mission.turn < 8;
  for (const squad of [mission.engineer,mission.guard]) {
    if (squad === mission.engineer && carpenterBusy) continue;
    const [next] = path(squad.at,squad.target,mission.bridge);
    if (next) squad.at = next;
  }
  if (!carpenterBusy && !mission.bridge && same(mission.engineer.at,[5,2]) && mission.timber >= 2) {
    mission.repairProgress++;
    if (mission.repairProgress === 2) {
      mission.timber -= 2;
      mission.bridge = true;
      mission.event = "The carpenters reopened the timber bridge.";
    } else {
      mission.event = "The carpenters are repairing the bridge.";
    }
  } else {
    mission.repairProgress = 0;
  }
  if (mission.dispatched) {
    const crossing = mission.route === "bridge" ? BRIDGE : FORD;
    if (mission.convoy.crossed || mission.route === "ford" || mission.bridge) {
      const destination = mission.convoy.crossed ? FORT : crossing;
      const [next] = path(mission.convoy.at,destination,mission.bridge);
      if (mission.convoy.fordDelay > 0) {
        mission.convoy.fordDelay--;
      } else if (next) {
        mission.convoy.at = next;
        if (same(next, crossing)) {
          mission.convoy.crossed = true;
          if (same(crossing, FORD)) mission.convoy.fordDelay = 2;
        }
      }
    }
  }
  if ([10,16,24,32].includes(mission.turn)) {
    const covered = distance(mission.guard.at,FORT) <= 1;
    mission.integrity -= covered || mission.checkpoint ? 1 : 2;
    mission.event = covered ? "The guard held the fort road." : "The fort took damage. Move the guard closer to the delivery point.";
  }
  if (mission.integrity > 0 && mission.dispatched && same(mission.convoy.at, FORT)) {
    mission.unloadProgress += mission.haulers;
    mission.event = "Porters are unloading the ox cart at the fort.";
    if (mission.unloadProgress >= 5) {
      const cargo = MANIFESTS[mission.manifest];
      mission.fort.water += cargo.water;
      mission.fort.grain += cargo.grain + mission.marketGrain;
      mission.timber += cargo.timber;
      if (mission.fort.water >= 12 && mission.fort.grain >= 10) {
        mission.phase = "won";
        mission.event = "Supplies secured. The fort has enough water and grain to hold.";
        return;
      }
      mission.phase = "lost";
      mission.event = "The cart arrived, but it carried too little to restock the fort.";
      return;
    }
  }
  if (mission.integrity <= 0 || mission.turn >= MISSION_LIMIT || mission.fort.water <= 0 || mission.fort.grain <= 0) {
    mission.phase = "lost";
    mission.event = mission.fort.water <= 0 || mission.fort.grain <= 0
      ? "The fort ran out of provisions before the cart could unload."
      : "The supply window closed. Try another crossing or guard position.";
  }
}

if (typeof module !== "undefined") module.exports = { newMission, path, advance, order, marketDeal, BRIDGE, FORD, DEPOT, FORT };
