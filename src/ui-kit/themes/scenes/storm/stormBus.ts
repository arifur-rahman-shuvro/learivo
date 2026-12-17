/**
 * Lightning announces itself here so other parts (thunder sound, a short vibration) can follow without
 * knowing about the picture. `distance` is 0 near, 1 far; `power` 0 to 1. `live` is true while the scene
 * is drawing lightning, so the sound does not make thunder of its own at the same time.
 */
export interface StrikeEvent {
  distance: number;
  power: number;
}

type Listener = (e: StrikeEvent) => void;
const listeners = new Set<Listener>();
let live = false;

export const stormBus = {
  emit(e: StrikeEvent) {
    listeners.forEach((l) => l(e));
  },
  on(l: Listener) {
    listeners.add(l);
    return () => {
      listeners.delete(l);
    };
  },
  setLive(v: boolean) {
    live = v;
  },
  get live() {
    return live;
  },
};
