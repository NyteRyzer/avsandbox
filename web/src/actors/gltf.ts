// Minimal glTF-binary reader shared by the browser and the Node tests.

const COMP: Record<number, Float32ArrayConstructor | Uint8ArrayConstructor | Uint16ArrayConstructor | Uint32ArrayConstructor | Int8ArrayConstructor | Int16ArrayConstructor> = {
  5120: Int8Array, 5121: Uint8Array, 5122: Int16Array, 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array,
};
const SIZE: Record<string, number> = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };
const NORM: Record<number, number> = { 5120: 127, 5121: 255, 5122: 32767, 5123: 65535 };

export interface GltfNode {
  name?: string; children?: number[]; translation?: number[]; rotation?: number[]; scale?: number[];
  mesh?: number; skin?: number;
}
export interface GltfJson {
  nodes: GltfNode[];
  scenes?: { nodes: number[] }[];
  scene?: number;
  skins?: { joints: number[]; inverseBindMatrices?: number; skeleton?: number }[];
  meshes: { name?: string; primitives: { attributes: Record<string, number>; indices?: number; material?: number }[] }[];
  materials?: { name?: string; pbrMetallicRoughness?: { baseColorTexture?: { index: number } } }[];
  animations?: { name: string; channels: { sampler: number; target: { node: number; path: string } }[];
    samplers: { input: number; output: number; interpolation?: string }[] }[];
  accessors: { bufferView: number; byteOffset?: number; componentType: number; count: number; type: string; normalized?: boolean; max?: number[]; min?: number[] }[];
  bufferViews: { byteOffset?: number; byteLength: number; byteStride?: number }[];
}

export interface Gltf {
  json: GltfJson;
  /** Accessor `i` as a flat Float32Array (components per element in `size`). */
  accessor(i: number): { data: Float32Array; size: number; count: number };
}

export function parseGlb(buf: ArrayBuffer): Gltf {
  const dv = new DataView(buf);
  if (dv.getUint32(0, true) !== 0x46546c67) throw new Error('not a glb');
  const jsonLen = dv.getUint32(12, true);
  const json = JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 20, jsonLen))) as GltfJson;
  const binStart = 20 + jsonLen + 8;
  const cache = new Map<number, { data: Float32Array; size: number; count: number }>();
  function accessor(i: number) {
    const hit = cache.get(i);
    if (hit) return hit;
    const a = json.accessors[i];
    const bv = json.bufferViews[a.bufferView];
    const T = COMP[a.componentType];
    const size = SIZE[a.type];
    const bpe = T.BYTES_PER_ELEMENT;
    const stride = bv.byteStride ? bv.byteStride / bpe : size;
    const start = binStart + (bv.byteOffset ?? 0) + (a.byteOffset ?? 0);
    const len = (a.count - 1) * stride + size;
    const copy = buf.slice(start, start + len * bpe);
    const raw = new T(copy);
    const out = new Float32Array(a.count * size);
    const n = a.normalized ? NORM[a.componentType] ?? 1 : 1;
    for (let k = 0; k < a.count; k++) for (let c = 0; c < size; c++) out[k * size + c] = raw[k * stride + c] / n;
    const res = { data: out, size, count: a.count };
    cache.set(i, res);
    return res;
  }
  return { json, accessor };
}
