import type { Resume } from "./types";
import { newResume, uuid } from "./util";

export function freeformStart(): Resume {
  const r = newResume("Free-form resume");
  const text = (t: string, y: number, size: number, bold = false, color = "#000000") =>
    ({ id: uuid(), kind: "text", text: t, imageData: null, frame: [[48, y], [516, size * 1.6]], z: 1, fontSize: size, isBold: bold, isItalic: false, alignment: 0, colorHex: color });
  r.layoutMode = "freeform";
  r.sections = [];
  r.blocks = [text("Your name", 48, 28, true), text("Headline", 90, 14, false, "#4F46E5"), text("email@example.com  ·  +1 555 010 2030  ·  City", 118, 11, false, "#555555")];
  return r;
}
