// Core corrections source gates (lazy tabs, shared connection,
// delta chat, communities cache, mark-read guard, dead sync
// removal, TrafficStats meter, Data Saver default).
// Run: node tool/test-core-corrections.mjs
import assert from "node:assert";
import { readFileSync, readdirSync, statSync } from "node:fs";
let n = 0;
const ok = (c, l) => { assert.ok(c, l); n++; console.log("PASS", l); };
const read = (p) => readFileSync(new URL("../" + p, import.meta.url), "utf8");
function files(dir, ext) {
  const out = [];
  for (const name of readdirSync(new URL("../" + dir, import.meta.url))) {
    const rel = dir + "/" + name;
    const st = statSync(new URL("../" + rel, import.meta.url));
    if (st.isDirectory()) out.push(...files(rel, ext));
    else if (name.endsWith(ext)) out.push(rel);
  }
  return out;
}
const lib = files("lib", ".dart").map(read).join("\n");
const app = read("lib/host/app.dart");
const api = read("lib/host/api_client.dart");
const chats = read("lib/features/chats/chats_screen.dart");
const feed = read("lib/features/feed/feed_screen.dart");
const menu = read("lib/features/menu/menu_screens.dart");
const notif = read("lib/features/notifications/notifications_screen.dart");
const push = read("lib/host/push_calls.dart");
const lite = read("lib/host/lite_data.dart");
const theme = read("lib/host/theme.dart");
const main = read(
  "android/app/src/main/kotlin/com/middleschools/app/MainActivity.kt");

// 2. Lazy tabs: unvisited tabs are placeholders, visited on tap.
ok(app.includes("final _visited=<int>{0};"), "only Home visited at start");
ok(app.includes("if(_visited.contains(i))"), "tab built only after tap");
ok(app.includes("const SizedBox.shrink()"), "unvisited tab placeholder");

// 3. One shared connection, coalesced GETs, delta chat, push.
ok(api.includes("http.Client _client = http.Client();"),
   "one shared http client");
ok(!lib.includes("await http.get(") && !lib.includes("await http.post("),
   "no per-request http clients");
ok(api.includes("_inFlightGets"), "identical GETs coalesce");
ok(chats.includes("?since=$cursor"), "chat delta since cursor");
ok(chats.includes("mergeChatDelta"), "chat delta merge");
ok(!chats.includes("Duration(seconds:12)"), "no 12s chats list poll");
ok(!chats.includes("Duration(seconds:4)"), "no 4s chat poll");
ok(push.includes("incomingFallbackPollNeeded"),
   "incoming poll only when push unhealthy");
ok(!push.includes("Timer.periodic(const Duration(seconds: 2)"), "no 2s incoming poll");
ok(chats.includes("chatReadReceiptNeeded"),
   "read receipt only on new incoming");

// 4. Communities refresh loop fixed.
ok(api.includes("Future<Map<String,dynamic>> communities"),
   "shared cached communities");
ok(menu.includes("community = await ApiClient.instance.communities(force: force);"),
   "My Classes loads communities once in initState, not in build");
ok(!menu.includes("future:ApiClient.instance.getJson('/api/communities')"),
   "no communities fetch in build");
ok(feed.includes("ApiClient.instance.communities()"),
   "feed headers use shared communities cache");

// 5. Notification mark-read guard.
ok(notif.includes("if(hasUnreadNotifications(items))"),
   "mark-read only when unread exist");

// 6. Dead syncOnOpen removed everywhere.
ok(!lib.includes("syncOnOpen"), "syncOnOpen removed");

// 13. Real TrafficStats total meter, native UID rx/tx.
ok(main.includes("TrafficStats.getUidRxBytes"), "native UID rx");
ok(main.includes("TrafficStats.getUidTxBytes"), "native UID tx");
ok(main.includes('"middleschools/data"'), "data method channel");
ok(lite.includes("sampleNativeTraffic"), "dart traffic sampling");
ok(lite.includes("trafficSessionBytes"), "counter reset handling");
ok(read("lib/main.dart").includes("sampleNativeTraffic"),
   "baseline captured at startup");

// Data Saver default ON for new/unset, explicit choice kept.
ok(theme.includes("bool dataSaver = true;"), "data saver field default on");
ok(theme.includes("p.getBool('data_saver') ?? true"),
   "unset data saver restores on");

// No em dash anywhere in app or native code.
ok(!lib.includes("\u2014") && !main.includes("\u2014"), "no em dash");

console.log(`\n${n} core correction checks passed`);
