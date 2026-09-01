import { decorationFollowsRamp } from "./ramp-align.js";

const DIR_CW = { north: "east", east: "south", south: "west", west: "north" };
const DIR_CCW = { north: "west", west: "south", south: "east", east: "north" };

export function isSquareMap(map) {
  return Number(map.rows) === Number(map.cols) && map.rows > 0;
}

export function rotateCell(row, col, size, clockwise) {
  return clockwise
    ? { row: col, col: size - 1 - row }
    : { row: size - 1 - col, col: row };
}

function remapCell(entry, size, clockwise) {
  const next = rotateCell(entry.row, entry.col, size, clockwise);
  entry.row = next.row;
  entry.col = next.col;
}

function remapDir(entry, clockwise) {
  if (typeof entry.dir !== "string") return;
  const mapped = (clockwise ? DIR_CW : DIR_CCW)[entry.dir];
  if (mapped) entry.dir = mapped;
}

function rampAt(map, row, col) {
  if (!Array.isArray(map.ramps)) return null;
  return map.ramps.find((ramp) => ramp.row === row && ramp.col === col) || null;
}

function remapDecorationYaw(entry, map, clockwise) {
  if (typeof entry.rotation !== "number") return;
  if (decorationFollowsRamp(entry, rampAt(map, entry.row, entry.col))) return;
  const delta = clockwise ? 90 : -90;
  entry.rotation = ((entry.rotation + delta) % 360 + 360) % 360;
}

function remapDecorationNudge(entry, clockwise) {
  const east = Number(entry.nudge_e) || 0;
  const north = Number(entry.nudge_n) || 0;
  if (!east && !north) return;
  if (clockwise) {
    entry.nudge_e = north;
    entry.nudge_n = -east;
  } else {
    entry.nudge_e = -north;
    entry.nudge_n = east;
  }
  if (!entry.nudge_e) delete entry.nudge_e;
  if (!entry.nudge_n) delete entry.nudge_n;
}

export function rotateMap(map, clockwise = true) {
  if (!isSquareMap(map) || !Array.isArray(map.terrain)) return false;
  const n = map.rows;
  const next = Array.from({ length: n }, () => Array(n).fill(0));
  for (let row = 0; row < n; row++) {
    for (let col = 0; col < n; col++) {
      const dest = rotateCell(row, col, n, clockwise);
      next[dest.row][dest.col] = map.terrain[row][col];
    }
  }
  map.terrain = next;

  for (const list of [map.mobs, map.walkways, map.gaps, map.npcs, map.lights]) {
    if (!Array.isArray(list)) continue;
    for (const entry of list) remapCell(entry, n, clockwise);
  }
  if (Array.isArray(map.ramps)) {
    for (const entry of map.ramps) {
      remapCell(entry, n, clockwise);
      remapDir(entry, clockwise);
    }
  }
  if (Array.isArray(map.blocked_edges)) {
    for (const entry of map.blocked_edges) {
      remapCell(entry, n, clockwise);
      remapDir(entry, clockwise);
    }
  }
  if (Array.isArray(map.decorations)) {
    for (const entry of map.decorations) {
      remapCell(entry, n, clockwise);
      remapDecorationYaw(entry, map, clockwise);
      remapDecorationNudge(entry, clockwise);
    }
  }
  if (map.combat_spawns) {
    for (const side of ["player", "enemy"]) {
      const list = map.combat_spawns[side];
      if (!Array.isArray(list)) continue;
      for (const entry of list) remapCell(entry, n, clockwise);
    }
  }
  return true;
}
