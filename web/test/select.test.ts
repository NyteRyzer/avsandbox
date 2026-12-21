import { describe, expect, it } from 'vitest';
import { selectable, SLICE_ROSTER } from '../src/ui/select';
import { Save } from '../src/core/save';

describe('selectable', () => {
  it('a new story save offers Green Arrow only', () => {
    expect(selectable(Save.open(null), 'story')).toEqual(['green_arrow']);
  });

  it('after the Mission 01 unlocks, story offers the four unlocked slice heroes', () => {
    const save = Save.open(null);
    save.data.unlocked.push('spartan', 'overwatch', 'black_canary', 'speedy', 'arsenal');
    expect(selectable(save, 'story')).toEqual(['green_arrow', 'spartan', 'black_canary', 'speedy']);
  });

  it('sandbox offers all five', () => {
    expect(selectable(Save.open(null), 'sandbox')).toEqual(SLICE_ROSTER);
    expect(SLICE_ROSTER).toEqual(['green_arrow', 'spartan', 'black_canary', 'speedy', 'flash']);
  });
});
