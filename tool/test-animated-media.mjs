// Animated profile/banner + Premium comment stickers + Lite
// video autoplay audit (2026-12-28). Source gates, no network.
import assert from "node:assert";
import { readFileSync, readdirSync, statSync, existsSync } from "node:fs";
let n=0;
const ok=(c,l)=>{assert.ok(c,l);n++;console.log("PASS",l);};
const read=(p)=>readFileSync(new URL("../"+p,import.meta.url),"utf8");
function files(dir){const out=[];for(const name of readdirSync(new URL("../"+dir,import.meta.url))){const rel=dir+"/"+name;const st=statSync(new URL("../"+rel,import.meta.url));if(st.isDirectory())out.push(...files(rel));else if(name.endsWith(".dart"))out.push(rel);}return out;}
const lib=files("lib").map(read).join("\n");
const stickers=read("lib/host/stickers.dart");
const post=read("lib/features/post/post_card.dart");
const chats=read("lib/features/chats/chats_screen.dart");
const profile=read("lib/features/profile/profile_screen.dart");
const widgets=read("lib/host/widgets.dart");

// One real animated catalog shared by chat and comments.
ok((stickers.match(/'[a-z0-9-]+'/g)||[]).length>=83,"sticker catalog 83 ids");
ok(stickers.includes("stickerEmojiIds")&&stickers.includes("stickerCharIds"),"emoji and characters tabs catalog");
ok(stickers.includes("/stickers/$id.webp"),"animated webp sticker url");
ok(chats.includes("export '../../host/stickers.dart';"),"chat uses shared sticker catalog");
ok(post.includes("import '../../host/stickers.dart';"),"comments use shared sticker catalog");
ok(!post.includes("const stickers=['"),"comment sheet no fake emoji sticker list");
ok(post.includes("MsAnimatedSticker(id:id,size:64)"),"comment picker shows animated stickers");
ok(post.includes("commentStickerText(sticker)"),"comment sends real sticker id");
ok(post.includes("commentStickerId('${m['text'] ?? ''}')"),"comment renders real sticker id");
ok(post.includes("size:96"),"comment animated sticker size");
ok(stickers.includes("gaplessPlayback:true"),"animated sticker gapless playback");
ok(!stickers.includes("cacheWidth:")&&stickers.includes("MsCacheKind.sticker"),"animated sticker cached once, no resize still frame");
ok(post.includes("if(premium){ sendSticker(id); }"),"comment stickers premium gated");
ok(chats.includes("MsAnimatedSticker(id:p.stickerId,size:132)"),"chat animated sticker renders");

// Animated profile picture and banner: video loop, GIF/WebP.
ok(widgets.includes("isAnimatedImageMediaUrl"),"animated gif webp detected");
ok(widgets.includes("shrinkAnimated:true")&&widgets.includes("stillWhenDataSaver:true"),"avatar animated shrinks off, still under saver");
ok((profile.match(/kAnimatedBannerDecodeWidth/g)||[]).length===2,"both profile banners animated shrink cap");
ok(profile.includes("picker.pickImage(source:ImageSource.gallery);"),"profile picker no flattening re-encode");
ok(!profile.includes("imageQuality:72"),"profile picker no jpeg quality flatten");
ok(profile.includes("ext=='gif'?'image/gif'")&&profile.includes("ext=='webp'?'image/webp'"),"gif webp mime preserved");
ok(profile.includes("5*1024*1024"),"profile picture banner 5mb lite guard");
ok(widgets.includes("MsLoopingVideo")&&widgets.includes("await c.setLooping(true);")&&widgets.includes("await c.setVolume(0);"),"video avatar banner muted loop autoplay");
ok(profile.includes("uploadLiteMedia(f.path,kind,mime,poster:false)"),"video avatar banner compressed lite upload");

// Lite video autoplay: unmuted, no tap, visible only, dispose.
ok(lib.includes("Tap to play")&&lib.includes("_awaitingTap"),"tap to play only as saver poster gate");
ok(read("lib/host/video_playback.dart").includes("videoTapToPlayRequired"),"saver poster plus tap rule");
for(const path of ["lib/features/post/post_card.dart","lib/features/stories/stories_screen.dart","lib/features/chats/chats_screen.dart","lib/host/widgets.dart"]){
  const src=read(path);
  ok(src.includes("MsVideoVisibility")||src.includes("vpEvaluate"),path+" visibility gated");
  ok(src.includes("cachedOnly:true")||src.includes("loopingVideoFile")||src.includes("downloadUrl:msVideoVariantUrl"),path+" lite stream or cache once");
}
ok(post.includes("await c.setVolume(muted?0:1);"),"post video unmuted autoplay");
ok(chats.includes("await c.setVolume(1);"),"chat video unmuted autoplay");
ok(read("lib/features/stories/stories_screen.dart").includes("await ctl.setVolume(1);"),"story video unmuted autoplay");
ok(lib.includes("MsAudibleArbiter"),"one audible video arbiter");
ok(!lib.includes("\u2014"),"no em dash in lib");
console.log(`animated-media: ${n}/${n} PASS`);
