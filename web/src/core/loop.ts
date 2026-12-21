// Fixed-step game loop: logic at 60 Hz, scaled by time scale, with a cap on
// catch-up steps so a long-hidden tab doesn't tunnel anything.

export const DT = 1 / 60;
const MAX_FRAME = 0.1;
const MAX_STEPS = 6;

export class Loop {
  paused = false;
  /** Called with unscaled time every step while not paused (QTEs, respawn timers). */
  realStep?: (realDt: number) => void;
  private acc = 0;
  private scales = new Map<string, number>();
  private manual = 1;

  constructor(private readonly step: (dt: number) => void, private readonly render: (alpha: number) => void) {}

  /** Product of every named scale and the manual one. */
  get timeScale(): number {
    let s = this.manual;
    for (const v of this.scales.values()) s *= v;
    return s;
  }
  set timeScale(v: number) { this.manual = v; }

  /** Sets one source's contribution to the time scale (1 removes it). */
  setScale(source: string, v: number): void {
    if (v === 1) this.scales.delete(source);
    else this.scales.set(source, v);
  }

  frame(realDt: number): void {
    if (!this.paused) {
      // Real time advances in whole steps too, so QTE timers stay in step with logic.
      this.acc += Math.min(realDt, MAX_FRAME);
      let n = 0;
      while (this.acc >= DT && n < MAX_STEPS) {
        this.tick();
        this.acc -= DT;
        n++;
      }
      if (n === MAX_STEPS) this.acc = 0;
    }
    this.render(this.acc / DT);
  }

  /** Runs `seconds` of real time in steps, without rendering (tests and bots). */
  advance(seconds: number): void {
    const n = Math.round(seconds / DT);
    for (let i = 0; i < n && !this.paused; i++) this.tick();
  }

  private tick(): void {
    this.realStep?.(DT);
    this.step(DT * this.timeScale);
  }
}
