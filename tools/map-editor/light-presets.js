export const LIGHT_PRESETS = {
  torch: { id: "torch", label: "Torch", color: "#ff9e4d", energy: 3.2, range: 7 },
  lantern: { id: "lantern", label: "Lantern", color: "#ffd89a", energy: 2.4, range: 6 },
  cool: { id: "cool", label: "Cool", color: "#8cb4ff", energy: 2.0, range: 8 },
};

export const LIGHT_LIFT_STEP = 0.1;
export const LIGHT_LIFT_MIN = -2;
export const LIGHT_LIFT_MAX = 4;

export function clampLightLift(meters) {
  const n = Math.round(Number(meters) * 10) / 10;
  if (!Number.isFinite(n)) return 0;
  return Math.min(LIGHT_LIFT_MAX, Math.max(LIGHT_LIFT_MIN, n));
}

export function makeLightEntry(row, col, presetId, elevation = 0) {
  const preset = LIGHT_PRESETS[presetId] || LIGHT_PRESETS.torch;
  const entry = {
    row,
    col,
    color: preset.color,
    energy: preset.energy,
    range: preset.range,
  };
  const lift = clampLightLift(elevation);
  if (lift) entry.elevation = lift;
  return entry;
}
