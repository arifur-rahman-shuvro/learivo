import { useEffect } from "react";
import { useQuiet } from "../scenes/forest/useQuiet.ts";
import { snowSound } from "./snowSound.ts";
import { getSnowSound, useSnowSound } from "./snowSoundSettings.ts";

/** Mounted with the Snow background, so sound exists only while it is the theme in use. Draws nothing. */
export function SnowSound() {
  const settings = useSnowSound();
  const quiet = useQuiet();

  useEffect(() => {
    if (!settings.on) return;
    snowSound.start(getSnowSound(), quiet);
    return () => snowSound.stop();
    // Starting depends only on the switch; volumes are applied below.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [settings.on]);

  useEffect(() => {
    snowSound.setVolumes(settings, quiet);
  }, [settings, quiet]);

  return null;
}
