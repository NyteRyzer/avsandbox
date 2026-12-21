// Progress kept in localStorage. Storage can be missing, blocked or corrupt
// (an Artifact iframe, private browsing): the game then runs on defaults and
// `ok` tells the UI to warn that progress won't be kept.

export interface SaveData {
  version: 1;
  mode: 'story' | 'sandbox';
  unlocked: string[];
  story: { mission: number; step: number; furthest: number };
  /** One-time tips already shown, and similar flags. */
  flags: string[];
  score: number;
}

export const SAVE_KEY = 'crisis-city-save-v1';

export function defaults(): SaveData {
  return { version: 1, mode: 'story', unlocked: ['green_arrow'], story: { mission: 0, step: 0, furthest: 0 }, flags: [], score: 0 };
}

const isInt = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v);

function sanitize(raw: unknown): SaveData {
  const d = defaults();
  if (!raw || typeof raw !== 'object') return d;
  const r = raw as Record<string, unknown>;
  if (r.mode === 'story' || r.mode === 'sandbox') d.mode = r.mode;
  if (Array.isArray(r.unlocked) && r.unlocked.every((x) => typeof x === 'string')) d.unlocked = r.unlocked as string[];
  if (!d.unlocked.includes('green_arrow')) d.unlocked.unshift('green_arrow');
  const st = r.story as Record<string, unknown> | undefined;
  if (st && isInt(st.mission) && isInt(st.step)) {
    d.story = { mission: st.mission, step: st.step, furthest: isInt(st.furthest) ? st.furthest : st.mission };
  }
  if (Array.isArray(r.flags)) d.flags = r.flags.filter((x): x is string => typeof x === 'string');
  if (isInt(r.score)) d.score = r.score;
  return d;
}

export class Save {
  private constructor(private readonly storage: Storage | null, public ok: boolean, public data: SaveData) {}

  static open(storage: Storage | null = Save.browserStorage()): Save {
    if (!storage) return new Save(null, false, defaults());
    try {
      const text = storage.getItem(SAVE_KEY);
      if (text === null) return new Save(storage, true, defaults());
      try {
        return new Save(storage, true, sanitize(JSON.parse(text)));
      } catch {
        return new Save(storage, true, defaults());
      }
    } catch {
      return new Save(null, false, defaults());
    }
  }

  static browserStorage(): Storage | null {
    try {
      return typeof localStorage === 'undefined' ? null : localStorage;
    } catch {
      return null;
    }
  }

  write(): void {
    if (!this.storage) return;
    try {
      this.storage.setItem(SAVE_KEY, JSON.stringify(this.data));
    } catch {
      this.ok = false;
    }
  }
}
