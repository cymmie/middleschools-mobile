// APK omission audit (Facebook Lite lesson: small by omission).
// Reports what actually ships: bundled assets, fonts, direct
// dependencies, unreferenced bundled art, and the build flags
// that decide size. Read-only; prints, never deletes.
// Usage: node tool/audit-apk-omission.mjs
import { readFileSync, readdirSync, statSync, existsSync } from "node:fs";
import { join, basename } from "node:path";

const root = new URL("..", import.meta.url).pathname;
const pubspec = readFileSync(join(root, "pubspec.yaml"), "utf8");

function walk(dir) {
  const out = [];
  if (!existsSync(dir)) return out;
  for (const e of readdirSync(dir, { withFileTypes: true })) {
    const p = join(dir, e.name);
    if (e.isDirectory()) out.push(...walk(p));
    else out.push(p);
  }
  return out;
}
const kb = (n) => `${(n / 1024).toFixed(1)} KB`;

// Bundled assets are only what pubspec lists.
const assetLines = [...pubspec.matchAll(/^\s+-\s+(assets\/\S+)$/gm)]
  .map((m) => m[1]);
let bundled = 0;
console.log("Bundled assets (pubspec):");
for (const a of assetLines) {
  const full = join(root, a);
  const files = a.endsWith("/") ? walk(full) : [full];
  const size = files.reduce((s, f) => s + statSync(f).size, 0);
  bundled += size;
  console.log(`  ${a} ${kb(size)} (${files.length} files)`);
}
const fontLines = [...pubspec.matchAll(/asset:\s+(assets\/\S+)/g)]
  .map((m) => m[1]);
let fonts = 0;
for (const f of fontLines) fonts += statSync(join(root, f)).size;
console.log(`Bundled fonts: ${kb(fonts)} (${fontLines.join(", ")})`);
console.log(`Total bundled assets+fonts: ${kb(bundled + fonts)}`);

// Unreferenced bundled art ships for nothing: omission candidates.
const lib = walk(join(root, "lib")).filter((f) => f.endsWith(".dart"))
  .map((f) => readFileSync(f, "utf8")).join("\n");
const unref = walk(join(root, "assets/art"))
  .filter((f) => !lib.includes(basename(f)));
console.log(unref.length
  ? `Unreferenced bundled art (omission candidates): ${unref.map((f) => basename(f)).join(", ")}`
  : "Unreferenced bundled art: none");

// Repo files that must NOT ship (not in pubspec): confirm.
for (const f of ["assets/icon/icon-1024.png",
    "assets/icon/approved-icon-presentation.webp",
    "assets/icon/zenas-logo-exact.jpg", "ui-approved", "ui-evidence"]) {
  console.log(`  not bundled: ${f} ${pubspec.includes(f) ? "PROBLEM in pubspec" : "ok"}`);
}

const deps = [...pubspec.matchAll(/^  ([a-z_]+):/gm)].map((m) => m[1]);
console.log(`Direct dependencies: ${deps.join(", ")}`);

const wf = readFileSync(join(root, ".github/workflows/build.yml"), "utf8");
console.log(`split-per-abi: ${wf.includes("--split-per-abi")}`);
console.log(`tree-shake-icons disabled: ${wf.includes("--no-tree-shake-icons")} (dynamic IconData; enabling needs const-icon audit)`);
console.log(`R8 minify forced off in workflow: ${wf.includes("isMinifyEnabled = false")} (realtimekit/firebase reflection risk; enable only with device proof)`);
