const TILE_SIZE = 1.0;
const HEIGHT_STEP = 0.5;

export function decorationFollowsRamp(entry, ramp) {
  if (!ramp) return false;
  if (entry?.model === "water") return true;
  return (entry?.layer || "prop") === "floor";
}

export function rampSurfacePose(ramp, yawDeg = 0, scale = 1) {
  const s = scale > 0 ? scale : 1;
  const yaw = ((yawDeg || 0) * Math.PI) / 180;
  if (!ramp) {
    return { x: 0, y: yaw, z: 0, sx: s, sy: s, sz: s, yawAfter: 0 };
  }
  const angle = Math.atan2((ramp.to - ramp.from) * HEIGHT_STEP, TILE_SIZE);
  const stretch = 1 / Math.max(Math.cos(angle), 0.15);
  let x = 0;
  let z = 0;
  let sx = s;
  let sz = s;
  switch (ramp.dir) {
    case "west":
      z = -angle;
      sx = s * stretch;
      break;
    case "south":
      x = -angle;
      sz = s * stretch;
      break;
    case "north":
      x = angle;
      sz = s * stretch;
      break;
    default:
      z = angle;
      sx = s * stretch;
      break;
  }
  return { x, y: 0, z, sx, sy: s, sz, yawAfter: yaw };
}

export function applyRampSurfacePose(object, pose, water = false) {
  if (water) {
    object.rotation.set(-Math.PI / 2 + pose.x, pose.y, pose.z);
  } else {
    object.rotation.set(pose.x, pose.y, pose.z);
  }
  object.scale.set(pose.sx, pose.sy, pose.sz);
  if (pose.yawAfter) object.rotateY(pose.yawAfter);
}
