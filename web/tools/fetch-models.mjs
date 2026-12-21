// Downloads the three rigged Mixamo bodies from the three.js example assets.
import { writeFileSync, statSync } from 'node:fs';

const BASE = 'https://raw.githubusercontent.com/mrdoob/three.js/dev/examples/models/gltf/';
const dir = new URL('../public/models/bodies/', import.meta.url).pathname;
for (const name of ['Xbot.glb', 'Michelle.glb', 'Soldier.glb']) {
  const res = await fetch(BASE + name);
  if (!res.ok) throw new Error(`${name}: HTTP ${res.status}`);
  writeFileSync(dir + name, Buffer.from(await res.arrayBuffer()));
  const size = statSync(dir + name).size;
  if (size < 1e6) throw new Error(`${name}: only ${size} bytes`);
  console.log(name, (size / 1e6).toFixed(2), 'MB');
}
