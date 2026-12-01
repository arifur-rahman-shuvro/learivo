import type { ComponentType, ReactNode } from "react";
import type { GameProps } from "./types.ts";
import {
  CheckIcon,
  ClockIcon,
  GamesIcon,
  NoteIcon,
  PracticeIcon,
  SparkIcon,
  StopwatchIcon,
} from "../../ui-kit/index.ts";

/**
 * The two kinds of mini game. Brain Gym games are built from the student's own questions,
 * cards and glossary. Break Room games are pure fun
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
  /** Loads the game screen as its own chunk. */
  load: () => Promise<{ default: ComponentType<GameProps> }>;
}

export const GROUPS: Record<
  GameGroup,
  { title: string; help: string; page: string; icon: ReactNode }
> = {
  brain: {
    title: "Brain Gym",
    help: "Train what you are learning, as quick games built from your own questions.",
    page: "Quick games built from your own questions, cards and glossary.",
    icon: <StopwatchIcon />,
  },
  break: {
    title: "Break Room",
    help: "Pure fun to rest your head between sessions. Nothing here counts as study.",
    page: "Pure fun to rest your head. Nothing here counts as study or touches your streak.",
    icon: <GamesIcon />,
  },
};

/** Add a game by adding one entry here (see docs/GAMES.md). Only games that really play are listed. */
export const GAMES: readonly GameManifest[] = [
  {
    id: "streak",
    group: "brain",
    title: "Streak run",
    help: "Keep going until your first wrong answer. Beat your best.",
    icon: <SparkIcon />,
    load: () => import("./brain/Streak.tsx"),
  },
  {
    id: "boss",
    group: "brain",
    title: "Weak spot boss",
    help: "Defeat your weakest topic in a short fight.",
    icon: <PracticeIcon />,
    load: () => import("./brain/Boss.tsx"),
  },
  {
    id: "blitz",
    group: "brain",
    title: "True or false blitz",
    help: "Swipe true or false on quick statements.",
    icon: <CheckIcon />,
    load: () => import("./brain/Blitz.tsx"),
  },
  {
    id: "gap",
    group: "brain",
    title: "Fill the gap",
    help: "Finish the sentence from your own explanations.",
    icon: <NoteIcon />,
    load: () => import("./brain/Gap.tsx"),
  },
  {
    id: "tictactoe",
    group: "break",
    title: "Tic-tac-toe",
    help: "Three in a row against a bot, or pass the phone to a friend.",
    icon: <CheckIcon />,
    load: () => import("./tictactoe/TicTacToe.tsx"),
  },
  {
    id: "pingpong",
    group: "break",
    title: "Mini table tennis",
    help: "Drag your paddle and rally against the computer.",
    icon: <ClockIcon />,
    load: () => import("./pingpong/PingPong.tsx"),
  },
  {
    id: "cricket",
    group: "break",
    title: "Mini cricket",
    help: "Time your swing and score runs off six balls.",
    icon: <PracticeIcon />,
    load: () => import("./cricket/Cricket.tsx"),
  },
  {
    id: "penalty",
    group: "break",
    title: "Penalty shootout",
    help: "Aim, shoot and beat the keeper in five kicks.",
    icon: <SparkIcon />,
    load: () => import("./penalty/Penalty.tsx"),
  },
  {
    id: "racing",
    group: "break",
    title: "Mini racing",
    help: "Steer through traffic, use nitro and last as long as you can.",
    icon: <GamesIcon />,
    load: () => import("./racing/Racing.tsx"),
  },
];

export const gamesIn = (g: GameGroup): GameManifest[] => GAMES.filter((x) => x.group === g);
