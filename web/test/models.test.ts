import { readFileSync } from 'node:fs';
import { describe, expect, test } from 'vitest';
import { parseGlb } from '../src/actors/gltf';
import { Skeleton, clipFrom, sampleClip, Retargeter } from '../src/actors/skeleton';
import { buildFor, facingYaw } from '../src/actors/body';
import { projectionLayout } from '../src/actors/uvlayout';
import roster from '../../data/roster.json';

const getCharacter = (id: string) => roster.characters.find((c) => c.id === id)! as unknown as { look: never };

const load = (n: string) => {
  const b = readFileSync(new URL(`../public/models/bodies/${n}.glb`, import.meta.url));
  return parseGlb(b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength));
};
const glbs = { xbot: load('Xbot'), michelle: load('Michelle'), soldier: load('Soldier') };
const skel = { xbot: new Skeleton(glbs.xbot), michelle: new Skeleton(glbs.michelle), soldier: new Skeleton(glbs.soldier) };

const CORE = ['mixamorig:Hips', 'mixamorig:Spine', 'mixamorig:Head', 'mixamorig:LeftHand', 'mixamorig:RightHand',
  'mixamorig:LeftArm', 'mixamorig:RightArm', 'mixamorig:LeftUpLeg', 'mixamorig:RightUpLeg'];

test('all bodies share the mixamo skeleton', () => {
  for (const s of Object.values(skel)) for (const b of CORE) expect(s.has(b), b).toBe(true);
});

test('xbot has idle, walk, run', () => {
  for (const n of ['idle', 'walk', 'run']) expect(clipFrom(glbs.xbot, n).duration).toBeGreaterThan(0.5);
});

describe('buildFor maps builds', () => {
  test('spartan is armored on the soldier body', () => {
    const b = buildFor(getCharacter('spartan').look);
    expect(b.body).toBe('soldier');
    expect(b.scales['mixamorig:LeftShoulder']).toBeCloseTo(1.08);
  });
  test('black canary is a female build on the base body', () => {
    const b = buildFor(getCharacter('black_canary').look);
    expect(b.body).toBe('male');
    expect(b.scales['mixamorig:LeftShoulder']).toBeLessThan(1);
    expect(b.scale).toBeLessThan(1);
  });
  test('a missing build is male', () => {
    const b = buildFor(getCharacter('green_arrow').look);
    expect(b.body).toBe('male');
    expect(Object.keys(b.scales)).toHaveLength(0);
  });
  test('gorilla scales arms up and legs down', () => {
    const b = buildFor({ build: 'gorilla' } as never);
    expect(b.scales['mixamorig:LeftArm']).toBeCloseTo(1.35);
    expect(b.scales['mixamorig:LeftUpLeg']).toBeCloseTo(0.85);
  });
});

describe('retargeting xbot clips', () => {
  test('xbot onto itself is the identity', () => {
    const idle = sampleClip(clipFrom(glbs.xbot, 'idle'), 0.7);
    const out = new Retargeter(skel.xbot, skel.xbot).apply(idle);
    for (const [bone, src] of idle) {
      const r = out.get(bone)!.r;
      expect(Math.abs(r.x * src.r.x + r.y * src.r.y + r.z * src.r.z + r.w * src.r.w)).toBeCloseTo(1, 4);
    }
  });
  for (const tgt of ['michelle', 'soldier'] as const) {
    test(`idle on ${tgt} has arms down and head up`, () => {
      const idle = sampleClip(clipFrom(glbs.xbot, 'idle'), 0.7);
      const local = new Retargeter(skel.xbot, skel[tgt]).apply(idle);
      const world = skel[tgt].worldPositions(local);
      const up = (b: string) => world.get('mixamorig:' + b)!.y;
      expect(up('Head')).toBeGreaterThan(up('Hips') + 0.3);
      expect(up('LeftHand')).toBeLessThan(up('LeftArm') - 0.3);
      expect(up('RightHand')).toBeLessThan(up('RightArm') - 0.3);
      expect(up('LeftFoot')).toBeLessThan(up('Hips') - 0.6);
    });
  }
});

describe('costume projection layout', () => {
  for (const name of ['xbot', 'michelle', 'soldier'] as const) {
    test(`${name}: front faces go left half, back faces right half, landmarks inside`, () => {
      const layout = projectionLayout(glbs[name]);
      const chest = layout.landmarks['mixamorig:Spine2'];
      expect(chest.front[0]).toBeGreaterThan(0.15);
      expect(chest.front[0]).toBeLessThan(0.35);
      expect(chest.back[0]).toBeGreaterThan(0.65);
      const head = layout.landmarks['mixamorig:Head'].front;
      const foot = layout.landmarks['mixamorig:LeftFoot'].front;
      expect(head[1]).toBeLessThan(foot[1]); // canvas v grows downward
      const prim = layout.primitives[0];
      let front = 0, back = 0;
      for (let i = 0; i < prim.uv1.length; i += 2) {
        expect(prim.uv1[i]).toBeGreaterThanOrEqual(0);
        expect(prim.uv1[i]).toBeLessThanOrEqual(1);
        if (prim.uv1[i] < 0.5) front++; else back++;
      }
      expect(front).toBeGreaterThan(prim.uv1.length / 2 * 0.3);
      expect(back).toBeGreaterThan(prim.uv1.length / 2 * 0.3);
    });
  }
  test('left arm lands on the viewer-right of the front half (character facing us)', () => {
    const l = projectionLayout(glbs.xbot).landmarks;
    expect(l['mixamorig:LeftHand'].front[0]).toBeGreaterThan(l['mixamorig:RightHand'].front[0]);
  });
});

test('facing: xbot and michelle face +z already, soldier needs a half turn', () => {
  expect(Math.abs(facingYaw(skel.xbot))).toBeLessThan(10);
  expect(Math.abs(facingYaw(skel.michelle))).toBeLessThan(10);
  expect(Math.abs(Math.abs(facingYaw(skel.soldier)) - 180)).toBeLessThan(10);
});
