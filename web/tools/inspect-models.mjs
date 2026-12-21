// Prints what each body glb holds: bones, clips, meshes, UV coverage and overlap.
import { readGlb } from './glb.mjs';

const dir = new URL('../public/models/bodies/', import.meta.url).pathname;
for (const name of ['Xbot.glb', 'Michelle.glb', 'Soldier.glb']) {
  const { json, accessor } = readGlb(dir + name);
  const skin = json.skins?.[0];
  const bones = skin ? skin.joints.map((j) => json.nodes[j].name) : [];
  console.log(`\n## ${name}`);
  console.log(`bones (${bones.length}): ${bones.slice(0, 8).join(', ')} ...`);
  console.log(`clips: ${(json.animations || []).map((a) => {
    let max = 0;
    for (const s of a.samplers) max = Math.max(max, json.accessors[s.input].max?.[0] ?? 0);
    return `${a.name} (${max.toFixed(2)}s)`;
  }).join(', ') || 'none'}`);
  console.log(`materials: ${(json.materials || []).map((m) => m.name + (m.pbrMetallicRoughness?.baseColorTexture ? '[tex]' : '')).join(', ')}`);
  console.log(`node scales: ${json.nodes.filter((n) => n.scale).map((n) => `${n.name}=${n.scale.map((x) => +x.toFixed(3)).join('/')}`).join(', ') || 'none'}`);
  for (const m of json.meshes) {
    for (const p of m.primitives) {
      const pos = json.accessors[p.attributes.POSITION];
      const h = pos.max[1] - pos.min[1];
      const verts = pos.count;
      let uvInfo = 'no TEXCOORD_0';
      if (p.attributes.TEXCOORD_0 !== undefined) {
        const uv = accessor(p.attributes.TEXCOORD_0).data;
        const idx = p.indices !== undefined ? accessor(p.indices).data.map((v) => v[0]) : uv.map((_, i) => i);
        let umin = 1e9, umax = -1e9, vmin = 1e9, vmax = -1e9;
        for (const [u, v] of uv) { umin = Math.min(umin, u); umax = Math.max(umax, u); vmin = Math.min(vmin, v); vmax = Math.max(vmax, v); }
        const G = 256, grid = new Uint16Array(G * G);
        for (let t = 0; t < idx.length; t += 3) {
          const tri = [uv[idx[t]], uv[idx[t + 1]], uv[idx[t + 2]]].map(([u, v]) => [((u % 1) + 1) % 1 * G, ((v % 1) + 1) % 1 * G]);
          const x0 = Math.floor(Math.min(...tri.map((p) => p[0]))), x1 = Math.ceil(Math.max(...tri.map((p) => p[0])));
          const y0 = Math.floor(Math.min(...tri.map((p) => p[1]))), y1 = Math.ceil(Math.max(...tri.map((p) => p[1])));
          const [a, b, c] = tri;
          const area = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1]);
          if (Math.abs(area) < 1e-9) continue;
          for (let y = Math.max(0, y0); y < Math.min(G, y1); y++) for (let x = Math.max(0, x0); x < Math.min(G, x1); x++) {
            const px = x + 0.5, py = y + 0.5;
            const w0 = ((b[0] - px) * (c[1] - py) - (c[0] - px) * (b[1] - py)) / area;
            const w1 = ((c[0] - px) * (a[1] - py) - (a[0] - px) * (c[1] - py)) / area;
            if (w0 >= 0 && w1 >= 0 && w0 + w1 <= 1) grid[y * G + x]++;
          }
        }
        let covered = 0, multi = 0;
        for (const g of grid) { if (g) covered++; if (g > 1) multi++; }
        uvInfo = `uv u[${umin.toFixed(2)},${umax.toFixed(2)}] v[${vmin.toFixed(2)},${vmax.toFixed(2)}], coverage ${(covered / G / G * 100).toFixed(1)}%, overlap ${(multi / Math.max(1, covered) * 100).toFixed(1)}% of covered`;
      }
      console.log(`mesh ${m.name}: ${verts} verts, local height ${h.toFixed(3)}, material ${json.materials?.[p.material]?.name}, ${uvInfo}`);
    }
  }
}
