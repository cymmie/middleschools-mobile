// MB per 10 minutes measurement tool (Lite honesty rule).
// Usage:
//   node tool/measure-data.mjs <bytes> <seconds>
//   node tool/measure-data.mjs --json '{"seconds":600,"downByCategory":{"api":123},"upByCategory":{}}'
//   echo '<snapshot json from MsDataMeter>' | node tool/measure-data.mjs --stdin
// Prints measured MB, MB/10min and the per-category split.
// This measures bytes the app reports; it is a floor, not the
// carrier bill (streamed video bytes are platform-reported).
import { readFileSync } from "node:fs";

export function mbPer10Minutes(bytes, seconds) {
  if (!Number.isFinite(bytes) || !Number.isFinite(seconds) || seconds <= 0)
    return 0;
  return (bytes / (1024 * 1024)) * 600 / seconds;
}

export function summarise(snapshot) {
  const down = snapshot.downByCategory || {};
  const up = snapshot.upByCategory || {};
  const cats = {};
  for (const [k, v] of Object.entries(down)) cats[k] = (cats[k] || 0) + v;
  for (const [k, v] of Object.entries(up)) cats[k] = (cats[k] || 0) + v;
  const total = Object.values(cats).reduce((a, b) => a + b, 0);
  const seconds = Number(snapshot.seconds || 0);
  return {
    seconds,
    totalBytes: total,
    totalMB: total / (1024 * 1024),
    mbPer10Minutes: mbPer10Minutes(total, seconds),
    byCategoryMB: Object.fromEntries(
      Object.entries(cats).map(([k, v]) => [k, v / (1024 * 1024)])),
  };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const args = process.argv.slice(2);
  let snapshot;
  if (args[0] === "--stdin") {
    snapshot = JSON.parse(readFileSync(0, "utf8"));
  } else if (args[0] === "--json") {
    snapshot = JSON.parse(args[1]);
  } else if (args.length >= 2) {
    snapshot = { seconds: Number(args[1]),
      downByCategory: { total: Number(args[0]) }, upByCategory: {} };
  } else {
    console.error("usage: measure-data.mjs <bytes> <seconds> | --json <json> | --stdin");
    process.exit(2);
  }
  const s = summarise(snapshot);
  console.log(`measured: ${s.totalMB.toFixed(2)} MB in ${s.seconds}s`);
  console.log(`rate: ${s.mbPer10Minutes.toFixed(2)} MB per 10 minutes`);
  for (const [k, v] of Object.entries(s.byCategoryMB))
    console.log(`  ${k}: ${v.toFixed(3)} MB`);
}
