// Minimal GLB reader for Node: JSON chunk plus typed accessor views.
import { readFileSync } from 'node:fs';

const COMP = { 5120: Int8Array, 5121: Uint8Array, 5122: Int16Array, 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array };
const SIZE = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };

export function readGlb(path) {
  const buf = readFileSync(path);
  const jsonLen = buf.readUInt32LE(12);
  const json = JSON.parse(buf.subarray(20, 20 + jsonLen).toString('utf8'));
  const binStart = 20 + jsonLen + 8;
  const bin = buf.subarray(binStart);
  function accessor(i) {
    const a = json.accessors[i];
    const bv = json.bufferViews[a.bufferView];
    const T = COMP[a.componentType];
    const n = SIZE[a.type];
    const stride = bv.byteStride ? bv.byteStride / T.BYTES_PER_ELEMENT : n;
    const off = (bv.byteOffset || 0) + (a.byteOffset || 0);
    const raw = new T(bin.buffer.slice(bin.byteOffset + off, bin.byteOffset + off + (a.count - 1) * stride * T.BYTES_PER_ELEMENT + n * T.BYTES_PER_ELEMENT));
    const out = [];
    for (let k = 0; k < a.count; k++) {
      const v = [];
      for (let c = 0; c < n; c++) {
        let x = raw[k * stride + c];
        if (a.normalized && T !== Float32Array) x /= T === Uint8Array ? 255 : T === Uint16Array ? 65535 : 1;
        v.push(x);
      }
      out.push(v);
    }
    return { meta: a, data: out };
  }
  return { json, accessor };
}
