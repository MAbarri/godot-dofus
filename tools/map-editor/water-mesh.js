import * as THREE from "three";

export const WATER_Y_OFFSET = 0.002;

let _waterMat = null;
const _waterGeo = new THREE.PlaneGeometry(1.0, 1.0);

function _getWaterMat() {
  if (_waterMat) return _waterMat;
  _waterMat = new THREE.MeshPhongMaterial({
    color: 0x3eb8c8,
    transparent: true,
    opacity: 0.82,
    shininess: 90,
    specular: 0xc8f4ff,
    depthWrite: true,
    side: THREE.DoubleSide,
    polygonOffset: true,
    polygonOffsetFactor: -8,
    polygonOffsetUnits: -8,
  });
  return _waterMat;
}

export function isWaterDecoration(entry) {
  return Boolean(entry) && entry.model === "water";
}

export function makeWaterMesh() {
  const mesh = new THREE.Mesh(_waterGeo, _getWaterMat());
  mesh.rotation.x = -Math.PI / 2;
  mesh.receiveShadow = true;
  mesh.castShadow = false;
  mesh.renderOrder = 6;
  mesh.frustumCulled = false;
  return mesh;
}

export function updateWater(time) {
  if (!_waterMat) return;
  const n = 0.5 + 0.5 * Math.sin(time * 1.5);
  _waterMat.color.setRGB(0.15 + 0.18 * n, 0.45 + 0.28 * n, 0.55 + 0.25 * n);
  _waterMat.opacity = 0.74 + 0.12 * n;
}
