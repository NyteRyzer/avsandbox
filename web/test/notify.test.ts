import { describe, expect, it } from 'vitest';
import { Notifier } from '../src/ui/notify';
import { Save } from '../src/core/save';

describe('Notifier', () => {
  it('shows messages one at a time for 4 s each', () => {
    const n = new Notifier(Save.open(null));
    n.push('one', '#fff');
    n.push('two', '#f00');
    n.step(0.1, false);
    expect(n.current?.text).toBe('one');
    n.step(3.8, false);
    expect(n.current?.text).toBe('one');
    n.step(0.2, false);
    expect(n.current?.text).toBe('two');
    expect(n.current?.color).toBe('#f00');
    n.step(4.1, false);
    expect(n.current).toBeNull();
  });

  it('holds messages while a cutscene runs', () => {
    const n = new Notifier(Save.open(null));
    n.push('later');
    n.step(10, true);
    expect(n.current).toBeNull();
    n.step(0.1, false);
    expect(n.current?.text).toBe('later');
  });

  it('shows a tip only the first time, across instances sharing a save', () => {
    const save = Save.open(null);
    const a = new Notifier(save);
    expect(a.tip('lock_on', 'Press Z to lock on.')).toBe(true);
    expect(a.tip('lock_on', 'Press Z to lock on.')).toBe(false);
    const b = new Notifier(save);
    expect(b.tip('lock_on', 'Press Z to lock on.')).toBe(false);
    a.step(0.1, false);
    expect(a.current?.text).toBe('Press Z to lock on.');
    b.step(0.1, false);
    expect(b.current).toBeNull();
  });
});
