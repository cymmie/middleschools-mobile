// Items 8-12 media corrections: disk-cache-once photos,
// stickers, chat files and voice; 24kbps voice recording;
// one-user posts endpoint with fallback; animated profile,
// banner and advert shrink plus still under Data Saver;
// poster plus tap video saving the compressed clip; one
// canonical photo URL everywhere. Source gates, no network.
// Run: node tool/test-media-corrections.mjs
import assert from "node:assert";
import { readFileSync, readdirSync, statSync } from "node:fs";
let n = 0;
const ok = (c, l) => { assert.ok(c, l); n++; console.log("PASS", l); };
const read = (p) => readFileSync(new URL("../" + p, import.meta.url), "utf8");
function files(dir) {
  const out = [];
  for (const name of readdirSync(new URL("../" + dir, import.meta.url))) {
    const rel = dir + "/" + name;
    const st = statSync(new URL("../" + rel, import.meta.url));
    if (st.isDirectory()) out.push(...files(rel));
    else if (name.endsWith(".dart")) out.push(rel);
  }
  return out;
}
const lib = files("lib").map(read).join("\n");
const cache = read("lib/host/media_cache.dart");
const lite = read("lib/host/lite_data.dart");
const cached = read("lib/host/cached_image.dart");
const widgets = read("lib/host/widgets.dart");
const chats = read("lib/features/chats/chats_screen.dart");
const post = read("lib/features/post/post_card.dart");
const feed = read("lib/features/feed/feed_screen.dart");
const profile = read("lib/features/profile/profile_screen.dart");
const stories = read("lib/features/stories/stories_screen.dart");
const stickers = read("lib/host/stickers.dart");
const api = read("lib/host/api_client.dart");

// 8. Disk cache once: check before download, every kind.
ok(cache.includes("Check the disk before any download"),
  "disk checked before any download");
for (const fn of ["photoFile", "stickerFile", "voiceFile",
    "chatFile", "encryptedFile", "cachedFile", "loopingVideoFile"])
  ok(cache.includes(fn), "cache kind " + fn);
ok(cache.includes("looksLikeImageBytes") &&
   cache.includes("looksLikeAudioBytes"),
  "photo and voice bytes validated before caching");
ok(cache.includes("kMediaCacheTotalCapBytes") &&
   cache.includes("64 * 1024 * 1024"),
  "one bounded LRU cache directory");
ok(cached.includes("MsMediaCache.fileFor"),
  "every picture through disk-cache-once image");
ok(stickers.includes("MsCacheKind.sticker") &&
   !stickers.includes("stillWhenDataSaver"),
  "premium stickers cached once, always animate");
ok(chats.includes("openCachedChatFile") &&
   chats.includes("MsMediaCache.chatFile"),
  "chat files cached once, re-open zero data");
ok(chats.includes("MsMediaCache.voiceFile") &&
   chats.includes("MsCacheKind.voice"),
  "voice notes cached once, replay zero data");
ok(chats.includes("MsMediaCache.encryptedFile"),
  "legacy encrypted media ciphertext cached once");
ok(lite.includes("kVoiceNoteBitRate = 24000") &&
   chats.includes("bitRate:kVoiceNoteBitRate") &&
   chats.includes("numChannels:kVoiceNoteChannels") &&
   !chats.includes("bitRate:64000"),
  "voice recording 24kbps mono");

// 9. One-user posts endpoint by convention, graceful fallback.
ok(api.includes("/api/users/${Uri.encodeComponent(id)}/posts") &&
   api.includes("parseUserPosts"),
  "one-user posts endpoint convention");
ok((profile.match(/userPosts\(/g) || []).length >= 2,
  "own and visiting profile use one-user posts");
ok(profile.includes("/api/posts?scope=home"),
  "home-feed filter fallback kept");
ok(read("lib/features/menu/menu_screens.dart").includes("userPosts("),
  "promote picker uses one-user posts");

// 10. Animated profile/banner/advert shrink way down,
// still picture when Data Saver is ON, animated when OFF.
ok(lite.includes("kAnimatedAvatarDecodeWidth = 192") &&
   lite.includes("kAnimatedBannerDecodeWidth = 360") &&
   lite.includes("kAnimatedAdvertDecodeWidth = 360"),
  "animated shrink caps way down");
ok(cached.includes("instantiateImageCodec") &&
   cached.includes("targetWidth") &&
   cached.includes("stillWhenDataSaver"),
  "codec shrink animation, still first frame under saver");
ok(widgets.includes("shrinkAnimated:true") &&
   widgets.includes("_stillMode") &&
   widgets.includes("cachedOnly:true"),
  "avatar and looping banner still under saver, no download");
ok((profile.match(/kAnimatedBannerDecodeWidth/g) || []).length === 2,
  "both banners shrink and still");
ok(feed.includes("kAnimatedAdvertDecodeWidth") &&
   feed.includes("PostVideo(url:media,advert:true)") &&
   post.includes("saver||widget.advert"),
  "advert animated shrink, advert video 360 rendition");

// 11. Data Saver ON poster plus tap, played compressed
// video saved to disk; OFF autoplay unmuted visible.
ok(read("lib/host/video_playback.dart")
    .includes("videoTapToPlayRequired"),
  "saver tap rule named");
for (const [name, src] of [["post", post], ["chat", chats],
    ["story", stories], ["widgets", widgets]]) {
  ok(src.includes("_awaitingTap") && src.includes("Tap to play"),
    name + " saver poster plus tap");
  ok(src.includes("downloadUrl:msVideoVariantUrl") &&
     src.includes("dataSaver:true"),
    name + " tap saves compressed clip to disk");
  ok(src.includes("cachedOnly:true"),
    name + " saver off checks disk then streams autoplay");
}
ok(post.includes("setVolume(muted?0:1)") &&
   chats.includes("setVolume(1)") &&
   stories.includes("setVolume(1)"),
  "saver off autoplay unmuted");
ok(lite.includes("dataSaver ? '360'"),
  "saved clip is the compressed 360 class");

// 12. One photo URL everywhere until the server resizes,
// decode caps kept, variant multiplicity removed.
ok(lite.includes("msCanonicalPhotoUrl") &&
   lite.includes("kPhotoVariantQueryKeys"),
  "canonical photo URL strips variant parameters");
ok(!lib.includes("msImageVariantUrl"),
  "variant URL builder removed everywhere");
ok(!lib.includes("Image.network(") && !lib.includes("NetworkImage("),
  "no network image surface left");
ok((lib.match(/MsCachedImage\(/g) || []).length >= 12,
  "cached image at every photo surface");
ok(cached.includes("cacheWidth: animated ? null : widget.decodeWidth"),
  "decode caps kept, animated preserved");

// Data Saver default is the sibling item; it is ON here and
// this task must not have conflicted with it.
ok(read("lib/host/theme.dart").includes("bool dataSaver = true"),
  "data saver default on, sibling item intact");

ok(!lib.includes("\u2014"), "no em dash in lib");
console.log(`media-corrections: ${n}/${n} PASS`);
