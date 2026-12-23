// Keyboard and mouse to game actions (bindings from the Godot game's input map).

export type Action = 'move_forward' | 'move_back' | 'move_left' | 'move_right' | 'jump' | 'sprint' | 'descend'
  | 'attack' | 'secondary' | 'special' | 'ability' | 'dodge' | 'interact' | 'block' | 'lock_on' | 'map' | 'pause' | 'toggle_hud';

export const KEYS: Record<string, Action> = {
  KeyW: 'move_forward', ArrowUp: 'move_forward', KeyS: 'move_back', ArrowDown: 'move_back',
  KeyA: 'move_left', ArrowLeft: 'move_left', KeyD: 'move_right', ArrowRight: 'move_right',
  Space: 'jump', ShiftLeft: 'sprint', ShiftRight: 'sprint', ControlLeft: 'descend', ControlRight: 'descend', KeyC: 'descend',
  KeyQ: 'special', KeyE: 'ability', KeyV: 'dodge', KeyG: 'interact', KeyB: 'block', KeyZ: 'lock_on', KeyM: 'map',
  Escape: 'pause', F1: 'toggle_hud',
};
/** Movement (px) that turns a drag-look press into a camera drag. */
const DRAG_PX = 4;

export const MOUSE: Record<number, Action> = { 0: 'attack', 1: 'lock_on', 2: 'secondary' };

/** The key label shown for an action in prompts (QTEs, the ability bar). */
export const KEY_NAMES: Partial<Record<Action, string>> = {
  interact: 'G', attack: 'LMB', secondary: 'RMB', jump: 'SPACE', dodge: 'V', ability: 'E', special: 'Q', block: 'B',
};

export class Input {
  private held = new Map<Action, Set<string>>();
  private fresh = new Set<Action>();
  private dx = 0;
  private dy = 0;
  /** True when mouse-look needs a held button (pointer lock refused). */
  dragLook: () => boolean = () => false;
  // In drag-look, a press waits: movement past DRAG_PX makes it a camera drag,
  // a release before that makes it a one-frame click of its action.
  private held0: { button: number; moved: number } | null = null;
  private tapped: [Action, string][] = [];

  down(a: Action): boolean { return (this.held.get(a)?.size ?? 0) > 0; }
  pressed(a: Action): boolean { return this.fresh.has(a); }
  endFrame(): void {
    this.fresh.clear(); this.dx = 0; this.dy = 0;
    for (const [a, src] of this.tapped) this.set(a, src, false);
    this.tapped = [];
  }
  mouseDelta(): { x: number; y: number } { return { x: this.dx, y: this.dy }; }

  /** Sets an action directly (tests and the playthrough bot). */
  inject(a: Action, isDown: boolean): void { this.set(a, 'inject', isDown); }

  key(code: string, isDown: boolean): void {
    const a = KEYS[code];
    if (a) this.set(a, code, isDown);
  }

  mouseButton(button: number, isDown: boolean): void {
    const a = MOUSE[button];
    if (!a) return;
    if (isDown && this.dragLook()) { this.held0 = { button, moved: 0 }; return; }
    const w = this.held0;
    if (!isDown && w && w.button === button) {
      this.held0 = null;
      if (w.moved <= DRAG_PX) { this.set(a, 'tap' + button, true); this.tapped.push([a, 'tap' + button]); }
      return;
    }
    this.set(a, 'mouse' + button, isDown);
  }

  mouseMove(x: number, y: number): void {
    this.dx += x; this.dy += y;
    if (this.held0) this.held0.moved += Math.abs(x) + Math.abs(y);
  }

  blur(): void { this.held.clear(); this.held0 = null; }

  private set(a: Action, src: string, isDown: boolean): void {
    let s = this.held.get(a);
    if (!s) { s = new Set(); this.held.set(a, s); }
    if (isDown) {
      if (s.size === 0) this.fresh.add(a);
      s.add(src);
    } else {
      s.delete(src);
    }
  }

  /** Wires browser events onto this input. Returns a function that unhooks them. */
  attach(target: HTMLElement): () => void {
    const kd = (e: KeyboardEvent) => {
      if (KEYS[e.code]) { this.key(e.code, true); if (e.code !== 'F12') e.preventDefault(); }
    };
    const ku = (e: KeyboardEvent) => this.key(e.code, false);
    const md = (e: MouseEvent) => this.mouseButton(e.button, true);
    const mu = (e: MouseEvent) => this.mouseButton(e.button, false);
    const mm = (e: MouseEvent) => this.mouseMove(e.movementX, e.movementY);
    const bl = () => this.blur();
    const cm = (e: Event) => e.preventDefault();
    window.addEventListener('keydown', kd);
    window.addEventListener('keyup', ku);
    target.addEventListener('mousedown', md);
    window.addEventListener('mouseup', mu);
    window.addEventListener('mousemove', mm);
    window.addEventListener('blur', bl);
    target.addEventListener('contextmenu', cm);
    return () => {
      window.removeEventListener('keydown', kd);
      window.removeEventListener('keyup', ku);
      target.removeEventListener('mousedown', md);
      window.removeEventListener('mouseup', mu);
      window.removeEventListener('mousemove', mm);
      window.removeEventListener('blur', bl);
      target.removeEventListener('contextmenu', cm);
    };
  }
}
