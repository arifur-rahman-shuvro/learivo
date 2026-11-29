import {
  useCallback,
  useEffect,
  useRef,
  useState,
  type KeyboardEvent,
  type PointerEvent,
} from "react";
import { Button, PageHeader } from "../../../ui-kit/index.ts";
import type { GameProps } from "../types.ts";
import { LANES, Race, type RaceView } from "./engine.ts";
import { SIZE, draw, fromX } from "./render.ts";
import { loadBest, saveRun } from "./storage.ts";
import "./racing.css";

type Phase = "ready" | "run" | "paused" | "over";

export default function Racing({ onExit, onFinish }: GameProps) {
  const [phase, setPhase] = useState<Phase>("ready");
  const [view, setView] = useState<RaceView | null>(null);
  const [best, setBest] = useState(loadBest);
  const [record, setRecord] = useState(false);
  const [flash, setFlash] = useState("");
  const race = useRef(new Race());
  const canvas = useRef<HTMLCanvasElement>(null);
  const stage = useRef<HTMLDivElement>(null);
  const clock = useRef(0);
  const startedAt = useRef(Date.now());
  const keys = useRef({ left: false, right: false });
  const phaseRef = useRef<Phase>("ready");
  phaseRef.current = phase;

  const begin = useCallback(() => {
    race.current = new Race();
    clock.current = 0;
    startedAt.current = Date.now();
    setRecord(false);
    setFlash("");
    setView(race.current.view());
    setPhase("run");
  }, []);

  // the game loop
  useEffect(() => {
    if (phase !== "run") return;
    let raf = 0;
    let last = performance.now();
    const frame = (now: number) => {
      const dt = Math.min(0.1, (now - last) / 1000);
      last = now;
      const r = race.current;
      if (keys.current.left || keys.current.right) {
        const dir = (keys.current.right ? 1 : 0) - (keys.current.left ? 1 : 0);
        r.steer(r.x + dir * 0.9);
      }
      clock.current += dt;
      for (const e of r.advance(dt)) {
        if (e.type === "crash") setFlash(e.livesLeft > 0 ? "Crash!" : "");
        else if (e.type === "near") setFlash("Close call +5");
        else if (e.type === "bolt") setFlash("Nitro!");
      }
      const v = r.view();
      setView(v);
      const cx = canvas.current?.getContext("2d");
      if (cx) draw(cx, v, clock.current);
      if (v.over) {
        const res = saveRun(v.score);
        setBest(res.best);
        setRecord(res.record);
        setPhase("over");
        onFinish({
          gameId: "racing",
          score: v.score,
          durationSeconds: Math.round((Date.now() - startedAt.current) / 1000),
          finishedAt: new Date().toISOString(),
        });
        return;
      }
      raf = requestAnimationFrame(frame);
    };
    raf = requestAnimationFrame(frame);
    return () => cancelAnimationFrame(raf);
  }, [phase, onFinish]);

  // a hidden tab pauses the run
  useEffect(() => {
    const onVis = () => {
      if (document.hidden && phaseRef.current === "run") setPhase("paused");
    };
    document.addEventListener("visibilitychange", onVis);
    return () => document.removeEventListener("visibilitychange", onVis);
  }, []);

  // a message that fades by itself
  useEffect(() => {
    if (!flash) return;
    const id = window.setTimeout(() => setFlash(""), 900);
    return () => window.clearTimeout(id);
  }, [flash]);

  // draw the first frame behind the start screen
  useEffect(() => {
    const cx = canvas.current?.getContext("2d");
    if (cx) draw(cx, race.current.view(), 0);
  }, [phase]);

  const steerTo = (e: PointerEvent) => {
    const box = stage.current?.getBoundingClientRect();
    if (!box || box.width === 0) return;
    race.current.steer(fromX(((e.clientX - box.left) / box.width) * SIZE.w));
  };
  const onDown = (e: PointerEvent) => {
    if (phase !== "run") return;
    (e.currentTarget as HTMLElement).setPointerCapture?.(e.pointerId);
    steerTo(e);
  };
  const onMove = (e: PointerEvent) => {
    if (phase === "run" && (e.buttons > 0 || e.pointerType === "touch")) steerTo(e);
  };

  const onKey = (e: KeyboardEvent, down: boolean) => {
    if (e.key === "ArrowLeft" || e.key === "a") keys.current.left = down;
    else if (e.key === "ArrowRight" || e.key === "d") keys.current.right = down;
    else if (e.key === " " || e.key === "ArrowUp") race.current.setNitro(down);
    else return;
    e.preventDefault();
  };

  const v = view ?? race.current.view();
  const hearts = Array.from({ length: 3 }, (_, i) => (i < v.lives ? "♥" : "♡")).join(" ");

  return (
    <div className="rc-wrap flex flex-col gap-3">
      <PageHeader
        title="Mini racing"
        help="Drag to steer, hold Nitro to speed up. Dodge the traffic, you have three lives."
        onBack={onExit}
        backLabel="Break Room"
      />
      <div className="rc-hud lv-card" data-testid="hud">
        <span>
          Score <b data-testid="score">{v.score}</b>
        </span>
        <span aria-label={`${v.lives} lives left`} data-testid="lives">
          {hearts}
        </span>
        <span>
          Best <b data-testid="best">{Math.max(best.score, v.score)}</b>
        </span>
      </div>
      <div
        ref={stage}
        className="rc-stage"
        role="application"
        tabIndex={0}
        aria-label="Road. Drag left and right to steer, or use the arrow keys. Space for nitro."
        onPointerDown={onDown}
        onPointerMove={onMove}
        onKeyDown={(e) => onKey(e, true)}
        onKeyUp={(e) => onKey(e, false)}
      >
        <canvas ref={canvas} className="rc-canvas" width={SIZE.w} height={SIZE.h} aria-hidden />
        {phase === "run" && flash && (
          <div className="rc-flash" role="status" aria-live="polite">
            {flash}
          </div>
        )}
        {phase === "run" && (
          <div className="rc-meter" aria-hidden>
            <i style={{ width: `${Math.round(v.nitro * 100)}%` }} />
          </div>
        )}
        {phase === "ready" && (
          <div className="rc-overlay" role="dialog" aria-label="Mini racing" data-testid="intro">
            <p className="m-0 text-2xl font-black">Mini racing</p>
            <p className="m-0 max-w-[16rem] text-center text-sm">
              Drag your finger left and right to steer across {LANES} lanes. Hold Nitro to go faster
              and use up the blue bar; pick up bolts and pass cars closely to refill it. Three
              crashes end the run.
            </p>
            <Button autoFocus onClick={begin}>
              Start
            </Button>
          </div>
        )}
        {phase === "paused" && (
          <div className="rc-overlay" role="dialog" aria-label="Paused" data-testid="pause">
            <p className="m-0 text-2xl font-black">Paused</p>
            <Button autoFocus onClick={() => setPhase("run")}>
              Resume
            </Button>
            <Button variant="secondary" onClick={begin}>
              Restart
            </Button>
          </div>
        )}
        {phase === "over" && (
          <div className="rc-overlay" role="dialog" aria-label="Run over" data-testid="result">
            <p className="m-0 text-3xl font-black">{record ? "New best!" : "Run over"}</p>
            <p className="m-0 text-lg font-semibold tabular-nums" data-testid="final">
              Score {v.score}
            </p>
            <p className="m-0 text-sm tabular-nums">
              Best {best.score} · Runs {best.runs}
            </p>
            <Button autoFocus onClick={begin}>
              Race again
            </Button>
            <Button variant="secondary" onClick={onExit}>
              Back to Break Room
            </Button>
          </div>
        )}
      </div>
      <div className="rc-controls">
        <Button
          variant="secondary"
          disabled={phase !== "run"}
          onClick={() => setPhase("paused")}
          aria-label="Pause"
        >
          Pause
        </Button>
        <button
          type="button"
          className="rc-nitro"
          disabled={phase !== "run"}
          aria-label="Nitro, hold to boost"
          onPointerDown={() => race.current.setNitro(true)}
          onPointerUp={() => race.current.setNitro(false)}
          onPointerCancel={() => race.current.setNitro(false)}
          onPointerLeave={() => race.current.setNitro(false)}
        >
          Nitro
        </button>
      </div>
    </div>
  );
}
