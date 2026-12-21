import { expect, test } from 'vitest';
import { Save } from '../src/core/save';

class Mem implements Storage {
  m = new Map<string, string>();
  get length() { return this.m.size; }
  clear() { this.m.clear(); }
  getItem(k: string) { return this.m.get(k) ?? null; }
  key(i: number) { return [...this.m.keys()][i] ?? null; }
  removeItem(k: string) { this.m.delete(k); }
  setItem(k: string, v: string) { this.m.set(k, v); }
}

test('no storage: not ok, defaults', () => {
  const s = Save.open(null);
  expect(s.ok).toBe(false);
  expect(s.data.unlocked).toEqual(['green_arrow']);
  expect(s.data.story).toEqual({ mission: 0, step: 0, furthest: 0 });
  s.write(); // must not throw
});

test('storage that throws: not ok, defaults', () => {
  const bad = new Mem();
  bad.getItem = () => { throw new Error('SecurityError'); };
  bad.setItem = () => { throw new Error('SecurityError'); };
  const s = Save.open(bad);
  expect(s.ok).toBe(false);
  expect(s.data.mode).toBe('story');
  s.write();
});

test('corrupt json: defaults, ok, and writing replaces it', () => {
  const m = new Mem();
  m.setItem('crisis-city-save-v1', '{bad json');
  const s = Save.open(m);
  expect(s.ok).toBe(true);
  expect(s.data.unlocked).toEqual(['green_arrow']);
  s.write();
  expect(JSON.parse(m.getItem('crisis-city-save-v1')!).version).toBe(1);
});

test('round trip keeps unlocks and story', () => {
  const m = new Mem();
  const a = Save.open(m);
  a.data.unlocked.push('spartan');
  a.data.story = { mission: 1, step: 3, furthest: 1 };
  a.write();
  const b = Save.open(m);
  expect(b.data.unlocked).toEqual(['green_arrow', 'spartan']);
  expect(b.data.story).toEqual({ mission: 1, step: 3, furthest: 1 });
});

test('partial save is filled with defaults', () => {
  const m = new Mem();
  m.setItem('crisis-city-save-v1', JSON.stringify({ version: 1, unlocked: 'oops' }));
  const s = Save.open(m);
  expect(s.data.unlocked).toEqual(['green_arrow']);
  expect(s.data.story.step).toBe(0);
});
