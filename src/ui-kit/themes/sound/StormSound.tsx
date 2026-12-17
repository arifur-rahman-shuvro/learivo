import { useEffect } from "react";
import { useQuiet } from "../scenes/forest/useQuiet.ts";
import { useStorm } from "../scenes/storm/stormSettings.ts";
import { stormSound } from "./stormSound.ts";
import { getStormSound, useStormSound } from "./stormSoundSettings.ts";

/** Mounted with the Thunderstorm background, so sound exists only while it is the theme in use. Draws nothing. */
export function StormSound() {
  const settings = useStormSound();
  const { vibrate } = useStorm();
  const quiet = useQuiet();

  useEffect(() => {
    if (!settings.on) return;
    stormSound.start(getStormSound(), quiet, vibrate);
    return () => stormSound.stop();
    // Starting depends only on the switch; volumes are applied below.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [settings.on]);

  useEffect(() => {
    stormSound.setVolumes(settings, quiet, vibrate);
  }, [settings, quiet, vibrate]);

  return null;
}
