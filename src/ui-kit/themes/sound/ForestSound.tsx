import { useEffect } from "react";
import { useQuiet } from "../scenes/forest/useQuiet.ts";
import type { Mode } from "../types.ts";
import { forestSound } from "./soundEngine.ts";
import { getSound, useSoundSettings } from "./soundSettings.ts";

/**
 * Mounted with the Forest background, so sound exists only while Forest is the theme in use. It
 * draws nothing: it starts and stops the audio when the switch changes and keeps volume and
 * day or night in step with the screen.
 */
export function ForestSound({ mode }: { mode: Mode }) {
  const settings = useSoundSettings();
  const quiet = useQuiet();

  useEffect(() => {
    if (!settings.on) return;
    forestSound.start(mode, getSound(), quiet);
    return () => forestSound.stop();
    // Starting depends only on the switch; mode and volume are applied by the effects below.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [settings.on]);

  useEffect(() => {
    forestSound.setMode(mode);
  }, [mode]);

  useEffect(() => {
    forestSound.setVolumes(settings, quiet);
  }, [settings, quiet]);

  return null;
}
