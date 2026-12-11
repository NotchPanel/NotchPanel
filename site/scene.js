import * as THREE from "three";

const canvas = document.getElementById("stage");
const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
if (!canvas) throw new Error("missing stage");

const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
renderer.setClearColor(0x000000, 0);
renderer.outputColorSpace = THREE.SRGBColorSpace;

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(32, 1, 0.1, 40);
camera.position.set(0.15, 0.05, 4.5);

const root = new THREE.Group();
scene.add(root);

scene.add(new THREE.AmbientLight(0xffffff, 0.85));
const key = new THREE.DirectionalLight(0xffffff, 1.6);
key.position.set(-3, 4, 5);
scene.add(key);
const rim = new THREE.DirectionalLight(0xd6e4ff, 0.7);
rim.position.set(4, 1, -2);
scene.add(rim);

function notchShape() {
  const w = 2.7;
  const h = 0.46;
  const bulge = 0.16;
  const bottom = 0.2;
  const shape = new THREE.Shape();
  shape.moveTo(-w / 2, h / 2);
  shape.lineTo(w / 2, h / 2);
  shape.quadraticCurveTo(w / 2 + bulge, h / 2, w / 2 + bulge * 0.35, h / 2 - bulge);
  shape.lineTo(w / 2 - 0.04, -h / 2 + bottom);
  shape.quadraticCurveTo(w / 2 - 0.04, -h / 2, w / 2 - bottom, -h / 2);
  shape.lineTo(-w / 2, -h / 2);
  shape.lineTo(-w / 2, h / 2);
  return shape;
}

const bar = new THREE.Mesh(
  new THREE.ExtrudeGeometry(notchShape(), { depth: 0.16, bevelEnabled: true, bevelThickness: 0.02, bevelSize: 0.02, bevelSegments: 2 }),
  new THREE.MeshStandardMaterial({ color: 0x0a0a0c, roughness: 0.42, metalness: 0.2 })
);
bar.position.set(0.15, 1.05, 0);
root.add(bar);

const speaker = new THREE.Mesh(
  new THREE.SphereGeometry(0.07, 24, 16),
  new THREE.MeshStandardMaterial({ color: 0xf5f5f7, roughness: 0.35 })
);
speaker.position.set(1.15, 1.28, 0.2);
root.add(speaker);

const card = new THREE.Mesh(
  new THREE.PlaneGeometry(2.45, 1.62),
  new THREE.MeshStandardMaterial({ color: 0x1c1c1e, roughness: 0.45, metalness: 0.08 })
);
card.position.set(0.05, -0.15, 0.05);
card.rotation.x = -0.12;
root.add(card);

const photo = new THREE.Mesh(
  new THREE.PlaneGeometry(2.28, 1.42),
  new THREE.MeshBasicMaterial({ transparent: true })
);
photo.position.set(0.05, -0.12, 0.12);
photo.rotation.x = -0.12;
root.add(photo);

const shadow = new THREE.Mesh(
  new THREE.CircleGeometry(1.5, 40),
  new THREE.MeshBasicMaterial({ color: 0x000000, transparent: true, opacity: 0.08 })
);
shadow.rotation.x = -Math.PI / 2;
shadow.position.y = -1.15;
root.add(shadow);

function roundedShot(image) {
  const c = document.createElement("canvas");
  c.width = image.width;
  c.height = image.height;
  const g = c.getContext("2d");
  const radius = Math.min(c.width, c.height) * 0.08;
  g.beginPath();
  g.roundRect(0, 0, c.width, c.height, radius);
  g.clip();
  g.drawImage(image, 0, 0);
  const texture = new THREE.CanvasTexture(c);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = renderer.capabilities.getMaxAnisotropy();
  return texture;
}

const shot = new Image();
shot.onload = () => {
  photo.material.map = roundedShot(shot);
  photo.material.needsUpdate = true;
};
shot.src = "media/mixer.png";

const pointer = { x: 0, y: 0 };
addEventListener("pointermove", (event) => {
  pointer.x = event.clientX / innerWidth - 0.5;
  pointer.y = event.clientY / innerHeight - 0.5;
});

function fit() {
  const width = canvas.clientWidth || 600;
  const height = canvas.clientHeight || 640;
  camera.aspect = width / Math.max(height, 1);
  camera.updateProjectionMatrix();
  renderer.setSize(width, height, false);
}

function frame() {
  if (!reduced) {
    root.rotation.y += (pointer.x * 0.45 - root.rotation.y) * 0.06;
    root.rotation.x += (pointer.y * -0.18 - root.rotation.x) * 0.06;
    const bob = Math.sin(performance.now() / 1400) * 0.04;
    root.position.y = bob;
  }
  renderer.render(scene, camera);
}

fit();
new ResizeObserver(() => {
  fit();
  frame();
}).observe(canvas.parentElement);
try {
  frame();
  const stage = document.querySelector(".hero-stage");
  stage?.classList.add("is-live");
  stage?.querySelector(".fallback")?.setAttribute("hidden", "");
  if (!reduced) renderer.setAnimationLoop(frame);
} catch (error) {
  console.error(error);
}
