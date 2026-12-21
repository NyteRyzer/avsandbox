/** A tiny typed event bus. */
export class Bus<E> {
  private handlers = new Map<keyof E, Set<(payload: never) => void>>();

  on<K extends keyof E>(name: K, fn: (payload: E[K]) => void): void {
    let s = this.handlers.get(name);
    if (!s) { s = new Set(); this.handlers.set(name, s); }
    s.add(fn as (payload: never) => void);
  }

  off<K extends keyof E>(name: K, fn: (payload: E[K]) => void): void {
    this.handlers.get(name)?.delete(fn as (payload: never) => void);
  }

  emit<K extends keyof E>(name: K, payload: E[K]): void {
    for (const fn of [...(this.handlers.get(name) ?? [])]) (fn as (p: E[K]) => void)(payload);
  }
}
