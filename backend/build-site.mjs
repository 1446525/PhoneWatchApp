// Generates backend/site.js (the Worker module) from the editable backend/site.html.
// Usage: node backend/build-site.mjs
import { readFileSync, writeFileSync } from "node:fs";

const here = new URL(".", import.meta.url);
const html = readFileSync(new URL("site.html", here), "utf8");

if (html.includes("`") || html.includes("${")) {
  throw new Error("site.html contains a backtick or ${ sequence that would break the Worker template literal.");
}

writeFileSync(new URL("site.js", here), "export const SITE_HTML = String.raw`" + html + "`;\n");
console.log("Generated backend/site.js from site.html");
