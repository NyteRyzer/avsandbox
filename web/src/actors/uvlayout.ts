// A costume UV set for any Mixamo body: an orthographic front view in the left
// half of the atlas and a back view in the right half, taken in the bind pose
// (a T-pose). Every body gets the same kind of layout, so the costume painter
// works from bone landmarks instead of each model's own UVs. Triangles are
// assigned whole to the front or the back (by face normal); vertices on the
// boundary are duplicated so no triangle stretches across the atlas.
import { Mat4, Vec3 } from 'playcanvas';
import type { Gltf } from './gltf';

export interface BodyPrimitive {
  node: string;
  material: string;
  positions: Float32Array;
  normals: Float32Array;
  uv0: Float32Array | null;
  uv1: Float32Array;
  joints: Float32Array;
  weights: Float32Array;
  indices: Uint32Array;
}

export interface UvLayout {
  /** Atlas size the painter should use (2:1, front | back). */
  width: number;
  height: number;
  /** Where each bone's bind position lands, in 0..1 atlas coordinates (v down). */
  landmarks: Record<string, { front: [number, number]; back: [number, number] }>;
  /** Metres per atlas unit vertically, to size painted features. */
  metresPerV: number;
  primitives: BodyPrimitive[];
}

const MARGIN = 0.01;

export function projectionLayout(g: Gltf): UvLayout {
  const json = g.json;
  const skin = json.skins![0];
  const ibm = g.accessor(skin.inverseBindMatrices!).data;
  const bind = new Map<string, Vec3>();
  skin.joints.forEach((j, k) => {
    const m = new Mat4();
    m.data.set(ibm.subarray(k * 16, k * 16 + 16));
    bind.set(json.nodes[j].name ?? '', m.invert().getTranslation());
  });
  const at = (b: string) => bind.get('mixamorig:' + b)!;
  const hips = at('Hips');
  const up = new Vec3().sub2(at('Head'), hips).normalize();
  const left = new Vec3().sub2(at('LeftArm'), at('RightArm'));
  left.sub(up.clone().mulScalar(left.dot(up))).normalize();
  const fwd = new Vec3().cross(left, up).normalize();

  const lat = (p: Vec3) => new Vec3().sub2(p, hips).dot(left);
  const vert = (p: Vec3) => new Vec3().sub2(p, hips).dot(up);

  // Gather skinned primitives first to find the extents.
  const raw: { node: string; material: string; prim: (typeof json.meshes)[0]['primitives'][0] }[] = [];
  json.nodes.forEach((n) => {
    if (n.mesh === undefined || n.skin === undefined) return;
    for (const prim of json.meshes[n.mesh].primitives) {
      raw.push({ node: n.name ?? '', material: json.materials?.[prim.material ?? -1]?.name ?? '', prim });
    }
  });
  let aMin = Infinity, aMax = -Infinity, bMin = Infinity, bMax = -Infinity;
  const tmp = new Vec3();
  for (const r of raw) {
    const pos = g.accessor(r.prim.attributes.POSITION).data;
    for (let i = 0; i < pos.length; i += 3) {
      tmp.set(pos[i], pos[i + 1], pos[i + 2]);
      const a = lat(tmp), b = vert(tmp);
      aMin = Math.min(aMin, a); aMax = Math.max(aMax, a); bMin = Math.min(bMin, b); bMax = Math.max(bMax, b);
    }
  }
  const aR = aMax - aMin, bR = bMax - bMin;
  const span = 1 - 2 * MARGIN;
  const uvOf = (p: Vec3, front: boolean): [number, number] => {
    const fa = (lat(p) - aMin) / aR;
    const fb = (bMax - vert(p)) / bR;
    const u = front ? MARGIN * 0.5 + fa * span * 0.5 : 0.5 + MARGIN * 0.5 + (1 - fa) * span * 0.5;
    return [u, MARGIN + fb * span];
  };

  const primitives: BodyPrimitive[] = raw.map((r) => {
    const A = r.prim.attributes;
    const pos = g.accessor(A.POSITION).data;
    const nor = g.accessor(A.NORMAL).data;
    const uv0 = A.TEXCOORD_0 !== undefined ? g.accessor(A.TEXCOORD_0).data : null;
    const jo = g.accessor(A.JOINTS_0).data;
    const we = g.accessor(A.WEIGHTS_0).data;
    const count = pos.length / 3;
    const idx = r.prim.indices !== undefined ? g.accessor(r.prim.indices).data : Float32Array.from({ length: count }, (_, i) => i);
    // side[v]: 0 unassigned, 1 front, 2 back; twin[v]: the duplicate for the other side.
    const side = new Uint8Array(count);
    const outPos: number[] = [], outNor: number[] = [], outUv0: number[] = [], outUv1: number[] = [], outJ: number[] = [], outW: number[] = [];
    const slot = new Int32Array(count * 2).fill(-1);
    const indices = new Uint32Array(idx.length);
    const emit = (v: number, front: boolean) => {
      const key = v * 2 + (front ? 0 : 1);
      if (slot[key] >= 0) return slot[key];
      const k = outPos.length / 3;
      slot[key] = k;
      side[v] |= front ? 1 : 2;
      tmp.set(pos[v * 3], pos[v * 3 + 1], pos[v * 3 + 2]);
      outPos.push(tmp.x, tmp.y, tmp.z);
      outNor.push(nor[v * 3], nor[v * 3 + 1], nor[v * 3 + 2]);
      if (uv0) outUv0.push(uv0[v * 2], uv0[v * 2 + 1]);
      outUv1.push(...uvOf(tmp, front));
      outJ.push(jo[v * 4], jo[v * 4 + 1], jo[v * 4 + 2], jo[v * 4 + 3]);
      outW.push(we[v * 4], we[v * 4 + 1], we[v * 4 + 2], we[v * 4 + 3]);
      return k;
    };
    for (let t = 0; t < idx.length; t += 3) {
      let d = 0;
      for (let c = 0; c < 3; c++) {
        const v = idx[t + c];
        d += nor[v * 3] * fwd.x + nor[v * 3 + 1] * fwd.y + nor[v * 3 + 2] * fwd.z;
      }
      const front = d >= 0;
      for (let c = 0; c < 3; c++) indices[t + c] = emit(idx[t + c], front);
    }
    return {
      node: r.node, material: r.material,
      positions: Float32Array.from(outPos), normals: Float32Array.from(outNor),
      uv0: uv0 ? Float32Array.from(outUv0) : null, uv1: Float32Array.from(outUv1),
      joints: Float32Array.from(outJ), weights: Float32Array.from(outW), indices,
    };
  });

  const landmarks: UvLayout['landmarks'] = {};
  for (const [name, p] of bind) landmarks[name] = { front: uvOf(p, true), back: uvOf(p, false) };
  return { width: 1024, height: 512, landmarks, metresPerV: bR / span, primitives };
}
