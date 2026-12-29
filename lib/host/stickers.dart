import 'package:flutter/material.dart';
import 'api_client.dart';
import 'cached_image.dart';
import 'media_cache.dart';
import 'expo_icons.dart';
import 'theme.dart';

/// Real Premium animated stickers, exactly the PWA set served as
/// animated WebP at /stickers/<id>.webp (STICKERS_EMOJI and
/// STICKERS_CHAR in the PWA). Chat and post comments share this
/// one catalog so a sticker sent from either surface is the same
/// animated file everywhere, never a plain emoji character.
const stickerEmojiIds=['beaming','birthday-cake','blowing-kiss','books','cat',
  'clapping','cold','crying','exploding-head','fire','flushed','football',
  'glowing-star','graduation-cap','grinning','handshake','heart-eyes','hot',
  'hushed','joy-tears','party-popper','partying','pencil','pleading',
  'pouting','rainbow','raised-eyebrow','raising-hands','red-heart','rocket',
  'rofl','sleepy','slight-smile','smiling','sobbing','star-struck',
  'sunglasses','thinking','thumbs-up','trophy','wink','wow','yum'];
const stickerCharIds=['baby-chick','bear','bird','butterfly','cat-face',
  'cow-face','crab','crying-cat','dog','dolphin','dragon','fox','frog',
  'front-facing-chick','grinning-cat','hatching-chick','hear-no-evil-monkey',
  'heart-eyes-cat','honeybee','joy-cat','kangaroo','kissing-cat','lion',
  'octopus','otter','owl','panda','penguin','pouting-cat','rabbit',
  'rooster-dj-chicken-closest','see-no-evil-monkey','sloth','snail',
  'speak-no-evil-monkey','turtle','unicorn','weary-cat','whale','wry-cat'];
bool isStickerId(String id)=>RegExp(r'^[a-z0-9-]+$').hasMatch(id)&&
  (stickerEmojiIds.contains(id)||stickerCharIds.contains(id));
String stickerUrl(String id)=>'${ApiClient.base}/stickers/$id.webp';

/// Comment sticker wire format, shared with chat legacy payloads:
/// MS_STICKER:<real sticker id>. A legacy emoji character after
/// the prefix is not a sticker id and stays plain text.
String commentStickerText(String id)=>'MS_STICKER:$id';
/// Correction 16: every sticker spelling renders the
/// animated sticker, never raw MS_STICKER text. Accepts
/// MS_STICKER:<id>, a bare id, <id>.webp, /stickers/<id>.webp
/// and the full sticker URL, in any case. A legacy emoji
/// character after the prefix is not a sticker id and
/// stays plain text.
String? msStickerIdFromValue(dynamic value){
  var v='${value ?? ''}'.trim();
  if(v.isEmpty || v=='null') return null;
  if(v.startsWith('MS_STICKER:')) v=v.substring(11).trim();
  // Full URL or path: keep the last segment only.
  v=v.split('?').first.split('#').first;
  if(v.contains('/')) v=v.split('/').last;
  v=v.toLowerCase();
  if(v.endsWith('.webp')) v=v.substring(0,v.length-5);
  if(v.endsWith('.gif')) v=v.substring(0,v.length-4);
  if(v.endsWith('.png')) v=v.substring(0,v.length-4);
  return isStickerId(v)?v:null;
}
String? commentStickerId(String text){
  final t=text.trim();
  if(!t.startsWith('MS_STICKER:')) return null;
  return msStickerIdFromValue(t);
}

/// Animated sticker image. Premium stickers always
/// animate, Data Saver or not: no resize, no still frame.
/// Lite comes from the small source file downloaded once
/// into the disk cache (check before download), then
/// served from file at zero data in picker, chat and
/// comments alike.
class MsAnimatedSticker extends StatelessWidget {
  final String id; final double size;
  const MsAnimatedSticker({super.key,required this.id,this.size=96});
  @override Widget build(BuildContext c){
    final url=stickerUrl(id);
    return MsCachedImage(url:url,
      cacheKind:MsCacheKind.sticker,
      width:size,height:size,fit:BoxFit.contain,
      gaplessPlayback:true,
      errorBuilder:()=>SizedBox(width:size,height:size,
        child:Icon(ExpoIcons.emoji_emotions_outlined,
          size:size*0.4,color:MsColors.muted)));
  }
}
