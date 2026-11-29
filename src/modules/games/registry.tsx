import type { ComponentType, ReactNode } from "react";
import type { GameProps } from "./types.ts";
import {
  CardsIcon,
  CheckIcon,
  ClockIcon,
  GamesIcon,
  GlossaryIcon,
  MistakeIcon,
  NoteIcon,
  PracticeIcon,
  SparkIcon,
  StudyIcon,
} from "../../ui-kit/index.ts";

/**
 * The two kinds of mini game. Brain Gym games are built from the student's own questions,
 * cards and glossary and count toward study time and streak. Break Room games are pure fun
 * that never touch the question bank and never count toward the streak.
 */
export type GameGroup = "brain" | "break";

export interface GameManifest {
  /** Stable id, used in the address (`#/games/brain`) and in saved scores later. Never rename. */
  id: string;
  group: GameGroup;
  title: string;
  /** One line shown on the tile. */
  help: string;
  icon: ReactNode;
  /** `soon` tiles are dimmed and not clickable. Set `ready` only when the game really plays. */
  status: "soon" | "ready";
  /** Required when `status` is `ready`: loads the game screen as its own chunk. */
  load?: () => Promise<{ default: ComponentType<GameProps> }>;
}

export const GROUPS: Record<
  GameGroup,
  { title: string; help: string; page: string; icon: ReactNode }
> = {
  brain: {
    title: "Brain Gym",
    help: "Train what you are learning, as quick games built from your own questions.",
    page: "Quick games built from your own questions, cards and glossary.",
    icon: <StudyIcon />,
  },
  break: {
    title: "Break Room",
    help: "Pure fun to rest your head between sessions. Nothing here counts as study.",
    page: "Pure fun to rest your head. Nothing here counts as study or touches your streak.",
    icon: <GamesIcon />,
  },
};

/** Add a game by adding one entry here (see docs/GAMES.md). Break Room is complete with Mini racing as its last game; Streak run, Weak spot boss, True or false blitz and Fill the gap are ready; the other Brain Gym games are still Coming soon. */
export const GAMES: readonly GameManifest[] = [
  {
    id: "speed",
    group: "brain",
    title: "Speed round",
    help: "Answer as many as you can in 60 seconds.",
    icon: <ClockIcon />,
    status: "soon",
  },
  {
    id: "streak",
    group: "brain",
    title: "Streak run",
    help: "Keep going until your first wrong answer. Beat your best.",
    icon: <SparkIcon />,
    status: "ready",
    load: () => import("./brain/Streak.tsx"),
  },
  {
    id: "boss",
    group: "brain",
    title: "Weak spot boss",
    help: "Defeat your weakest topic in a short fight.",
    icon: <PracticeIcon />,
    status: "ready",
    load: () => import("./brain/Boss.tsx"),
  },
  {
    id: "match",
    group: "brain",
    title: "Match pairs",
    help: "Match terms to their meanings against the clock.",
    icon: <CardsIcon />,
    status: "soon",
  },
  {
    id: "blitz",
    group: "brain",
    title: "True or false blitz",
    help: "Swipe true or false on quick statements.",
    icon: <CheckIcon />,
    status: "ready",
    load: () => import("./brain/Blitz.tsx"),
  },
  {
    id: "gap",
    group: "brain",
    title: "Fill the gap",
    help: "Finish the sentence from your own explanations.",
    icon: <NoteIcon />,
    status: "ready",
    load: () => import("./brain/Gap.tsx"),
  },
  {
    id: "scramble",
    group: "brain",
    title: "Word scramble",
    help: "Unscramble the terms in your glossary.",
    icon: <GlossaryIcon />,
    status: "soon",
  },
  {
    id: "daily",
    group: "brain",
    title: "Daily five",
    help: "Five fresh questions a day, one try each.",
    icon: <MistakeIcon />,
    status: "soon",
  },
  {
    id: "tictactoe",
    group: "break",
    title: "Tic-tac-toe",
    help: "Three in a row against a bot, or pass the phone to a friend.",
    icon: <CheckIcon />,
    status: "ready",
    load: () => import("./tictactoe/TicTacToe.tsx"),
  },
  {
    id: "pingpong",
    group: "break",
    title: "Mini table tennis",
    help: "Drag your paddle and rally against the computer.",
    icon: <ClockIcon />,
    status: "ready",
    load: () => import("./pingpong/PingPong.tsx"),
  },
  {
    id: "cricket",
    group: "break",
    title: "Mini cricket",
    help: "Time your swing and score runs off six balls.",
    icon: <PracticeIcon />,
    status: "ready",
    load: () => import("./cricket/Cricket.tsx"),
  },
  {
    id: "penalty",
    group: "break",
    title: "Penalty shootout",
    help: "Aim, shoot and beat the keeper in five kicks.",
    icon: <SparkIcon />,
    status: "ready",
    load: () => import("./penalty/Penalty.tsx"),
  },
  {
    id: "racing",
    group: "break",
    title: "Mini racing",
    help: "Steer through traffic, use nitro and last as long as you can.",
    icon: <GamesIcon />,
    status: "ready",
    load: () => import("./racing/Racing.tsx"),
  },
];

export const gamesIn = (g: GameGroup): GameManifest[] => GAMES.filter((x) => x.group === g);
