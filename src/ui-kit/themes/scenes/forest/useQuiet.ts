import { useEffect, useState } from "react";

/** Pages that are mostly reading, tables and questions get a quieter background. */
const QUIET = ["#/questions", "#/practice", "#/pdf", "#/study"];

export function useQuiet(): boolean {
  const read = () => QUIET.some((r) => window.location.hash.startsWith(r));
  const [quiet, setQuiet] = useState(read);
  useEffect(() => {
    const on = () => setQuiet(read());
    window.addEventListener("hashchange", on);
    return () => window.removeEventListener("hashchange", on);
  }, []);
  return quiet;
}
