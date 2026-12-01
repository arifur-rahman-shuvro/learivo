import { createContext, useContext } from "react";
import type { PdfStore } from "../data/store.ts";
import type { PdfEngine } from "../engine/types.ts";

export interface PdfServices {
  store: PdfStore;
  engine: PdfEngine;
}

export const PdfContext = createContext<PdfServices | null>(null);

export function usePdf(): PdfServices {
  const v = useContext(PdfContext);
  if (!v) throw new Error("usePdf must be used inside the PDF screen.");
  return v;
}
