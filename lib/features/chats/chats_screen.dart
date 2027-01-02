import 'dart:async';
import '../../host/expo_icons.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show min, Random;
import 'dart:typed_data' show Uint8List;
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../../host/media_cache.dart';
import '../../host/network.dart';
import '../../host/lite_media.dart';
import '../../host/video_playback.dart';
import '../../host/stickers.dart';
export '../../host/stickers.dart';
import '../../host/crypto_keys.dart';
import '../../host/offline.dart';
import '../../host/push_calls.dart';
import '../../host/realtime.dart';
import '../../host/cache_sync.dart';
import '../menu/menu_screens.dart';
import '../calls/call_screen.dart';
import '../friends/friends_screen.dart';
import '../profile/profile_screen.dart';
import '../post/post_card.dart';
import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:video_player/video_player.dart';
import 'package:path_provider/path_provider.dart';


/// Chat payloads match the PWA exactly (app.js/app2.js sendPayload,
/// sendChatImage, toggleRecord, messageBubble): JSON {kind:'text',
/// text}, {kind:'sticker',sticker:id}, media {kind:'image'|'audio'|
/// 'video'|'file',url,mediaKey,mime,...}. Voice adds duration (and
/// PWA peaks). Reply is embedded reply:{name,text}; forwarded is a
/// count. Since v0.3.17 new DM/group messages are sent PLAIN (not
/// encrypted): POST body {to?, plain:"<payload JSON>",
/// payload:{...}, clientId:<uuid>} and media bytes upload plain
/// via /api/upload kind=chat. No chat key, peer public key or group
/// wrap is needed to send, so a new message is instant. The
/// end-to-end encrypted label stays on screen as directed. OLD
/// encrypted rows (ciphertext+iv, media with iv) still decrypt with
/// the archived keys exactly as before; keys are never touched,
/// rotated or dropped. See docs/plain-chat-protocol.md.
/// Quoted message carried inside a reply payload, PWA shape
/// reply:{name,text}. Rendered by mediaBubble above the bubble.
typedef ReplyQuote=({String name,String text});
Map<String,dynamic>? _replyJson(ReplyQuote? reply)=>
  (reply==null||reply.text.trim().isEmpty)?null
    :{'name':reply.name,'text':reply.text};
String textPayload(String text,{ReplyQuote? reply,int forwarded=0})=>
  jsonEncode({'kind':'text','text':text,
    if(_replyJson(reply)!=null)'reply':_replyJson(reply),
    if(forwarded>0)'forwarded':forwarded});
/// Forwarded post preview card, shared PWA/mobile/worker format:
/// {kind:'post',postId,title,author:{id,name,avatar},authorName,
/// media,thumb,forwarded}. Worker rebuilds preview fields from the
/// real post row (normalizePostPayload), so they cannot be spoofed.
String postPayload({required String postId,String title='',
    String authorId='',String authorName='',String? authorAvatar,
    String? media,String? thumb,int forwarded=1})=>jsonEncode({
  'kind':'post','postId':postId,'title':title,
  'author':{'id':authorId,'name':authorName,'avatar':authorAvatar},
  'authorName':authorName,'media':media,'thumb':thumb,
  if(forwarded>0)'forwarded':forwarded});
String stickerPayload(String id,{ReplyQuote? reply,int forwarded=0})=>
  jsonEncode({'kind':'sticker','sticker':id,
    if(_replyJson(reply)!=null)'reply':_replyJson(reply),
    if(forwarded>0)'forwarded':forwarded});
String mediaPayload({required String kind,required String mediaKey,
    String iv='',required String mime,double? duration,String? name,
    String url='',String? caption,ReplyQuote? reply,int forwarded=0})=>
  jsonEncode({'kind':kind,'mediaKey':mediaKey,
  if(iv.isNotEmpty)'iv':iv,
  if(url.isNotEmpty)'url':url,
  'mime':mime,
  if(duration!=null)'duration':(duration*10).round()/10,
  if(name!=null&&name.isNotEmpty)'name':name,
  if(caption!=null&&caption.trim().isNotEmpty)'caption':caption.trim(),
  if(_replyJson(reply)!=null)'reply':_replyJson(reply),
  if(forwarded>0)'forwarded':forwarded});
/// Fresh clientId UUID (v4) per send, as the deployed backend
/// protocol requires. Forwarding generates a new one per friend.
String newClientId(){
  final r=Random.secure();
  final b=List<int>.generate(16,(_)=>r.nextInt(256));
  b[6]=(b[6]&0x0f)|0x40; b[8]=(b[8]&0x3f)|0x80;
  String h(int i,int n)=>b.sublist(i,i+n)
    .map((e)=>e.toRadixString(16).padLeft(2,'0')).join();
  return '${h(0,4)}-${h(4,2)}-${h(6,2)}-${h(8,2)}-${h(10,6)}';
}
/// Canonical plain send bodies, exact deployed backend protocol:
/// DM {to, plain:"<payload JSON>", payload:{...}, clientId:<uuid>},
/// group the same minus to. plainText/encrypted are extra aliases
/// the backend ignores; plain + payload + clientId are canonical.
Map<String,dynamic> plainDmBody(String to,String payload,
    {String? clientId})=>{'to':to,'plain':payload,
  'payload':_payloadObject(payload),'clientId':clientId??newClientId(),
  'plainText':payload,'encrypted':false};
Map<String,dynamic> plainGroupBody(String payload,
    {String? clientId})=>{'plain':payload,
  'payload':_payloadObject(payload),'clientId':clientId??newClientId(),
  'plainText':payload,'encrypted':false};
Map<String,dynamic> _payloadObject(String payload){
  try{
    final o=jsonDecode(payload);
    if(o is Map) return Map<String,dynamic>.from(o);
  }catch(_){}
  return {'kind':'text','text':payload};
}
/// Plain payload carried by a server message row, or null when the
/// row is an OLD encrypted message (ciphertext+iv) that must go
/// through archived-key decrypt. Accepts every plain shape the
/// backend may return: plain / plainText / plain_text string,
/// payload as string or object, text when encrypted is false, and
/// ciphertext-as-plain when iv is empty/'plain'/'none'.
String? plainFromServer(Map<String,dynamic> m){
  for(final k in ['plain','plainText','plain_text']){
    final v=m[k];
    if(v is String&&v.isNotEmpty) return v;
    if(v is Map) return jsonEncode(v);
  }
  final payload=m['payload'];
  if(payload is String&&payload.isNotEmpty) return payload;
  if(payload is Map) return jsonEncode(payload);
  final iv='${m['iv'] ?? ''}'.trim().toLowerCase();
  final ct=m['ciphertext'];
  if(ct is String&&ct.isNotEmpty&&
      (iv.isEmpty||iv=='plain'||iv=='none'||m['encrypted']==false))
    return ct;
  if(m['encrypted']==false&&m['text'] is String&&
      (m['text'] as String).isNotEmpty) return m['text'] as String;
  return null;
}
/// True for an old encrypted row still needing archived-key decrypt.
bool isOldEncrypted(Map<String,dynamic> m)=>
  plainFromServer(m)==null&&'${m['ciphertext'] ?? ''}'.isNotEmpty&&
  '${m['iv'] ?? ''}'.isNotEmpty;

/// Delta chat sync: after the first full history load, every
/// silent sync asks only for rows newer than the newest server
/// message already on screen (?since=), driven by FCM push.
/// The cursor steps back 1ms so a message sharing the newest
/// timestamp is never skipped; the merge dedupes by id. If a
/// server ignores since and returns full history, the same
/// merge still lands correctly.
int chatSinceCursor(List<Map<String,dynamic>> messages){
  var cursor=0;
  for(final m in messages){
    if('${m['id']}'.startsWith('tmp-')) continue;
    final t=(m['createdAt'] as num?)?.toInt() ??
      int.tryParse('${m['createdAt'] ?? m['created_at'] ?? ''}') ?? 0;
    if(t>cursor) cursor=t;
  }
  return cursor<=0?0:cursor-1;
}
/// Merge delta rows into the visible history: known ids update
/// in place (status, tombstone, edited plain), new ids append
/// in server order, deletedIds drop out. Visible order of
/// existing bubbles never changes.
List<Map<String,dynamic>> mergeChatDelta(
    List<Map<String,dynamic>> visible,
    List<Map<String,dynamic>> delta,
    {List<dynamic> deletedIds=const[]}){
  final deleted={for(final id in deletedIds) '$id'};
  final out=[for(final m in visible)
    if(!deleted.contains('${m['id']}')) m];
  final index={for(var i=0;i<out.length;i++) '${out[i]['id']}':i};
  for(final m in delta){
    final id='${m['id']}';
    if(deleted.contains(id)) continue;
    final at=index[id];
    if(at!=null){
      // Update in place so a decrypt finishing on the delta row
      // lands on the visible bubble. Keep locally decrypted
      // plain if the delta row carries none (old encrypted
      // rows re-sent by the cursor step).
      final oldPlain=out[at]['plain'];
      out[at].addAll(m);
      if(m['plain']==null&&oldPlain!=null) out[at]['plain']=oldPlain;
    } else {
      index[id]=out.length;
      out.add(m);
    }
  }
  return out;
}
/// A read receipt is sent only when there is something new to
/// mark read: first open, or a delta carrying an incoming
/// message newer than the last receipt. Never per sync tick.
bool chatReadReceiptNeeded({required bool firstLoad,
    required int lastReceiptCursor,
    required List<Map<String,dynamic>> deltaRows}){
  if(firstLoad) return true;
  for(final m in deltaRows){
    if(m['fromMe']==true) continue;
    final t=(m['createdAt'] as num?)?.toInt() ??
      int.tryParse('${m['createdAt'] ?? m['created_at'] ?? ''}') ?? 0;
    if(t>lastReceiptCursor) return true;
  }
  return false;
}
/// Push kinds that can change a chat surface. Empty kind is
/// treated as chat-relevant (legacy payloads), likes/comments/
/// friend pushes never reload chats.
bool isChatPushKind(String kind)=>
  kind.isEmpty||kind=='message'||kind=='group_message';
/// WhatsApp-style forwarded label for a bubble.
String forwardedLabel(int count)=>count<=0?''
  :count>=5?'Forwarded many times':'Forwarded';

/// Correction 2 (v0.3.44): call-history cards in the DM
/// timeline, same as the PWA screenshot. Missed voice/video
/// incoming cards say Tap to call back, a missed incoming
/// video card also offers Record video note, answered cards
/// show the real duration, outgoing unanswered shows
/// No answer. The backend only returns terminal calls, so a
/// ringing or still-connected call never paints as missed.
String callCardKind(Map<String,dynamic> c)=>
  c['kind']=='video'?'video':'voice';
bool callCardAnswered(Map<String,dynamic> c)=>c['status']=='answered';
bool callCardMissed(Map<String,dynamic> c)=>
  c['fromMe']!=true&&!callCardAnswered(c);
bool callCardCanRecordVideoNote(Map<String,dynamic> c)=>
  callCardKind(c)=='video'&&callCardMissed(c);
String formatCallCardDuration(dynamic seconds){
  final sec=seconds is num?seconds.round()
    :int.tryParse('${seconds ?? ''}')??0;
  final v=sec<0?0:sec;
  return '${v~/60}:${(v%60).toString().padLeft(2,'0')}';
}
String callCardTitle(Map<String,dynamic> c)=>callCardMissed(c)
  ?'Missed ${callCardKind(c)} call'
  :(callCardKind(c)=='video'?'Video call':'Voice call');
String callCardSubtitle(Map<String,dynamic> c)=>callCardAnswered(c)
  ?formatCallCardDuration(c['duration'])
  :(callCardMissed(c)?'Tap to call back':'No answer');
int _timelineTs(dynamic v)=>v is num?v.toInt()
  :int.tryParse('${v ?? ''}')??0;
/// Messages and call cards in one chronological timeline.
/// Stable on equal timestamps (message before call card, then
/// original order), so the list never reshuffles under the
/// student while reading.
List<Map<String,dynamic>> dmTimelineItems(
    List<Map<String,dynamic>> messages,
    List<Map<String,dynamic>> calls){
  final items=<Map<String,dynamic>>[
    for(var i=0;i<messages.length;i++)
      {'ts':_timelineTs(messages[i]['createdAt']),'ord':i*2,
       'message':messages[i]},
    for(var i=0;i<calls.length;i++)
      {'ts':_timelineTs(calls[i]['createdAt']),'ord':i*2+1,
       'call':calls[i]},
  ];
  items.sort((a,b){
    final t=(a['ts'] as int).compareTo(b['ts'] as int);
    return t!=0?t:(a['ord'] as int).compareTo(b['ord'] as int);
  });
  return items;
}
/// One call-history card. Tap calls back only on a missed
/// incoming card; Record video note is its own button and
/// never triggers the callback.
class CallHistoryCard extends StatelessWidget {
  final Map<String,dynamic> call;
  final String clockText;
  final VoidCallback? onCallBack;
  final VoidCallback? onRecordVideoNote;
  const CallHistoryCard({super.key,required this.call,
    required this.clockText,this.onCallBack,this.onRecordVideoNote});
  @override Widget build(BuildContext c){
    final own=call['fromMe']==true;
    final missed=callCardMissed(call);
    final video=callCardKind(call)=='video';
    final fg=own?Colors.white:MsColors.black;
    final subColor=own?Colors.white70:MsColors.muted;
    return Align(
      alignment:own?Alignment.centerRight:Alignment.centerLeft,
      child:Container(
        margin:const EdgeInsets.only(bottom:7),
        constraints:BoxConstraints(minWidth:230,
          maxWidth:MediaQuery.of(c).size.width*0.78),
        decoration:BoxDecoration(
          color:own?MsColors.black:Colors.white,
          borderRadius:BorderRadius.only(
            topLeft:const Radius.circular(16),
            topRight:const Radius.circular(16),
            bottomLeft:Radius.circular(own?16:5),
            bottomRight:Radius.circular(own?5:16)),
          border:own?null:Border.all(color:MsColors.line),
          boxShadow:const [BoxShadow(color:Color(0x14000000),
            blurRadius:10,offset:Offset(0,4))]),
        child:Column(mainAxisSize:MainAxisSize.min,children:[
          InkWell(
            onTap:missed?onCallBack:null,
            borderRadius:BorderRadius.circular(16),
            child:Padding(
              padding:const EdgeInsets.fromLTRB(11,8,11,8),
              child:Row(children:[
                Container(width:44,height:44,
                  decoration:BoxDecoration(shape:BoxShape.circle,
                    color:own?Colors.white24
                      :const Color(0xFFE9E4D8)),
                  child:Icon(video?ExpoIcons.videocam_outlined
                      :ExpoIcons.call_outlined,size:22,
                    color:missed?MsColors.red:fg)),
                const SizedBox(width:12),
                Expanded(child:Column(
                  crossAxisAlignment:CrossAxisAlignment.start,
                  mainAxisSize:MainAxisSize.min,children:[
                    Text(callCardTitle(call),
                      style:TextStyle(color:fg,fontSize:17,
                        fontWeight:FontWeight.w800)),
                    Text(callCardSubtitle(call),
                      style:TextStyle(color:subColor,fontSize:13,
                        fontWeight:FontWeight.w600)),
                  ])),
                const SizedBox(width:8),
                Text(clockText,
                  style:TextStyle(color:subColor,fontSize:10)),
              ]))),
          if(callCardCanRecordVideoNote(call)) ...[
            const Divider(height:1,color:MsColors.line),
            SizedBox(width:double.infinity,child:TextButton(
              onPressed:onRecordVideoNote,
              child:const Text('Record video note',
                style:TextStyle(color:MsColors.red,
                  fontWeight:FontWeight.w800)))),
          ],
        ])));
  }
}

class ChatPayload {
  final String kind; // text|sticker|image|audio|video|file|unavailable|legacy-media|legacy-sticker
  final String text; final String stickerId; final String mediaKey;
  final String iv; final String mime; final double? duration;
  final String url;
  final List<double> peaks; final String name; final String caption;
  final String legacyUrl; final String legacyKind;
  final String replyName; final String replyText; final String raw;
  final int forwarded;
  /// kind 'post' preview card fields (worker format).
  final String postId; final String postTitle;
  final String postAuthorId; final String postAuthorName;
  final String postAuthorAvatar; final String postMedia;
  final String postThumb;
  const ChatPayload({required this.kind,required this.raw,this.text='',
    this.stickerId='',this.mediaKey='',this.iv='',this.mime='',
    this.duration,this.peaks=const[],this.name='',this.caption='',
    this.legacyUrl='',this.legacyKind='',this.replyName='',this.replyText='',
    this.url='',this.forwarded=0,this.postId='',this.postTitle='',
    this.postAuthorId='',this.postAuthorName='',this.postAuthorAvatar='',
    this.postMedia='',this.postThumb=''});
  bool get isMediaKind=>
    kind=='image'||kind=='audio'||kind=='video'||kind=='file';
  /// Old media: bytes AES-GCM encrypted, iv present. Decrypt only.
  bool get isEncryptedMedia=>isMediaKind&&mediaKey.isNotEmpty&&iv.isNotEmpty;
  /// New plain media: readable bytes at url (or /media/<mediaKey>).
  bool get isPlainMedia=>isMediaKind&&iv.isEmpty&&
    (url.isNotEmpty||mediaKey.isNotEmpty);
  String get mediaUrl=>url.isNotEmpty?url
    :mediaKey.isNotEmpty?'/media/$mediaKey':'';
}
ChatPayload parseChatPayload(String plain){
  if(plain.startsWith('MS_STICKER:')){
    final v=plain.substring(11).trim();
    final id=msStickerIdFromValue(v);
    return id!=null
      ? ChatPayload(kind:'sticker',stickerId:id,raw:plain)
      : ChatPayload(kind:'legacy-sticker',text:v,raw:plain);
  }
  if(plain.startsWith('MS_MEDIA:')){
    try{
      final m=Map<String,dynamic>.from(jsonDecode(plain.substring(9)) as Map);
      return ChatPayload(kind:'legacy-media',raw:plain,
        legacyUrl:'${m['url'] ?? ''}',legacyKind:'${m['kind'] ?? ''}',
        mime:'${m['mime'] ?? ''}',caption:'${m['caption'] ?? ''}',
        name:'${m['name'] ?? ''}',
        forwarded:m['forwarded'] is num?(m['forwarded'] as num).toInt():0);
    }catch(_){ return ChatPayload(kind:'text',text:plain,raw:plain); }
  }
  try{
    final o=jsonDecode(plain);
    if(o is Map && o['kind'] is String){
      final m=Map<String,dynamic>.from(o);
      final reply=m['reply'] is Map
        ? Map<String,dynamic>.from(m['reply'] as Map)
        : const <String,dynamic>{};
      final author=m['author'] is Map
        ? Map<String,dynamic>.from(m['author'] as Map)
        : const <String,dynamic>{};
      ChatPayload make(String kind)=>ChatPayload(kind:kind,raw:plain,
        postId:'${m['postId'] ?? ''}',
        postTitle:'${m['title'] ?? m['text'] ?? ''}',
        postAuthorId:'${author['id'] ?? m['authorId'] ?? ''}',
        postAuthorName:'${author['name'] ?? m['authorName'] ?? ''}',
        postAuthorAvatar:'${author['avatar'] ?? m['authorAvatar'] ?? ''}',
        postMedia:'${m['media'] ?? m['image'] ?? ''}',
        postThumb:'${m['thumb'] ?? ''}',
        text:'${m['text'] ?? ''}',stickerId:'${m['sticker'] ?? ''}',
        mediaKey:'${m['mediaKey'] ?? m['key'] ?? ''}',iv:'${m['iv'] ?? ''}',
        url:'${m['url'] ?? m['mediaUrl'] ?? ''}',
        mime:'${m['mime'] ?? ''}',
        duration:m['duration'] is num?(m['duration'] as num).toDouble():null,
        peaks:((m['peaks'] as List?)??[]).whereType<num>()
          .map((e)=>e.toDouble()).toList(),
        name:'${m['name'] ?? ''}',caption:'${m['caption'] ?? ''}',
        replyName:'${reply['name'] ?? ''}',replyText:'${reply['text'] ?? ''}',
        forwarded:m['forwarded'] is num?(m['forwarded'] as num).toInt():0);
      switch(m['kind']){
        case 'text': return make('text');
        case 'sticker':
          final sid=msStickerIdFromValue(
            m['sticker'] ?? m['stickerId']);
          return sid!=null
            ? ChatPayload(kind:'sticker',stickerId:sid,raw:plain,
                replyName:'${reply['name'] ?? ''}',
                replyText:'${reply['text'] ?? ''}',
                forwarded:m['forwarded'] is num
                  ? (m['forwarded'] as num).toInt() : 0)
            : ChatPayload(kind:'text',text:'Sticker',raw:plain);
        case 'image': case 'video': case 'file': return make('${m['kind']}');
        case 'audio': case 'voice': return make('audio');
        case 'unavailable': return make('unavailable');
        case 'post': return make('post');
      }
    }
  }catch(_){}
  // Plain text: messages sent by older mobile builds, rendered as
  // text exactly like the PWA renders non-JSON message text.
  return ChatPayload(kind:'text',text:plain,raw:plain);
}
String payloadPreview(String plain){
  final p=parseChatPayload(plain);
  if(p.caption.trim().isNotEmpty&&p.kind!='legacy-media') return p.caption.trim();
  switch(p.kind){
    case 'image': return 'Photo';
    case 'audio': return 'Voice message';
    case 'video': return 'Video';
    case 'file': return 'File';
    case 'sticker': case 'legacy-sticker': return 'Sticker';
    case 'legacy-media':
      return p.legacyKind=='image'?'Photo'
        :p.legacyKind=='audio'?'Voice message':'File';
    case 'unavailable': return 'Message unavailable, restoring in a moment';
    case 'post': return p.postTitle.trim().isNotEmpty
      ? 'Shared post: ${p.postTitle.trim()}'
      : 'Shared post by ${p.postAuthorName.isEmpty?'Student':p.postAuthorName}';
    default: return p.text;
  }
}

/// Decrypted plaintext cache, keyed by message id, on this device
/// only (shared_preferences, scoped to the signed-in student).
/// Reopening a chat paints from here instantly instead of
/// decrypting the whole history again on every sync.
class PlainCache {
  static Map<String,String>? _mem;
  static String _loadedFor='';
  static bool _dirty=false;
  static String get _key=>'ms-plain-cache-${ApiClient.instance.myId}';
  static Future<Map<String,String>> load() async {
    if(_mem!=null && _loadedFor==ApiClient.instance.myId) return _mem!;
    _loadedFor=ApiClient.instance.myId;
    try{
      final p=await SharedPreferences.getInstance();
      final raw=p.getString(_key);
      _mem=raw==null?{}:Map<String,String>.from(
        (jsonDecode(raw) as Map).map((k,v)=>MapEntry('$k','$v')));
    }catch(_){ _mem={}; }
    return _mem!;
  }
  static void put(String scope,String id,String plain){
    _mem??={}; _mem!['$scope:$id']=plain; _dirty=true;
  }
  static Future<void> flush() async {
    if(!_dirty||_mem==null) return;
    _dirty=false;
    final map=_mem!;
    if(map.length>3000){
      final keys=map.keys.toList();
      for(final k in keys.sublist(0,map.length-3000)) map.remove(k);
    }
    try{
      final p=await SharedPreferences.getInstance();
      await p.setString(_key,jsonEncode(map));
    }catch(_){}
  }
}

/// Chat media attach: picture, video, file or camera. Bytes are
/// encrypted with the chat key before upload, exactly like the
/// PWA, so only chat members can ever read them.
typedef PickedMedia=({String path,String name,String mime,String kind,double? duration});
Future<PickedMedia?> pickChatMedia(BuildContext c) async {
  final choice=await showModalBottomSheet<String>(context:c,showDragHandle:true,
    backgroundColor:Colors.transparent,
    builder:(sheet)=>SafeArea(child:Container(
      margin:const EdgeInsets.fromLTRB(12,0,12,12),
      padding:const EdgeInsets.fromLTRB(16,4,16,14),
      decoration:msCardDecoration(sheet,radius:22),
      child:Column(mainAxisSize:MainAxisSize.min,
        crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Attach',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
        const SizedBox(height:4),
        const Text('Picture, video or file. It travels inside the message.',
          style:TextStyle(color:MsColors.muted,fontSize:12)),
        const SizedBox(height:12),
        Row(children:[
          for(final o in [
            (ExpoIcons.photo_outlined,'Picture','picture',const Color(0xFFDFF5E6),MsColors.green),
            (ExpoIcons.videocam_outlined,'Video','video',const Color(0xFFFFE3E3),MsColors.red),
            (ExpoIcons.attach_file,'File','file',const Color(0xFFFFF0C2),Color(0xFFB8860B)),
            (ExpoIcons.camera_alt_outlined,'Camera','camera',const Color(0xFFFFEAD1),Color(0xFFD97706)),
          ]) Expanded(child:InkWell(
            onTap:()=>Navigator.pop(sheet,o.$3),
            borderRadius:BorderRadius.circular(16),
            child:Padding(padding:const EdgeInsets.symmetric(vertical:4),
              child:Column(children:[
                Container(width:46,height:46,
                  decoration:BoxDecoration(color:o.$4,borderRadius:BorderRadius.circular(16)),
                  child:Icon(o.$1,size:23,color:o.$5)),
                const SizedBox(height:6),
                Text(o.$2,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:12)),
              ])))),
        ]),
      ]))));
  if(choice==null) return null;
  if(choice=='file'){
    final r=await FilePicker.platform.pickFiles();
    final f=r?.files.single; if(f==null||f.path==null) return null;
    final ext=(f.extension??'').toLowerCase();
    final mime=ext=='pdf'?'application/pdf':ext=='mp4'?'video/mp4'
      :(ext=='jpg'||ext=='jpeg')?'image/jpeg':ext=='png'?'image/png'
      :ext=='mp3'?'audio/mpeg':ext=='m4a'?'audio/mp4'
      :ext=='txt'?'text/plain':'application/octet-stream';
    return (path:f.path!,name:f.name,mime:mime,kind:'file',duration:null);
  }
  final picker=ImagePicker();
  final f=choice=='video'
    ? await picker.pickVideo(source:ImageSource.gallery)
    : await picker.pickImage(source:choice=='camera'?ImageSource.camera:ImageSource.gallery,imageQuality:AppSettings.instance.dataSaver?55:72,maxWidth:AppSettings.instance.dataSaver?960:1280,maxHeight:AppSettings.instance.dataSaver?960:1280);
  if(f==null) return null;
  final lower=f.name.toLowerCase();
  return (path:f.path,name:f.name,
    mime:f.mimeType??(choice=='video'
      ?(lower.endsWith('.mov')?'video/quicktime'
        :lower.endsWith('.webm')?'video/webm':'video/mp4')
      :'image/jpeg'),
    kind:choice=='video'?'video':'image',duration:null);
}
/// Legacy marker, kept only for the Assistant picture flow, which
/// is not end-to-end encrypted chat. DM/group never send this.
String mediaMarker(Map<String,dynamic> up,PickedMedia m,{String caption=''}){
  final url='${up['url'] ?? up['key'] ?? ''}';
  return 'MS_MEDIA:${jsonEncode({'url':url,'kind':m.kind,'mime':m.mime,
    if(caption.trim().isNotEmpty)'caption':caption.trim()})}';
}
/// Upload picked media PLAIN (v0.3.17): every kind (image, video,
/// voice, file) goes through POST /api/upload multipart file with
/// kind=chat, which returns {key,url}; bytes stay readable in R2
/// so safeguarding can review them. Payload carries mediaKey,
/// url=/media/<key>, mime, duration, caption, name, reply,
/// forwarded, and no iv. Returns the plain payload JSON string.
Future<String> uploadPlainChatMedia(PickedMedia m,
    {String caption='',ReplyQuote? reply,int forwarded=0}) async {
  final kind=m.kind=='image'?'image':m.kind=='audio'?'audio'
    :m.kind=='video'?'video':'file';
  // Lite: chat videos compress on the phone first (LowQuality
  // 24fps MP4), exactly like post/story. The old path uploaded
  // the camera original and rejected anything over about 6MB
  // before compression ever ran. Non-video files keep the cap.
  final isVideo=m.mime.startsWith('video');
  if(!isVideo && await File(m.path).length()>5900000)
    throw Exception('That file is too big to send in chat (about 6MB max).');
  // The 5.9MB chat cap is enforced inside uploadLiteMedia
  // after compression and before any upload bytes move
  // (problem 4), for video and every other kind alike.
  final up=await uploadLiteMedia(m.path,'chat',m.mime,
      maxBytes:5900000);
  final mediaKey=up.key;
  final url=up.url;
  if(url.isEmpty) throw Exception('Upload failed.');
  return mediaPayload(kind:kind,mediaKey:mediaKey,url:url,
    mime:up.mime.isEmpty?m.mime:up.mime,
    duration:m.duration,name:kind=='file'?m.name:null,
    caption:caption,reply:reply,forwarded:forwarded);
}
/// Resolves an encrypted-media payload to plaintext bytes. The
/// screen supplies candidate chat secrets (winning combo first).
typedef ChatMediaDecryptor=Future<List<int>?> Function(ChatPayload payload);
final _mediaBytesCache=<String,Future<List<int>?>>{};
Future<List<int>?> fetchEncryptedMedia(
    ChatPayload p,List<List<int>> secretCandidates){
  final cached=_mediaBytesCache[p.mediaKey];
  if(cached!=null) return cached;
  final future=() async {
    try{
      final url=ApiClient.instance.mediaUrl(p.mediaKey);
      // Ciphertext disk-cache-once (item 8): check the
      // disk before any download, save the encrypted
      // bytes exactly as served, decrypt from the
      // archived keys on every open. Plaintext is never
      // written to the disk cache. An oversize legacy
      // object falls back to the old direct fetch.
      List<int>? cipher;
      final cached=await MsMediaCache.encryptedFile(url);
      if(cached!=null) cipher=await cached.readAsBytes();
      if(cipher==null){
        final res=await ApiClient.instance.sharedClient.get(Uri.parse(url),
          headers:ApiClient.instance.mediaHeadersFor(url))
          .timeout(const Duration(seconds:30));
        if(res.statusCode!=200) return null;
        cipher=res.bodyBytes;
      }
      final seen=<String>{};
      for(final secret in secretCandidates){
        if(secret.isEmpty||!seen.add(base64Encode(secret))) continue;
        try{
          return await KeyService.instance
            .decryptMediaBytes(SecretKey(secret),cipher,p.iv);
        }catch(_){}
      }
      return null;
    }catch(_){ return null; }
  }();
  while(_mediaBytesCache.length>=24) _mediaBytesCache.remove(_mediaBytesCache.keys.first);
  _mediaBytesCache[p.mediaKey]=future;
  // A failed attempt (key not resolved yet) must not poison the
  // cache; the next build with better candidates retries.
  future.then((v){ if(v==null) _mediaBytesCache.remove(p.mediaKey); });
  return future;
}
String _mediaExt(String mime,String fallback){
  switch(mime){
    case 'audio/mp4': return 'm4a';
    case 'audio/webm': return 'webm';
    case 'audio/ogg': return 'ogg';
    case 'audio/mpeg': return 'mp3';
    case 'video/mp4': return 'mp4';
    case 'video/webm': return 'webm';
    case 'video/quicktime': return 'mov';
    case 'image/png': return 'png';
    case 'image/webp': return 'webp';
    case 'image/gif': return 'gif';
    case 'application/pdf': return 'pdf';
    default: return fallback;
  }
}
Future<File> _writeTempMedia(ChatPayload p,List<int> bytes,String fallback) async {
  final dir=await getTemporaryDirectory();
  final f=File('${dir.path}/chat_${p.mediaKey.hashCode}.${_mediaExt(p.mime,fallback)}');
  if(!await f.exists()||await f.length()!=bytes.length)
    await f.writeAsBytes(bytes,flush:true);
  return f;
}

/// Open a plain/legacy chat file from the disk cache:
/// check the disk before any download, download once,
/// then copy to a temp file the external viewer can
/// read. Re-opening the same file costs zero data.
Future<bool> openCachedChatFile(ChatPayload p,String url) async {
  final cached=await MsMediaCache.chatFile(url);
  if(cached==null) return false;
  final bytes=await cached.readAsBytes();
  final f=await _writeTempMedia(p,bytes,'bin');
  return launchUrl(Uri.file(f.path),
    mode:LaunchMode.externalApplication);
}

Widget mediaBubble(BuildContext c,String plain,bool own,
    {ChatMediaDecryptor? decryptor}){
  final p=parseChatPayload(plain);
  final fg=own?Colors.white:MsColors.black;
  Widget content;
  switch(p.kind){
    case 'legacy-sticker':
      content=Text(p.text,style:const TextStyle(fontSize:56,height:1.1));
      break;
    case 'sticker':
      content=MsAnimatedSticker(id:p.stickerId,size:132);
      break;
    case 'image':
      // Plain media (no iv) renders straight from its URL; old
      // encrypted media still decrypts with archived keys.
      content=p.isPlainMedia
        ? _plainImage(c,p,own)
        : _EncryptedImage(payload:p,decryptor:decryptor,own:own);
      break;
    case 'audio':
      content=p.isPlainMedia
        ? VoiceBubble(url:ApiClient.instance.mediaUrl(p.mediaUrl),
            own:own,duration:p.duration,peaks:p.peaks)
        : _EncryptedVoice(payload:p,decryptor:decryptor,own:own);
      break;
    case 'video':
      content=p.isPlainMedia
        ? _ChatVideo(payload:p,own:own)
        : _ChatVideo(payload:p,own:own,decryptor:decryptor);
      break;
    case 'file':
      content=ListTile(contentPadding:EdgeInsets.zero,dense:true,
        leading:Icon(ExpoIcons.insert_drive_file_outlined,color:fg,size:28),
        title:Text(p.name.isEmpty?'File':p.name,
          style:TextStyle(color:fg,fontWeight:FontWeight.w700),
          maxLines:1,overflow:TextOverflow.ellipsis),
        subtitle:Text('File - tap to open',
          style:TextStyle(color:own?Colors.white60:MsColors.muted)),
        onTap:() async {
          if(p.isPlainMedia){
            final url=ApiClient.instance.mediaUrl(p.mediaUrl);
            try{
              if(!await openCachedChatFile(p,url)) {
                throw Exception('file');
              }
            }catch(_){
              if(c.mounted) snack(c,'File could not be opened on this device.');
            }
            return;
          }
          final bytes=decryptor==null?null:await decryptor(p);
          if(bytes==null){ if(c.mounted) snack(c,'File could not be opened on this device.'); return; }
          final f=await _writeTempMedia(p,bytes,'bin');
          await launchUrl(Uri.file(f.path),mode:LaunchMode.externalApplication);
        });
      break;
    case 'unavailable':
      content=Row(mainAxisSize:MainAxisSize.min,children:[
        Icon(ExpoIcons.schedule,size:15,color:own?Colors.white70:MsColors.muted),
        const SizedBox(width:6),
        Flexible(child:Text('Message unavailable, restoring in a moment',
          style:TextStyle(color:fg)))]);
      break;
    case 'legacy-media':
      content=_legacyMediaBubble(c,p,own);
      break;
    case 'post':
      content=_postPreviewCard(c,p,own);
      break;
    default:
      content=Text(p.text,
        style:TextStyle(color:fg,fontSize:14,height:1.35,
          fontWeight:FontWeight.w600));
  }
  // Legacy media renders its own caption; never show it twice.
  Widget inner;
  if(p.kind=='legacy-media'||(p.replyText.isEmpty&&p.caption.isEmpty)){
    inner=content;
  }else{
  inner=Column(crossAxisAlignment:CrossAxisAlignment.start,
    mainAxisSize:MainAxisSize.min,children:[
    if(p.replyText.isNotEmpty) Container(
      margin:const EdgeInsets.only(bottom:6),
      padding:const EdgeInsets.fromLTRB(9,6,9,6),
      decoration:BoxDecoration(
        color:own?const Color(0x33FFFFFF):const Color(0xFFF0EBDD),
        borderRadius:BorderRadius.circular(10)),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,
        mainAxisSize:MainAxisSize.min,children:[
        if(p.replyName.isNotEmpty) Text(p.replyName,
          style:TextStyle(color:fg,fontSize:11.5,fontWeight:FontWeight.w900)),
        Text(p.replyText,maxLines:2,overflow:TextOverflow.ellipsis,
          style:TextStyle(color:own?Colors.white70:MsColors.muted,fontSize:12)),
      ])),
    content,
    if(p.caption.isNotEmpty) Padding(
      padding:const EdgeInsets.fromLTRB(5,7,5,2),
      child:Text(p.caption,style:TextStyle(color:fg,fontSize:14,height:1.35,
        fontWeight:FontWeight.w600))),
  ]);
  }
  if(p.forwarded<=0) return inner;
  final muted=own?Colors.white60:MsColors.muted;
  return Column(crossAxisAlignment:CrossAxisAlignment.start,
    mainAxisSize:MainAxisSize.min,children:[
    Padding(padding:const EdgeInsets.only(left:2,bottom:3),
      child:Row(mainAxisSize:MainAxisSize.min,children:[
        Icon(ExpoIcons.share,size:12,color:muted),
        const SizedBox(width:3),
        Text(forwardedLabel(p.forwarded),
          style:TextStyle(color:muted,fontSize:11,
            fontStyle:FontStyle.italic,fontWeight:FontWeight.w600)),
      ])),
    inner,
  ]);
}
/// Forwarded post preview card inside a DM/group bubble: thumb,
/// author and title; the Forwarded label is added by mediaBubble.
/// Tap fetches the real post (/api/posts/:id) and opens the Post
/// screen. Never renders the raw payload JSON.
Widget _postPreviewCard(BuildContext c,ChatPayload p,bool own){
  final fg=own?Colors.white:MsColors.black;
  final muted=own?Colors.white70:MsColors.muted;
  final thumb=p.postThumb.isNotEmpty?p.postThumb
    :(RegExp(r'\.(mp4|webm|mov)$',caseSensitive:false)
        .hasMatch(p.postMedia)?'':p.postMedia);
  final thumbUrl=ApiClient.instance.mediaUrl(thumb);
  final isVideo=RegExp(r'\.(mp4|webm|mov)$',caseSensitive:false)
    .hasMatch(p.postMedia);
  return InkWell(
    borderRadius:BorderRadius.circular(12),
    onTap:() async {
      if(p.postId.isEmpty){ snack(c,'That post is not available.'); return; }
      try{
        final r=await ApiClient.instance.getJson('/api/posts/${p.postId}')
          as Map;
        final post=r['post'] is Map
          ? Map<String,dynamic>.from(r['post'] as Map) : null;
        if(post==null) throw Exception('missing');
        if(c.mounted) Navigator.push(c,MaterialPageRoute(
          builder:(_)=>CommentsScreen(postId:p.postId,post:post)));
      }catch(_){
        if(c.mounted) snack(c,'That post is not available.');
      }
    },
    child:Container(width:232,
      decoration:BoxDecoration(
        color:own?const Color(0x33FFFFFF):const Color(0xFFF0EBDD),
        borderRadius:BorderRadius.circular(12)),
      clipBehavior:Clip.antiAlias,
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,
        mainAxisSize:MainAxisSize.min,children:[
        if(thumbUrl.isNotEmpty)
          MsCachedImage(url:thumbUrl,
            width:232,height:140,fit:BoxFit.cover,decodeWidth:696,
            errorBuilder:()=>const SizedBox(width:232,height:140,
              child:Icon(ExpoIcons.broken_image_outlined,size:34)))
        else if(isVideo)
          SizedBox(width:232,height:120,child:Center(child:Icon(
            ExpoIcons.play_circle_outline,size:44,color:muted))),
        Padding(padding:const EdgeInsets.fromLTRB(10,8,10,9),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,
            mainAxisSize:MainAxisSize.min,children:[
            Row(children:[
              MsAvatar(name:p.postAuthorName.isEmpty
                  ?'Student':p.postAuthorName,
                imageUrl:p.postAuthorAvatar,radius:11),
              const SizedBox(width:6),
              Expanded(child:Text(
                p.postAuthorName.isEmpty?'Student':p.postAuthorName,
                maxLines:1,overflow:TextOverflow.ellipsis,
                style:TextStyle(color:fg,fontSize:12.5,
                  fontWeight:FontWeight.w900))),
            ]),
            if(p.postTitle.trim().isNotEmpty) Padding(
              padding:const EdgeInsets.only(top:5),
              child:Text(p.postTitle.trim(),maxLines:3,
                overflow:TextOverflow.ellipsis,
                style:TextStyle(color:fg,fontSize:13.5,height:1.3,
                  fontWeight:FontWeight.w600))),
            Padding(padding:const EdgeInsets.only(top:5),
              child:Text('Tap to open post',
                style:TextStyle(color:muted,fontSize:11,
                  fontWeight:FontWeight.w700))),
          ])),
      ])));
}
Widget _legacyMediaBubble(BuildContext c,ChatPayload p,bool own){
  final fg=own?Colors.white:MsColors.black;
  final url=ApiClient.instance.mediaUrl(p.legacyUrl);
  if(p.legacyKind=='image'&&url.isNotEmpty){
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      InkWell(onTap:()=>showMsImageViewer(c,url),
        borderRadius:BorderRadius.circular(12),
        child:ClipRRect(borderRadius:BorderRadius.circular(12),
          child:MsCachedImage(url:url,width:232,height:190,
            fit:BoxFit.cover,decodeWidth:696,
            autoDownloadGate:!own,
            errorBuilder:()=>const SizedBox(width:232,height:190,
              child:Icon(ExpoIcons.broken_image_outlined,size:34))))),
      if(p.caption.isNotEmpty) Padding(
        padding:const EdgeInsets.fromLTRB(5,7,5,2),
        child:Text(p.caption,style:TextStyle(
          color:fg,fontSize:14,height:1.35,fontWeight:FontWeight.w600))),
    ]);
  }
  if(p.legacyKind=='audio'&&url.isNotEmpty) return VoiceBubble(url:url,own:own);
  if(p.legacyKind=='video'&&url.isNotEmpty){
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      _ChatVideo(payload:p,own:own),
      if(p.caption.isNotEmpty) Padding(
        padding:const EdgeInsets.fromLTRB(5,7,5,2),
        child:Text(p.caption,style:TextStyle(
          color:fg,fontSize:14,height:1.35,fontWeight:FontWeight.w600))),
    ]);
  }
  return ListTile(contentPadding:EdgeInsets.zero,dense:true,
    leading:Icon(ExpoIcons.insert_drive_file_outlined,
      color:fg,size:28),
    title:Text('File',style:TextStyle(color:fg)),
    subtitle:Text('File - tap to open',
      style:TextStyle(color:own?Colors.white60:MsColors.muted)),
    onTap:() async {
      // Legacy file: disk-cache once, never a fresh
      // browser download on every tap.
      if(!await openCachedChatFile(p,url) && c.mounted) {
        snack(c,'File could not be opened on this device.');
      }
    });
}
Widget _plainImage(BuildContext c,ChatPayload p,bool own){
  final url=ApiClient.instance.mediaUrl(p.mediaUrl);
  return InkWell(
    onTap:()=>showMsImageViewer(c,url),
    borderRadius:BorderRadius.circular(12),
    child:ClipRRect(borderRadius:BorderRadius.circular(12),
      child:MsCachedImage(url:url,
        width:232,height:190,fit:BoxFit.cover,decodeWidth:696,
        autoDownloadGate:!own,
        errorBuilder:()=>SizedBox(width:232,height:190,
          child:Icon(ExpoIcons.broken_image_outlined,size:34,
            color:own?Colors.white60:MsColors.muted)))));
}
/// Chat video bubble (plain, legacy and old encrypted
/// alike, item 11). Data Saver OFF autoplays UNMUTED
/// with no tap while properly in view. Data Saver ON
/// shows a play surface and loads nothing until the tap;
/// that tap saves the compressed clip to the disk cache
/// (plain/legacy) so a rewatch costs zero data, while an
/// encrypted clip decrypts from the archived keys after
/// the tap exactly as before. One audible video at a
/// time app-wide, pauses when partly scrolled away and
/// disposes its controller when fully offscreen,
/// covered or backgrounded. It never leaves the app to
/// a browser and never downloads while offscreen.
class _ChatVideo extends StatefulWidget {
  final ChatPayload payload; final bool own;
  final ChatMediaDecryptor? decryptor;
  const _ChatVideo({required this.payload,required this.own,
    this.decryptor});
  @override State<_ChatVideo> createState()=>_ChatVideoState();
}
class _ChatVideoState extends State<_ChatVideo>
    with WidgetsBindingObserver, MsVideoVisibility {
  VideoPlayerController? controller; bool ready=false;
  bool failed=false; bool userPaused=false; bool _wasEligible=false;
  bool _loading=false; bool _streamRetried=false; int _loadGen=0;
  bool _playRequested=false; bool _tapStarted=false;
  MsCacheCancelToken? _downloadToken;
  bool get _saver=>AppSettings.instance.dataSaver;
  // Mobile-data autoplay switch OFF (problem 12) and the
  // received-media auto-download choice both wait for the
  // tap exactly like Data Saver; the tap downloads the
  // compressed clip to disk and plays it.
  bool get _autoDownloadGate=>!widget.own && !_tapStarted &&
      !MsNetwork.instance.autoDownloadAllowed;
  bool get _awaitingTap=>(_saver ||
      MsNetwork.instance.mobileAutoplayGateActive ||
      _autoDownloadGate) && !_tapStarted;
  bool get _encrypted => widget.decryptor!=null;
  String get _url => ApiClient.instance.mediaUrl(
      widget.payload.legacyUrl.isNotEmpty
          ? widget.payload.legacyUrl
          : widget.payload.mediaUrl);
  // Per-student resume (Correction 4): the media key is
  // the stable identity for plain and encrypted clips
  // alike; legacy clips fall back to the canonical URL.
  // Account and identity are captured at load so a save
  // on dispose never lands under another student.
  String _resumeAccount=''; String _resumeIdentity='';
  String get _identity=>widget.payload.mediaKey.isNotEmpty
      ? 'chat-media:${widget.payload.mediaKey}'
      : msVideoResumeIdentity(url:_url);
  void _remember({bool force=false}){
    final c=controller; if(c==null) return;
    unawaited(MsVideoResumeStore.remember(
      accountId:_resumeAccount,identity:_resumeIdentity,
      position:c.value.position,duration:c.value.duration,
      force:force));
  }
  @override void initState(){ super.initState(); vpInit();
    MsNetwork.instance.addListener(_onGate);
    AppSettings.instance.addListener(_onGate);
    MsNetwork.instance.refresh();
  }
  void _onGate(){ if(mounted){ setState((){}); vpSchedule(); } }
  @override void didChangeDependencies(){
    super.didChangeDependencies(); vpDeps();
  }
  @override void dispose(){
    _downloadToken?.cancel();
    MsNetwork.instance.removeListener(_onGate);
    AppSettings.instance.removeListener(_onGate);
    _loadGen++; vpDispose(); _disposeController(); super.dispose();
  }
  void _disposeController(){
    // Mid-load dispose sits at zero; never clear the
    // saved place it never reached.
    if(ready) _remember(force:true);
    MsAudibleArbiter.release(this);
    controller?.removeListener(_tick);
    controller?.dispose(); controller=null; ready=false;
  }
  void _tick(){
    final c=controller;
    if(c!=null && c.value.isPlaying){
      _playRequested=false;
      _remember();
    }
    if(c!=null && c.value.hasError && !failed && mounted){
      if(!_encrypted && !_streamRetried){
        _streamRetried=true; _disposeController();
        MsMediaCache.evict(_url);
        setState((){});
        vpSchedule();
      } else {
        setState(()=>failed=true);
      }
      return;
    }
    if(mounted && ready) setState((){});
  }
  bool get _eligible => vpSurfaceVisible &&
      shouldAutoplayVideo(vpFraction,vpViewportFraction);
  @override void vpEvaluate(){
    if(!mounted) return;
    if(vpFraction==0 || !vpSurfaceVisible){
      _wasEligible=false;
      // Scrolled away: abort the cache download at once
      // instead of finishing it in the background
      // (problem 9). Returning re-taps/reloads cleanly.
      if(_loading){ _downloadToken?.cancel(); _loading=false; }
      if(controller!=null){ _disposeController(); setState((){}); }
      return;
    }
    final eligible=_eligible;
    if(eligible && !_wasEligible){ userPaused=false; _playRequested=false; }
    _wasEligible=eligible;
    if(!eligible){
      if(controller!=null && controller!.value.isPlaying){
        MsAudibleArbiter.release(this);
        controller!.pause();
        _remember(force:true);
        if(mounted && ready) setState((){});
      }
      return;
    }
    if(failed) return;
    if(_awaitingTap) return;
    if(controller==null && !_loading) _load();
    else if(ready && controller!=null &&
        !controller!.value.isPlaying && !userPaused &&
        !_playRequested) {
      _playRequested=true;
      _play();
    }
  }
  Future<void> _play() async {
    final c=controller; if(c==null) return;
    MsAudibleArbiter.claim(this,(){
      userPaused=true; controller?.pause();
      _remember(force:true);
      if(mounted && ready) setState((){});
    });
    try {
      await c.setVolume(1);
      await c.play();
    } catch(_){}
    if(mounted) setState((){});
  }
  Future<void> _load() async {
    _loading=true;
    final gen=++_loadGen;
    _resumeAccount=ApiClient.instance.myId;
    _resumeIdentity=_identity;
    VideoPlayerController c;
    if(_encrypted){
      final bytes=await widget.decryptor!(widget.payload);
      if(!mounted || gen!=_loadGen){ _loading=false; return; }
      if(bytes==null){
        _loading=false;
        if(mounted) setState(()=>failed=true);
        return;
      }
      final f=await _writeTempMedia(widget.payload,bytes,'mp4');
      if(!mounted || gen!=_loadGen){ _loading=false; return; }
      if(!_eligible){ _loading=false; return; }
      c=VideoPlayerController.file(f);
    } else {
      final url=_url;
      // A gate tap (Data Saver, mobile autoplay OFF, or
      // auto-download) saves the compressed clip to disk;
      // ungated autoplay Range-streams at once.
      final saver=_saver || _tapStarted;
      final token=MsCacheCancelToken();
      _downloadToken=token;
      final file=_streamRetried
          ? null
          : saver
              ? await MsMediaCache.videoFile(url,
                  downloadUrl:msVideoVariantUrl(url,dataSaver:true),
                  cancelToken:token)
              : await MsMediaCache.videoFile(url,cachedOnly:true);
      if(token.isCancelled){ _loading=false; return; }
      if(!mounted || gen!=_loadGen){ _loading=false; return; }
      if(!_eligible){ _loading=false; return; }
      c=file!=null
          ? VideoPlayerController.file(file)
          : VideoPlayerController.networkUrl(Uri.parse(msVideoVariantUrl(url,dataSaver:saver)),
              httpHeaders:ApiClient.instance.mediaHeadersFor(url) ?? {});
    }
    controller=c;
    c.addListener(_tick);
    try {
      await c.initialize().timeout(const Duration(seconds:90));
    } catch(_){
      _loading=false;
      if(!mounted || controller!=c) return;
      _disposeController();
      if(!_encrypted && !_streamRetried){
        _streamRetried=true;
        await MsMediaCache.evict(_url);
        if(mounted) setState((){});
        vpSchedule();
      } else if(mounted) {
        setState(()=>failed=true);
      }
      return;
    }
    _loading=false;
    if(!mounted || controller!=c) return;
    // Continue where this student stopped; gated clips
    // only load after the tap, so tap-to-play stands.
    final resumeAt=await MsVideoResumeStore.restore(
      accountId:_resumeAccount,identity:_resumeIdentity,
      duration:c.value.duration);
    if(!mounted || controller!=c) return;
    try {
      await c.setLooping(true);
      await c.setVolume(1);
      if(resumeAt!=null) await c.seekTo(resumeAt);
    } catch(_){}
    if(mounted) setState(()=>ready=true);
    vpSchedule();
  }
  Future<void> _toggle() async {
    if(_awaitingTap){
      _tapStarted=true; userPaused=false; _wasEligible=false;
      if(mounted) setState((){});
      vpSchedule();
      return;
    }
    if(failed){
      _streamRetried=false; failed=false; userPaused=false;
      _disposeController();
      if(mounted) setState((){});
      vpSchedule();
      return;
    }
    final c=controller; if(c==null) return;
    if(c.value.isPlaying){
      userPaused=true;
      MsAudibleArbiter.release(this);
      await c.pause();
      _remember(force:true);
      if(mounted) setState((){});
    } else {
      userPaused=false; _playRequested=true;
      await _play();
    }
  }
  @override Widget build(BuildContext c){
    vpSchedule();
    final ctl=controller;
    if(_awaitingTap)
      return SizedBox(width:232,height:160,child:InkWell(
        onTap:_toggle,borderRadius:BorderRadius.circular(12),
        child:ClipRRect(borderRadius:BorderRadius.circular(12),
          child:Stack(fit:StackFit.expand,children:[
            if(!_encrypted && !_autoDownloadGate)
              MsVideoPoster(videoUrl:_url,fit:BoxFit.cover,
                decodeWidth:464)
            else const ColoredBox(color:Colors.black),
            Center(child:Column(mainAxisSize:MainAxisSize.min,
              children:[
                CircleAvatar(radius:26,
                  backgroundColor:Color(0x99000000),
                  child:Icon(ExpoIcons.play_arrow,
                    color:Colors.white,size:30)),
                SizedBox(height:6),
                Text(_autoDownloadGate?'Tap to download':'Tap to play',
                  style:TextStyle(
                  color:Colors.white,fontSize:12,
                  fontWeight:FontWeight.w700))])),
          ]))));
    if((!ready || ctl==null) && !failed && !_encrypted)
      return SizedBox(width:232,height:160,child:ClipRRect(
        borderRadius:BorderRadius.circular(12),
        child:Stack(fit:StackFit.expand,children:[
          MsVideoPoster(videoUrl:_url,fit:BoxFit.cover,
            decodeWidth:464),
          const Center(child:CircularProgressIndicator(
            color:MsColors.yellow)),
        ])));
    if(!ready || ctl==null)
      return SizedBox(width:232,height:160,child:Center(child:
        failed
          ? InkWell(onTap:_toggle,child:Column(
              mainAxisSize:MainAxisSize.min,children:[
              Icon(ExpoIcons.videocam_off_rounded,size:38,
                color:widget.own?Colors.white60:MsColors.muted),
              const SizedBox(height:6),
              Text('Tap to retry',style:TextStyle(
                color:widget.own?Colors.white60:MsColors.muted,
                fontSize:12,fontWeight:FontWeight.w700))]))
          : const CircularProgressIndicator(color:MsColors.yellow)));
    final size=ctl.value.size;
    final ratio=size.height==0?16/9:size.width/size.height;
    return InkWell(
      onTap:_toggle,
      borderRadius:BorderRadius.circular(12),
      child:ClipRRect(borderRadius:BorderRadius.circular(12),
        child:SizedBox(width:232,height:232/ratio,child:Stack(
          alignment:Alignment.center,children:[
          VideoPlayer(ctl),
          if(!ctl.value.isPlaying) Container(width:48,height:48,
            decoration:const BoxDecoration(color:Color(0x99000000),
              shape:BoxShape.circle),
            child:const Icon(ExpoIcons.play_arrow,color:Colors.white,size:28)),
        ]))));
  }
}
class _EncryptedImage extends StatefulWidget {
  final ChatPayload payload; final ChatMediaDecryptor? decryptor; final bool own;
  const _EncryptedImage({required this.payload,required this.decryptor,required this.own});
  @override State<_EncryptedImage> createState()=>_EncryptedImageState();
}
class _EncryptedImageState extends State<_EncryptedImage> {
  bool _tapDownload=false;
  @override void initState(){ super.initState();
    MsNetwork.instance.addListener(_onGate);
    AppSettings.instance.addListener(_onGate);
    if(!widget.own) MsNetwork.instance.refresh();
  }
  @override void dispose(){
    MsNetwork.instance.removeListener(_onGate);
    AppSettings.instance.removeListener(_onGate);
    super.dispose();
  }
  void _onGate(){ if(mounted) setState((){}); }
  @override Widget build(BuildContext c){
    final own=widget.own;
    // Auto-download gate (problem 12): a received encrypted
    // picture does not fetch its ciphertext by itself when
    // the student's choice forbids this network; the tap
    // downloads and decrypts exactly as before.
    if(!own && !_tapDownload &&
        !MsNetwork.instance.autoDownloadAllowed){
      return SizedBox(width:232,height:190,child:InkWell(
        onTap:()=>setState(()=>_tapDownload=true),
        child:const Center(child:Column(mainAxisSize:MainAxisSize.min,
          children:[Icon(ExpoIcons.download_outlined,size:30),
            SizedBox(height:6),
            Text('Tap to download',style:TextStyle(fontSize:12,
              fontWeight:FontWeight.w700))]))));
    }
    return FutureBuilder<List<int>?>(
    future:widget.decryptor==null?Future.value(null):widget.decryptor!(widget.payload),
    builder:(c,snap){
      final data=snap.data;
      if(data==null)
        return SizedBox(width:232,height:190,child:Center(child:Icon(
          snap.connectionState==ConnectionState.done
            ?ExpoIcons.broken_image_outlined:ExpoIcons.photo_outlined,
          size:34,color:own?Colors.white60:MsColors.muted)));
      return InkWell(
        onTap:()=>showDialog<void>(context:c,builder:(d)=>Dialog(
          backgroundColor:Colors.black,insetPadding:const EdgeInsets.all(10),
          child:InteractiveViewer(child:Image.memory(Uint8List.fromList(data),fit:BoxFit.contain,cacheWidth:1080)))),
        borderRadius:BorderRadius.circular(12),
        child:ClipRRect(borderRadius:BorderRadius.circular(12),
          child:Image.memory(Uint8List.fromList(data),width:232,height:190,fit:BoxFit.cover,cacheWidth:696,
            errorBuilder:(_,__,___)=>const SizedBox(width:232,height:190,
              child:Icon(ExpoIcons.broken_image_outlined,size:34)))));
    });
  }
}
class _EncryptedVoice extends StatefulWidget {
  final ChatPayload payload; final ChatMediaDecryptor? decryptor; final bool own;
  const _EncryptedVoice({required this.payload,required this.decryptor,required this.own});
  @override State<_EncryptedVoice> createState()=>_EncryptedVoiceState();
}
class _EncryptedVoiceState extends State<_EncryptedVoice> {
  String? filePath; bool failed=false;
  @override void initState(){ super.initState(); _resolve(); }
  Future<void> _resolve() async {
    final bytes=widget.decryptor==null?null:await widget.decryptor!(widget.payload);
    if(bytes==null){ if(mounted) setState(()=>failed=true); return; }
    final f=await _writeTempMedia(widget.payload,bytes,'m4a');
    if(mounted) setState(()=>filePath=f.path);
  }
  @override Widget build(BuildContext c)=>VoiceBubble(
    own:widget.own,filePath:filePath,
    duration:widget.payload.duration,peaks:widget.payload.peaks,
    unavailable:failed);
}
Widget attachButton(BuildContext c,Future<void> Function() onTap)=>IconButton(
  icon:const Icon(ExpoIcons.add,size:23),tooltip:'Attach picture, video or file',
  visualDensity:VisualDensity.compact,
  constraints:const BoxConstraints(minWidth:36,minHeight:36),
  padding:EdgeInsets.zero,
  onPressed:()=>onTap());

/// Premium stickers: the real animated WebP set the PWA serves,
/// Emoji and Characters tabs exactly like the PWA sticker panel.
void premiumStickerSheet(BuildContext c,Future<void> Function(String) onSticker){
  var tab=0;
  showModalBottomSheet(context:c,showDragHandle:true,
    builder:(sheet)=>StatefulBuilder(builder:(sheet,setSheet){
    final premium=ApiClient.instance.isPremium;
    final ids=tab==0?stickerEmojiIds:stickerCharIds;
    Widget tabButton(String label,int value)=>InkWell(
      onTap:()=>setSheet(()=>tab=value),
      borderRadius:BorderRadius.circular(999),
      child:Container(padding:const EdgeInsets.symmetric(horizontal:14,vertical:6),
        decoration:BoxDecoration(
          color:tab==value?MsColors.black:const Color(0xFFF0EBDD),
          borderRadius:BorderRadius.circular(999)),
        child:Text(label,style:TextStyle(fontWeight:FontWeight.w900,fontSize:12.5,
          color:tab==value?Colors.white:MsColors.black))));
    return SafeArea(child:Padding(
      padding:const EdgeInsets.fromLTRB(14,2,14,16),
      child:Column(mainAxisSize:MainAxisSize.min,
        crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          const Text('Premium stickers',
            style:TextStyle(fontSize:15,fontWeight:FontWeight.w900)),
          const SizedBox(width:8),const MsVerifiedBadge(size:16),
          const Spacer(),tabButton('Emoji',0),const SizedBox(width:6),
          tabButton('Characters',1),
        ]),
        const SizedBox(height:10),
        SizedBox(height:300,child:GridView.builder(
          gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount:5,mainAxisSpacing:8,crossAxisSpacing:8),
          itemCount:ids.length,
          itemBuilder:(_,i){
            final id=ids[i];
            return InkWell(
              onTap:(){
                Navigator.pop(sheet);
                if(premium){ onSticker(id); }
                else Navigator.push(c,MaterialPageRoute(
                  builder:(_)=>const PremiumScreen()));
              },
              borderRadius:BorderRadius.circular(16),
              child:Stack(alignment:Alignment.center,children:[
                Container(decoration:BoxDecoration(
                  color:const Color(0xFFFFF6D6),
                  borderRadius:BorderRadius.circular(16),
                  border:Border.all(color:MsColors.line))),
                Padding(padding:const EdgeInsets.all(6),
                  child:MsAnimatedSticker(id:id,size:64)),
                if(!premium) const Icon(ExpoIcons.lock,size:18),
              ]));
          })),
        if(!premium) ...[
          const SizedBox(height:10),
          FilledButton(
            style:FilledButton.styleFrom(backgroundColor:MsColors.black,
              foregroundColor:MsColors.yellow),
            onPressed:(){Navigator.pop(sheet);Navigator.push(c,
              MaterialPageRoute(builder:(_)=>const PremiumScreen()));},
            child:const Text('Get Premium for stickers - ₦1,000 / 30 days')),
        ],
      ])));
  }));
}

/// Approved conversation composer, Correction 6 mirror: sticker
/// icon LEFT inside the pill, plus attachment inside right, and
/// the black circle mirrors mic/send - empty text shows mic only,
/// typing replaces mic with send. Voice notes are WhatsApp style:
/// hold mic to record, swipe up to lock and keep recording,
/// swipe left to cancel, release to send.
Widget chatComposer(BuildContext c,TextEditingController ctl,String hint,
  Future<void> Function() onSend,Future<void> Function() onAttach,
  Future<void> Function(PickedMedia) onVoice,{bool sending=false,
  Future<void> Function(String)? onSticker,void Function(String)? onChanged}) =>
  _ChatComposer(ctl:ctl,hint:hint,onSend:onSend,onAttach:onAttach,
    onVoice:onVoice,sending:sending,onSticker:onSticker,onChanged:onChanged);
class _ChatComposer extends StatefulWidget {
  final TextEditingController ctl; final String hint;
  final Future<void> Function() onSend;
  final Future<void> Function() onAttach;
  final Future<void> Function(PickedMedia) onVoice;
  final bool sending;
  final Future<void> Function(String)? onSticker;
  final void Function(String)? onChanged;
  const _ChatComposer({required this.ctl,required this.hint,
    required this.onSend,required this.onAttach,required this.onVoice,
    required this.sending,this.onSticker,this.onChanged});
  @override State<_ChatComposer> createState()=>_ChatComposerState();
}
class _ChatComposerState extends State<_ChatComposer> {
  final recorder=AudioRecorder();
  bool recording=false; bool locked=false; bool cancelArmed=false;
  bool _pressing=false; bool _starting=false;
  int seconds=0; Timer? timer; DateTime? startedAt; String? recordPath;
  bool get hasText=>widget.ctl.text.trim().isNotEmpty;
  @override void initState(){
    super.initState();
    widget.ctl.addListener(_onText);
  }
  void _onText(){ if(mounted) setState((){}); }
  @override void dispose(){
    widget.ctl.removeListener(_onText);
    timer?.cancel(); recorder.dispose(); super.dispose();
  }
  Future<void> _startRecording() async {
    if(recording||_starting) return;
    _starting=true;
    try{
      if(!await recorder.hasPermission()){
        if(mounted) snack(context,'Microphone permission is needed for voice notes.');
        return;
      }
      final dir=await getTemporaryDirectory();
      final path='${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      // 24kbps mono voice notes (item 8): about 3KB a
      // second to upload and to download once.
      await recorder.start(const RecordConfig(
        encoder:AudioEncoder.aacLc,
        bitRate:kVoiceNoteBitRate,
        sampleRate:kVoiceNoteSampleRate,
        numChannels:kVoiceNoteChannels),path:path);
      recordPath=path; startedAt=DateTime.now();
      if(!_pressing){ // released before recording actually started
        await recorder.stop();
        try{ await File(path).delete(); }catch(_){}
        recordPath=null; return;
      }
      if(mounted) setState((){recording=true;locked=false;
        cancelArmed=false;seconds=0;});
      timer=Timer.periodic(const Duration(seconds:1),(_){
        if(!mounted) return;
        setState(()=>seconds++);
        if(seconds>=300) _finishRecording(send:true);
      });
    }catch(e){ if(mounted) snack(context,'Recording failed: $e'); }
    finally{ _starting=false; }
  }
  Future<void> _finishRecording({required bool send}) async {
    if(!recording) return;
    timer?.cancel();
    final duration=startedAt==null?seconds.toDouble()
      :DateTime.now().difference(startedAt!).inMilliseconds/1000;
    String? path;
    try{ path=await recorder.stop(); }catch(_){}
    path??=recordPath;
    if(mounted) setState((){recording=false;locked=false;
      cancelArmed=false;seconds=0;});
    recordPath=null; startedAt=null;
    if(path==null) return;
    if(send&&duration>=1){
      await widget.onVoice((path:path,name:'Voice note.m4a',
        mime:'audio/mp4',kind:'audio',duration:duration));
    }else{
      try{ await File(path).delete(); }catch(_){}
      if(send&&mounted) snack(context,'Voice note too short.');
    }
  }
  void _onLongPressMove(LongPressMoveUpdateDetails d){
    if(!recording||locked) return;
    final dx=d.offsetFromOrigin.dx, dy=d.offsetFromOrigin.dy;
    if(dy<-70&&dy.abs()>=dx.abs()){
      setState((){locked=true;cancelArmed=false;});
    }else{
      final armed=dx<-70;
      if(armed!=cancelArmed) setState(()=>cancelArmed=armed);
    }
  }
  Widget _circleButton({required IconData icon,required String tooltip,
      required VoidCallback? onTap,Color bg=MsColors.black,
      Color fg=Colors.white,double scale=1}){
    return Transform.scale(scale:scale,child:Container(width:44,height:44,
      decoration:BoxDecoration(color:bg,shape:BoxShape.circle,
        boxShadow:const [BoxShadow(color:Color(0x33000000),blurRadius:14,offset:Offset(0,6))]),
      child:IconButton(icon:Icon(icon,color:fg,size:20),
        tooltip:tooltip,onPressed:onTap)));
  }
  @override Widget build(BuildContext c){
    final showSend=(hasText&&!recording)||locked;
    return SafeArea(top:false,child:Padding(
      padding:const EdgeInsets.fromLTRB(10,4,10,8),
      child:Row(children:[
        Expanded(child:Container(decoration:msCardDecoration(c,radius:24),
          child:recording
            ? SizedBox(height:40,child:Row(children:[
                const SizedBox(width:14),
                Container(width:10,height:10,decoration:const BoxDecoration(
                  color:MsColors.red,shape:BoxShape.circle)),
                const SizedBox(width:8),
                Text('${seconds~/60}:${(seconds%60).toString().padLeft(2,'0')}',
                  style:const TextStyle(fontWeight:FontWeight.w900)),
                const SizedBox(width:10),
                Expanded(child:Text(
                  cancelArmed?'Release to cancel'
                    :locked?'Recording locked'
                    :'Slide left to cancel, up to lock',
                  style:TextStyle(fontWeight:FontWeight.w700,fontSize:12.5,
                    color:cancelArmed?MsColors.red:MsColors.muted),
                  maxLines:1,overflow:TextOverflow.ellipsis)),
                if(locked) IconButton(
                  icon:const Icon(ExpoIcons.delete_outline,color:MsColors.red,size:21),
                  visualDensity:VisualDensity.compact,
                  constraints:const BoxConstraints(minWidth:36,minHeight:36),
                  padding:EdgeInsets.zero,tooltip:'Cancel voice note',
                  onPressed:()=>_finishRecording(send:false)),
                const SizedBox(width:6),
              ]))
            : Row(children:[
                if(widget.onSticker!=null) ...[
                  const SizedBox(width:6),
                  IconButton(
                    icon:const Icon(ExpoIcons.emoji_emotions_outlined,size:22),
                    visualDensity:VisualDensity.compact,
                    constraints:const BoxConstraints(minWidth:36,minHeight:36),
                    padding:EdgeInsets.zero,tooltip:'Premium stickers',
                    onPressed:()=>premiumStickerSheet(c,widget.onSticker!)),
                ],
                Expanded(child:TextField(controller:widget.ctl,
                  textInputAction:TextInputAction.send,
                  style:const TextStyle(fontSize:14,fontWeight:FontWeight.w600),
                  decoration:InputDecoration(hintText:widget.hint,filled:false,
                    border:InputBorder.none,enabledBorder:InputBorder.none,
                    focusedBorder:InputBorder.none,
                    contentPadding:EdgeInsets.fromLTRB(
                      widget.onSticker!=null?4:16,10,4,10)),
                  onChanged:widget.onChanged,
                  onSubmitted:(_)=>widget.onSend())),
                attachButton(c,widget.onAttach),
                const SizedBox(width:4),
              ]))),
        const SizedBox(width:7),
        if(showSend)
          _circleButton(icon:ExpoIcons.send_rounded,tooltip:'Send',
            onTap:widget.sending?null:(){
              if(locked){ _finishRecording(send:true); }
              else widget.onSend();
            })
        else
          GestureDetector(
            onTap:(){
              if(!recording&&mounted)
                snack(context,'Hold the mic to record a voice note.');
            },
            onLongPressStart:(_){ _pressing=true; _startRecording(); },
            onLongPressMoveUpdate:_onLongPressMove,
            onLongPressEnd:(_){
              _pressing=false;
              if(recording&&!locked)
                _finishRecording(send:!cancelArmed);
            },
            onLongPressCancel:(){
              _pressing=false;
              if(recording&&!locked) _finishRecording(send:false);
            },
            child:Stack(clipBehavior:Clip.none,alignment:Alignment.center,
              children:[
              if(recording&&!locked) Positioned(top:-40,child:Container(
                width:30,height:30,
                decoration:BoxDecoration(color:Colors.white,shape:BoxShape.circle,
                  border:Border.all(color:MsColors.line),
                  boxShadow:const [BoxShadow(color:Color(0x22000000),blurRadius:8,offset:Offset(0,3))]),
                child:const Icon(ExpoIcons.lock_outline,size:15))),
              Transform.scale(scale:recording?1.3:1,child:Container(
                width:44,height:44,
                decoration:BoxDecoration(
                  color:recording?MsColors.red:MsColors.black,
                  shape:BoxShape.circle,
                  boxShadow:const [BoxShadow(color:Color(0x33000000),blurRadius:14,offset:Offset(0,6))]),
                child:const Icon(ExpoIcons.mic_rounded,color:Colors.white,size:20))),
            ])),
      ])));
  }
}

/// In-app voice-note player. Plays a decrypted temp file,
/// or a plain/legacy voice URL checked against the disk
/// cache before any download and saved there once, so
/// replaying a voice note costs zero data (item 8).
class VoiceBubble extends StatefulWidget {
  final String url; final bool own; final String? filePath;
  final double? duration; final List<double> peaks; final bool unavailable;
  const VoiceBubble({super.key,this.url='',required this.own,this.filePath,
    this.duration,this.peaks=const[],this.unavailable=false});
  @override State<VoiceBubble> createState()=>_VoiceBubbleState();
}
class _VoiceBubbleState extends State<VoiceBubble> {
  final player=AudioPlayer(); bool playing=false; bool started=false;
  @override void dispose(){player.dispose();super.dispose();}
  Future<void> toggle() async {
    try{
      if(playing){ await player.pause(); }
      else if(started){ await player.resume(); }
      else if(widget.filePath!=null){
        await player.play(DeviceFileSource(widget.filePath!));
        started=true;
      } else if(widget.url.isNotEmpty){
        final cached=await MsMediaCache.cachedFile(widget.url,
            kind:MsCacheKind.voice);
        final file=cached ?? await MsMediaCache.voiceFile(widget.url);
        if(file!=null){
          await player.play(DeviceFileSource(file.path));
        } else {
          // Oversize or failed cache download: fetch once
          // through the shared client WITH the session
          // cookie header /media/ requires, into a temp
          // file, and play that. UrlSource sent no cookie
          // and every fallback died with HTTP 401
          // (problem 5).
          final res=await ApiClient.instance.sharedClient.get(
            Uri.parse(widget.url),
            headers:ApiClient.instance.mediaHeadersFor(widget.url))
            .timeout(const Duration(seconds:30));
          if(res.statusCode!=200 || res.bodyBytes.isEmpty){
            throw Exception('voice download ${res.statusCode}');
          }
          final dir=await getTemporaryDirectory();
          final ext=widget.url.split('?').first.split('.').last;
          final tmp=File('${dir.path}/voice_${widget.url.hashCode}'
              '.${ext.length<=4?ext:'m4a'}');
          await tmp.writeAsBytes(res.bodyBytes,flush:true);
          await player.play(DeviceFileSource(tmp.path));
        }
        started=true;
      } else {
        if(mounted) snack(context,'Voice note is still loading.');
        return;
      }
      if(mounted) setState(()=>playing=!playing);
      player.onPlayerComplete.first.then((_) {
        if(mounted) setState((){playing=false;started=false;});
      });
    }catch(e){ if(mounted) snack(context,'Voice note could not play.'); }
  }
  String fmtDuration(double sec){
    final s=sec.round();
    return '${s~/60}:${(s%60).toString().padLeft(2,'0')}';
  }
  @override Widget build(BuildContext c){
    final fg=widget.own?Colors.white:MsColors.black;
    final bars=widget.peaks.isNotEmpty
      ? widget.peaks.take(28).map((p)=>4.0+p.clamp(0.0,1.0)*20).toList()
      : [for(var i=0;i<12;i++) 6.0+(i%4)*4];
    return Row(mainAxisSize:MainAxisSize.min,children:[
      InkWell(onTap:widget.unavailable?null:toggle,
        customBorder:const CircleBorder(),child:Container(
        width:40,height:40,
        decoration:BoxDecoration(shape:BoxShape.circle,
          color:widget.own?MsColors.yellow:MsColors.black),
        child:Icon(playing?ExpoIcons.pause:ExpoIcons.play_arrow,
          color:widget.own?MsColors.black:Colors.white))),
      const SizedBox(width:8),
      Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(widget.unavailable?'Voice note unavailable':'Voice note',
          style:TextStyle(color:fg,fontWeight:FontWeight.w800)),
        Row(children:[for(final h in bars) Container(
          width:3,height:h,margin:const EdgeInsets.only(right:2,top:4),
          decoration:BoxDecoration(color:fg.withValues(alpha:0.55),
            borderRadius:BorderRadius.circular(2)))]),
        if(widget.duration!=null) Padding(
          padding:const EdgeInsets.only(top:3),
          child:Text(fmtDuration(widget.duration!),
            style:TextStyle(color:widget.own?Colors.white60:MsColors.muted,
              fontSize:10.5,fontWeight:FontWeight.w700))),
      ]),
    ]);
  }
}

/// Correction 4 scroll keeper: a conversation opens on
/// the latest message at the bottom automatically, never
/// in the middle. A ListView max extent is only an
/// estimate until bubbles build and decrypt/media heights
/// settle, so one jump landed mid-history; the pin now
/// re-jumps over the next frames until the extent is
/// stable, as long as the student has not scrolled up.
/// Silent sync never moves a student reading history, and
/// Feature 1 shows the jump-to-latest button while away.
class ChatScroll {
  final ScrollController controller=ScrollController();
  bool _away=false; bool _opened=false;
  int _pinGeneration=0;
  final _pinTimers=<Timer>[];
  /// True while scrolled up away from the latest message:
  /// drives the Feature 1 jump-to-latest button.
  final showJump=ValueNotifier<bool>(false);
  ChatScroll(){ controller.addListener(_track); }
  bool get opened=>_opened;
  bool get following=>!_away;
  static const awayThreshold=220.0;
  double get distanceFromBottom{
    if(!controller.hasClients) return 0;
    final p=controller.position;
    return p.maxScrollExtent-p.pixels;
  }
  bool get nearBottom=>distanceFromBottom<awayThreshold;
  void _track(){
    if(!controller.hasClients) return;
    _away=distanceFromBottom>awayThreshold;
    final show=_opened && _away;
    if(showJump.value!=show) showJump.value=show;
  }
  void _jumpOnce(){
    if(!controller.hasClients) return;
    _opened=true; _away=false;
    if(showJump.value) showJump.value=false;
    controller.jumpTo(controller.position.maxScrollExtent);
  }
  /// Land exactly on the latest message and stay pinned
  /// while estimated heights settle. Any scroll-up by the
  /// student cancels the pin at once.
  void jumpToBottom(){
    for(final t in _pinTimers) t.cancel();
    _pinTimers.clear();
    final generation=++_pinGeneration;
    _jumpOnce();
    var stableFrames=0;
    var lastExtent=-1.0;
    void pin(){
      if(generation!=_pinGeneration || _away) return;
      if(!controller.hasClients){
        WidgetsBinding.instance.addPostFrameCallback((_)=>pin());
        return;
      }
      final extent=controller.position.maxScrollExtent;
      if(distanceFromBottom>1) _jumpOnce();
      if(extent==lastExtent && distanceFromBottom<=1){
        stableFrames++;
      } else {
        stableFrames=0;
      }
      lastExtent=controller.position.maxScrollExtent;
      if(stableFrames<3){
        WidgetsBinding.instance.addPostFrameCallback((_)=>pin());
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_)=>pin());
    // Late height growth: decrypt chunks and media posters
    // can settle after the frame pin; re-pin while still
    // following, never after a scroll-up.
    for(final ms in const [120,350,700]){
      _pinTimers.add(Timer(Duration(milliseconds:ms),(){
        if(generation==_pinGeneration && !_away &&
            distanceFromBottom>1){
          jumpToBottom();
        }
      }));
    }
  }
  /// Feature 1: tap animates down to the latest message.
  Future<void> animateToBottom() async {
    if(!controller.hasClients){ jumpToBottom(); return; }
    _pinGeneration++;
    _away=false;
    if(showJump.value) showJump.value=false;
    try{
      await controller.animateTo(
        controller.position.maxScrollExtent,
        duration:const Duration(milliseconds:350),
        curve:Curves.easeOut);
    }catch(_){}
    jumpToBottom();
  }
  /// After messages change: first paint always lands at the
  /// bottom; later growth follows only when near the bottom.
  void maybeFollow({required bool grew}){
    if(!_opened){ jumpToBottom(); }
    else if(grew&&following){ jumpToBottom(); }
  }
  /// Bubble heights grow as messages decrypt; stay pinned to
  /// the latest message unless the student scrolled up.
  void keepAtBottomIfFollowing(){ if(following) jumpToBottom(); }
  void dispose(){
    _pinGeneration++;
    for(final t in _pinTimers) t.cancel();
    _pinTimers.clear();
    controller.removeListener(_track);
    controller.dispose();
    showJump.dispose();
  }
}

/// Feature 1 jump-to-latest: premium vector down-arrow in
/// a black circle with a yellow ring, shown only while
/// scrolled up reading older messages, hidden at the
/// bottom. Drawn as vector paths (SVG-style), no emoji.
class JumpToLatestButton extends StatelessWidget {
  final ChatScroll scroll;
  const JumpToLatestButton({super.key,required this.scroll});
  @override Widget build(BuildContext c)=>
    ValueListenableBuilder<bool>(
      valueListenable:scroll.showJump,
      builder:(_,show,__)=>AnimatedOpacity(
        opacity:show?1:0,
        duration:const Duration(milliseconds:180),
        child:IgnorePointer(ignoring:!show,
          child:Semantics(button:true,
            label:'Jump to latest message',
            child:Material(color:MsColors.black,
              shape:const CircleBorder(
                side:BorderSide(color:MsColors.yellow,width:2)),
              elevation:7,
              shadowColor:const Color(0x66000000),
              child:InkWell(customBorder:const CircleBorder(),
                onTap:scroll.animateToBottom,
                child:SizedBox(width:46,height:46,
                  child:CustomPaint(
                    painter:_JumpArrowPainter()))))))));
}
class _JumpArrowPainter extends CustomPainter {
  @override void paint(Canvas canvas,Size size){
    final p=Paint()..color=MsColors.yellow
      ..style=PaintingStyle.stroke..strokeWidth=3
      ..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round;
    final cx=size.width/2;
    // Double chevron down, premium arrow mark.
    canvas.drawPath(Path()
      ..moveTo(cx-9,size.height*0.30)
      ..lineTo(cx,size.height*0.48)
      ..lineTo(cx+9,size.height*0.30),p);
    canvas.drawPath(Path()
      ..moveTo(cx-9,size.height*0.52)
      ..lineTo(cx,size.height*0.70)
      ..lineTo(cx+9,size.height*0.52),p);
  }
  @override bool shouldRepaint(covariant CustomPainter old)=>false;
}

/// Server tombstone row (delete for everyone): plain is null
/// and deleted is true. Never try to decrypt it.
bool isDeletedMessage(Map<String,dynamic> m)=>
  m['deleted']==true||m['deleted']==1||'${m['deleted']}'=='true';
Widget deletedBubble(bool own)=>Row(mainAxisSize:MainAxisSize.min,children:[
  Icon(ExpoIcons.block,size:15,color:own?Colors.white60:MsColors.muted),
  const SizedBox(width:6),
  Flexible(child:Text(own?'You deleted this message':'This message was deleted',
    style:TextStyle(color:own?Colors.white60:MsColors.muted,
      fontStyle:FontStyle.italic,fontSize:13.5,fontWeight:FontWeight.w600))),
]);

/// Quoted-reply bar above the composer, with cancel.
class ReplyQuoteBar extends StatelessWidget {
  final ReplyQuote quote; final VoidCallback onCancel;
  const ReplyQuoteBar({super.key,required this.quote,required this.onCancel});
  @override Widget build(BuildContext c)=>Container(
    margin:const EdgeInsets.fromLTRB(10,6,10,0),
    padding:const EdgeInsets.fromLTRB(0,7,4,7),
    decoration:msCardDecoration(c,radius:14),
    child:Row(children:[
      Container(width:4,height:34,margin:const EdgeInsets.only(left:9,right:9),
        decoration:BoxDecoration(color:MsColors.green,
          borderRadius:BorderRadius.circular(2))),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
        mainAxisSize:MainAxisSize.min,children:[
        Text(quote.name,maxLines:1,overflow:TextOverflow.ellipsis,
          style:const TextStyle(fontSize:12.5,fontWeight:FontWeight.w900)),
        Text(quote.text,maxLines:1,overflow:TextOverflow.ellipsis,
          style:const TextStyle(color:MsColors.muted,fontSize:12.5)),
      ])),
      IconButton(key:const ValueKey('reply-cancel'),
        icon:const Icon(ExpoIcons.close_rounded,size:19),
        tooltip:'Cancel reply',visualDensity:VisualDensity.compact,
        constraints:const BoxConstraints(minWidth:36,minHeight:36),
        padding:EdgeInsets.zero,onPressed:onCancel),
    ]));
}

/// Correction 12 preview: a picked picture, video or file is
/// shown with a caption field and only sends on tap. Cancel
/// clears it. Nothing uploads before send.
class ChatMediaPreview extends StatelessWidget {
  final PickedMedia media; final TextEditingController captionCtl;
  final VoidCallback onCancel; final VoidCallback? onSend;
  final bool sending;
  const ChatMediaPreview({super.key,required this.media,
    required this.captionCtl,required this.onCancel,
    required this.onSend,this.sending=false});
  @override Widget build(BuildContext c){
    Widget preview;
    if(media.kind=='image'){
      preview=ClipRRect(borderRadius:BorderRadius.circular(14),
        child:Image.file(File(media.path),height:190,width:double.infinity,
          fit:BoxFit.cover,
          errorBuilder:(_,__,___)=>Container(height:190,
            color:MsColors.grey,
            child:const Center(child:Icon(ExpoIcons.photo_outlined,size:36)))));
    }else if(media.kind=='video'){
      preview=Container(height:170,width:double.infinity,
        decoration:BoxDecoration(color:const Color(0xFF1A1A1A),
          borderRadius:BorderRadius.circular(14)),
        child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
          Container(width:52,height:52,
            decoration:const BoxDecoration(color:Color(0x33FFFFFF),
              shape:BoxShape.circle),
            child:const Icon(ExpoIcons.play_arrow,color:Colors.white,size:30)),
          const SizedBox(height:9),
          Padding(padding:const EdgeInsets.symmetric(horizontal:14),
            child:Text(media.name,maxLines:1,overflow:TextOverflow.ellipsis,
              style:const TextStyle(color:Colors.white,fontSize:12.5,
                fontWeight:FontWeight.w700))),
        ]));
    }else{
      preview=Row(children:[
        Container(width:48,height:48,
          decoration:BoxDecoration(color:const Color(0xFFFFF0C2),
            borderRadius:BorderRadius.circular(14)),
          child:const Icon(ExpoIcons.insert_drive_file_outlined,
            size:25,color:Color(0xFFB8860B))),
        const SizedBox(width:11),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
          mainAxisSize:MainAxisSize.min,children:[
          Text(media.name,maxLines:2,overflow:TextOverflow.ellipsis,
            style:const TextStyle(fontWeight:FontWeight.w800,fontSize:13.5)),
          const SizedBox(height:2),
          const Text('File ready to send',
            style:TextStyle(color:MsColors.muted,fontSize:12)),
        ])),
      ]);
    }
    return Container(margin:const EdgeInsets.fromLTRB(10,6,10,0),
      padding:const EdgeInsets.all(10),
      decoration:msCardDecoration(c,radius:18),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
        preview,
        const SizedBox(height:9),
        Row(children:[
          Expanded(child:Container(
            decoration:msCardDecoration(c,radius:20),
            child:TextField(key:const ValueKey('chat-media-caption'),
              controller:captionCtl,
              textInputAction:TextInputAction.send,
              style:const TextStyle(fontSize:14,fontWeight:FontWeight.w600),
              decoration:const InputDecoration(
                hintText:'Add a caption...',filled:false,
                border:InputBorder.none,enabledBorder:InputBorder.none,
                focusedBorder:InputBorder.none,
                contentPadding:EdgeInsets.fromLTRB(14,10,6,10)),
              onSubmitted:(_)=>onSend?.call()))),
          const SizedBox(width:4),
          IconButton(key:const ValueKey('chat-media-cancel'),
            icon:const Icon(ExpoIcons.close_rounded,size:21),
            tooltip:'Cancel',visualDensity:VisualDensity.compact,
            constraints:const BoxConstraints(minWidth:38,minHeight:38),
            padding:EdgeInsets.zero,
            onPressed:sending?null:onCancel),
          Container(width:42,height:42,
            decoration:const BoxDecoration(color:MsColors.black,
              shape:BoxShape.circle,
              boxShadow:[BoxShadow(color:Color(0x33000000),blurRadius:12,
                offset:Offset(0,5))]),
            child:sending
              ? const Padding(padding:EdgeInsets.all(11),
                  child:CircularProgressIndicator(color:Colors.white,
                    strokeWidth:2.4))
              : IconButton(key:const ValueKey('chat-media-send'),
                  icon:const Icon(ExpoIcons.send_rounded,
                    color:Colors.white,size:19),
                  tooltip:'Send',onPressed:onSend)),
        ]),
      ]));
  }
}

/// Correction 13 swipe right on a bubble to reply. Horizontal
/// only, snaps back, vertical chat scroll is untouched.
class SwipeToReply extends StatelessWidget {
  final Widget child; final VoidCallback onReply; final Key swipeKey;
  const SwipeToReply({super.key,required this.child,
    required this.onReply,required this.swipeKey});
  @override Widget build(BuildContext c)=>Dismissible(
    key:swipeKey,
    direction:DismissDirection.startToEnd,
    dismissThresholds:const {DismissDirection.startToEnd:0.16},
    movementDuration:const Duration(milliseconds:160),
    confirmDismiss:(_) async { onReply(); return false; },
    background:Align(alignment:Alignment.centerLeft,
      child:Padding(padding:const EdgeInsets.only(left:8,bottom:7),
        child:Container(width:34,height:34,
          decoration:const BoxDecoration(color:MsColors.black,
            shape:BoxShape.circle),
          child:const Icon(ExpoIcons.reply_outlined,
            color:Colors.white,size:17)))),
    child:child);
}

/// Correction 13 long-press menu: Reply, Forward, Copy,
/// Report, Delete, in that order.
void showMessageActions(BuildContext c,{
    required VoidCallback onReply,required VoidCallback onForward,
    required VoidCallback onCopy,required VoidCallback onReport,
    required VoidCallback onDelete}){
  showActionSheet(c,[
    (ExpoIcons.reply_outlined,'Reply',() async => onReply()),
    (ExpoIcons.share,'Forward',() async => onForward()),
    (ExpoIcons.copy,'Copy',() async => onCopy()),
    (ExpoIcons.flag_outlined,'Report',() async => onReport()),
    (ExpoIcons.delete_outline,'Delete',() async => onDelete()),
  ]);
}

/// Correction 10: Delete for everyone only within 2 days
/// of sending; after that only Delete for me is offered.
const deleteForEveryoneWindow=Duration(days:2);
int messageTimeMs(Map m){
  final v=m['createdAt'] ?? m['created_at'] ?? m['at'] ?? 0;
  final n=v is num ? v.toInt() : int.tryParse('$v') ?? 0;
  return n>0 && n<100000000000 ? n*1000 : n;
}
bool canDeleteForEveryone(Map m,{DateTime? now}){
  if(m['fromMe']!=true) return false;
  final t=messageTimeMs(m);
  if(t<=0) return false;
  final age=(now ?? DateTime.now())
    .difference(DateTime.fromMillisecondsSinceEpoch(t));
  return !age.isNegative && age<=deleteForEveryoneWindow;
}
/// Toast for a server refusal of Delete for everyone, for
/// example when the 2-day window closed on the server.
String deleteMessageErrorText(Object e,{required String scope}){
  final msg='$e';
  if(scope=='everyone' &&
      RegExp(r'2 days|48|window|too old|expired|everyone',
        caseSensitive:false).hasMatch(msg)){
    return 'Delete for everyone is only available within '
      '2 days. You can still Delete for me.';
  }
  return msg;
}

/// Delete choices. Delete for everyone is only offered on
/// the student's own messages inside the 2-day window.
Future<String?> showDeleteMessageDialog(BuildContext c,
    {required bool own,bool canEveryone=true})=>showDialog<String>(context:c,
  builder:(d)=>AlertDialog(
    title:const Text('Delete message?'),
    content:Text(own&&canEveryone
      ? 'Delete for me hides it on your phone only. '
        'Delete for everyone removes it for both sides.'
      : own
        ? 'Delete for everyone is only available within '
          '2 days. Delete for me hides it on your phone only.'
        : 'This hides the message on your phone only.'),
    actions:[
      TextButton(onPressed:()=>Navigator.pop(d),
        child:const Text('Cancel')),
      TextButton(onPressed:()=>Navigator.pop(d,'me'),
        child:const Text('Delete for me')),
      if(own&&canEveryone) TextButton(
        onPressed:()=>Navigator.pop(d,'everyone'),
        child:const Text('Delete for everyone')),
    ]));

Future<bool> showReportMessageDialog(BuildContext c) async =>
  await showDialog<bool>(context:c,builder:(d)=>AlertDialog(
    title:const Text('Report message?'),
    content:const Text(
      'This message will be reviewed against the community guidelines.'),
    actions:[
      TextButton(onPressed:()=>Navigator.pop(d,false),
        child:const Text('Cancel')),
      TextButton(onPressed:()=>Navigator.pop(d,true),
        child:const Text('Report')),
    ]))==true;

/// Correction 13 forward picker: friends only, inside
/// MiddleSchools, multi-select then one Forward tap.
class ForwardSheet extends StatefulWidget {
  final List<Map<String,dynamic>> friends;
  final void Function(List<Map<String,dynamic>>) onSend;
  const ForwardSheet({super.key,required this.friends,required this.onSend});
  @override State<ForwardSheet> createState()=>_ForwardSheetState();
}
class _ForwardSheetState extends State<ForwardSheet> {
  final selected=<String>{};
  @override Widget build(BuildContext c)=>SafeArea(child:Padding(
    padding:const EdgeInsets.fromLTRB(16,2,16,16),
    child:Column(mainAxisSize:MainAxisSize.min,
      crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Forward to',
        style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
      const SizedBox(height:3),
      const Text('Choose friends. It stays inside MiddleSchools.',
        style:TextStyle(color:MsColors.muted,fontSize:12.5)),
      const SizedBox(height:10),
      if(widget.friends.isEmpty)
        const Padding(padding:EdgeInsets.symmetric(vertical:18),
          child:Text('No friends yet to forward to.',
            style:TextStyle(color:MsColors.muted,fontWeight:FontWeight.w700)))
      else ConstrainedBox(
        constraints:const BoxConstraints(maxHeight:360),
        child:ListView.builder(shrinkWrap:true,
          itemCount:widget.friends.length,
          itemBuilder:(_,i){
            final f=widget.friends[i];
            final id='${f['id']}';
            final picked=selected.contains(id);
            return InkWell(
              onTap:()=>setState(()=>
                picked?selected.remove(id):selected.add(id)),
              borderRadius:BorderRadius.circular(14),
              child:Padding(padding:const EdgeInsets.symmetric(
                  horizontal:4,vertical:7),
                child:Row(children:[
                  MsAvatar(name:'${f['name']}',
                    imageUrl:ApiClient.instance.userMedia(f,'avatar'),radius:21,
                    online:f['online']==true),
                  const SizedBox(width:11),
                  Expanded(child:Column(
                    crossAxisAlignment:CrossAxisAlignment.start,
                    mainAxisSize:MainAxisSize.min,children:[
                    VerifiedName(name:'${f['name']}',size:14.5,
                      badge:hasVerifiedBadge(f),
                      pink:isPinkBadge('${f['name']}')),
                    Text('${f['school'] ?? ''}',
                      maxLines:1,overflow:TextOverflow.ellipsis,
                      style:const TextStyle(color:MsColors.muted,
                        fontSize:12)),
                  ])),
                  Container(width:25,height:25,
                    decoration:BoxDecoration(shape:BoxShape.circle,
                      color:picked?MsColors.black:Colors.transparent,
                      border:Border.all(
                        color:picked?MsColors.black:MsColors.line,width:1.6)),
                    child:picked?const Icon(ExpoIcons.check,
                      color:Colors.white,size:15):null),
                ])));
          })),
      const SizedBox(height:12),
      SizedBox(width:double.infinity,height:46,child:FilledButton(
        style:FilledButton.styleFrom(backgroundColor:MsColors.black,
          foregroundColor:Colors.white,
          shape:RoundedRectangleBorder(
            borderRadius:BorderRadius.circular(14))),
        onPressed:selected.isEmpty?null:()=>widget.onSend(
          widget.friends.where((f)=>selected.contains('${f['id']}'))
            .toList()),
        child:Text(selected.isEmpty?'Forward'
          :'Forward to ${selected.length} '
            '${selected.length==1?'friend':'friends'}',
          style:const TextStyle(fontWeight:FontWeight.w900)))),
    ])));
}
Future<List<Map<String,dynamic>>?> showForwardSheet(BuildContext c){
  final future=ApiClient.instance.getJson('/api/friends');
  return showModalBottomSheet<List<Map<String,dynamic>>>(
    context:c,showDragHandle:true,isScrollControlled:true,
    builder:(sheet)=>FutureBuilder<dynamic>(future:future,
      builder:(sheet,snap){
        if(snap.connectionState!=ConnectionState.done)
          return const SafeArea(child:Padding(
            padding:EdgeInsets.all(28),
            child:Row(mainAxisSize:MainAxisSize.min,children:[
              CircularProgressIndicator(color:MsColors.black),
              SizedBox(width:14),
              Text('Loading friends...',
                style:TextStyle(fontWeight:FontWeight.w800)),
            ])));
        if(snap.hasError||snap.data is! Map)
          return const SafeArea(child:Padding(
            padding:EdgeInsets.all(24),
            child:Text('Friends could not load. Check your connection.',
              style:TextStyle(fontWeight:FontWeight.w700))));
        final friends=((snap.data as Map)['friends'] as List?)??[];
        return ForwardSheet(
          friends:friends.map((e)=>Map<String,dynamic>.from(e as Map))
            .toList(),
          onSend:(picked)=>Navigator.pop(sheet,picked));
      }));
}

/// Forward PLAIN to each chosen friend with the forwarded count
/// raised by one (v0.3.17). Plain media forwards by its existing
/// URL, instantly, no re-upload. OLD encrypted media is decrypted
/// on this device with archived keys, uploaded plain once, then
/// forwarded by URL. The quoted reply is not carried, like
/// WhatsApp. No friend public key is needed any more. Returns how
/// many friends received it.
Future<int> forwardPayloadToFriends(ChatPayload p,
    List<Map<String,dynamic>> friends,
    ChatMediaDecryptor? decryptor) async {
  final count=p.forwarded+1;
  if(p.kind=='unavailable') return 0;
  final String payload;
  if(p.isPlainMedia){
    payload=mediaPayload(kind:p.kind,mediaKey:p.mediaKey,url:p.mediaUrl,
      mime:p.mime,duration:p.duration,
      name:p.kind=='file'&&p.name.isNotEmpty?p.name:null,
      caption:p.caption,forwarded:count);
  }else if(p.isEncryptedMedia||p.kind=='legacy-media'){
    List<int>? bytes; String kind; String mime; String name;
    if(p.isEncryptedMedia){
      bytes=decryptor==null?null:await decryptor(p);
      kind=p.kind; mime=p.mime;
      name=p.name.isNotEmpty?p.name
        :'forwarded.${_mediaExt(p.mime,'bin')}';
    }else{
      kind=['image','video','audio','file'].contains(p.legacyKind)
        ?p.legacyKind:'file';
      mime=p.mime.isNotEmpty?p.mime
        :kind=='image'?'image/jpeg':kind=='video'?'video/mp4'
        :kind=='audio'?'audio/mp4':'application/octet-stream';
      name=p.name.isNotEmpty?p.name:'forwarded.${_mediaExt(mime,'bin')}';
      try{
        final url=ApiClient.instance.mediaUrl(p.legacyUrl);
        // Check the disk cache before any download: a
        // forwarded photo, video, voice note or file
        // already on this phone forwards at zero data.
        final cacheKind=kind=='image'?MsCacheKind.photo
          :kind=='video'?MsCacheKind.video
          :kind=='audio'?MsCacheKind.voice:MsCacheKind.file;
        final cached=await MsMediaCache.fileFor(url,kind:cacheKind);
        if(cached!=null){
          bytes=await cached.readAsBytes();
        } else {
          final res=await ApiClient.instance.sharedClient.get(Uri.parse(url),
            headers:ApiClient.instance.mediaHeadersFor(url))
            .timeout(const Duration(seconds:30));
          if(res.statusCode==200) bytes=res.bodyBytes;
        }
      }catch(_){}
    }
    if(bytes==null||bytes.isEmpty) return 0;
    final dir=await getTemporaryDirectory();
    final f=File('${dir.path}/fwd_${DateTime.now().microsecondsSinceEpoch}'
      '.${_mediaExt(mime,'bin')}');
    await f.writeAsBytes(bytes,flush:true);
    try{
      payload=await uploadPlainChatMedia(
        (path:f.path,name:name,mime:mime,kind:kind,duration:p.duration),
        caption:p.caption,forwarded:count);
    }catch(_){ return 0; }
    finally{ try{ await f.delete(); }catch(_){} }
  }else if(p.kind=='post'){
    if(p.postId.isEmpty) return 0;
    payload=postPayload(postId:p.postId,title:p.postTitle,
      authorId:p.postAuthorId,authorName:p.postAuthorName,
      authorAvatar:p.postAuthorAvatar.isEmpty?null:p.postAuthorAvatar,
      media:p.postMedia.isEmpty?null:p.postMedia,
      thumb:p.postThumb.isEmpty?null:p.postThumb,forwarded:count);
  }else if(p.kind=='sticker'){
    payload=stickerPayload(p.stickerId,forwarded:count);
  }else if(p.kind=='legacy-sticker'){
    payload=textPayload(p.text,forwarded:count);
  }else{
    payload=textPayload(p.text,forwarded:count);
  }
  var sent=0;
  for(final friend in friends){
    try{
      await ApiClient.instance.postJson('/api/messages',
        plainDmBody('${friend['id']}',payload));
      sent++;
    }catch(_){}
  }
  return sent;
}

/// Correction 11: long-press chat list menu, exactly Pin
/// chat, Mute chat, Delete chat, Block/Unblock, Report.
/// Nothing else is in the menu. Groups get Pin,
/// Mute and Delete; Block/Report are for a student. The
/// Assistant row has no long-press menu at all.
List<String> chatListMenuLabels({required bool group,
    required bool pinned,required bool muted,
    required bool blocked})=>[
  pinned?'Unpin chat':'Pin chat',
  muted?'Unmute chat':'Mute chat',
  'Delete chat',
  if(!group) blocked?'Unblock':'Block',
  if(!group) 'Report',
];
bool chatRowFlag(Map m,List<String> keys)=>
  keys.any((k)=>m[k]==true||m[k]==1||'${m[k]}'=='true');
bool chatIsPinned(Map m)=>chatRowFlag(m,['pinned','isPinned','pin']);
bool chatIsMuted(Map m)=>chatRowFlag(m,['muted','isMuted','mute']);
bool chatIsBlocked(Map m)=>
  chatRowFlag(m,['blockedByMe','blocked','isBlocked']);
/// Pinned chats first, server order kept inside each part.
List<dynamic> sortChatsPinnedFirst(List<dynamic> rows){
  final pinned=<dynamic>[]; final rest=<dynamic>[];
  for(final r in rows){
    if(r is Map && chatIsPinned(Map<String,dynamic>.from(r))){
      pinned.add(r);
    } else {
      rest.add(r);
    }
  }
  return [...pinned,...rest];
}

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});
  @override State<ChatsScreen> createState()=>_ChatsScreenState();
}
class _ChatsScreenState extends State<ChatsScreen>
    with WidgetsBindingObserver {
  List<dynamic> dm=[]; List<dynamic> groups=[];
  bool loading=false; String? error; String query='';
  StreamSubscription<Map<String,dynamic>>? _pushSub;
  bool _syncing=false;
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    shellTab.addListener(_onShellTab);
    _init();
  }
  @override void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    shellTab.removeListener(_onShellTab);
    _pushSub?.cancel(); super.dispose();
  }
  // Realtime without manual refresh (Zenas 2026-12-27): a text
  // push syncs the list at once; opening the Chats tab or coming
  // back to the app syncs silently. No 12s polling timer: push,
  // tab open and resume are the sync triggers (Lite rule).
  void _onShellTab(){ if(shellTab.value==3) load(silent:true); }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed) load(silent:true);
  }
  void _publishUnread()=>chatsUnread.value=msChatsUnreadTotal(dm,groups);
  Future<void> _init() async {
    final cached=await LocalCache.get('chats_${ApiClient.instance.myId}');
    if(cached is Map && mounted) setState((){
      dm=(cached['dm'] as List?)??[]; groups=(cached['groups'] as List?)??[];
      _publishUnread();});
    _pushSub=PushCalls.events.stream.listen((d){
      if(isChatPushKind('${d['kind'] ?? ''}')) load(silent:true);
    });
    await load(silent:true);
  }
  Future<void> load({bool silent=false}) async {
    if(_syncing) return;
    _syncing=true;
    try{ final r=await ApiClient.instance.getJson('/api/chats/list');
      dm=((r as Map)['dm'] as List?)??[]; groups=(r['groups'] as List?)??[];
      _publishUnread();
      await LocalCache.put('chats_${ApiClient.instance.myId}',
        {'dm':dm,'groups':groups});
      error=null;
    }catch(e){ if(dm.isEmpty&&groups.isEmpty) error='$e'; }
    _syncing=false;
    if(mounted) setState(()=>loading=false);
  }
  String chatTime(dynamic ms){
    final t=ms is num?ms.toInt():int.tryParse('${ms ?? ''}')??0;
    if(t==0) return '';
    final d=DateTime.fromMillisecondsSinceEpoch(t); final now=DateTime.now();
    if(d.year==now.year&&d.month==now.month&&d.day==now.day){
      final h=d.hour%12==0?12:d.hour%12;
      return '$h:${d.minute.toString().padLeft(2,'0')} ${d.hour<12?'AM':'PM'}';
    }
    final y=now.subtract(const Duration(days:1));
    if(d.year==y.year&&d.month==y.month&&d.day==y.day) return 'Yesterday';
    return ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'][d.weekday-1];
  }
  Future<bool> _confirm(String title,String body,
      String action) async =>
    await showDialog<bool>(context:context,
      builder:(d)=>AlertDialog(title:Text(title),
        content:Text(body),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(d,false),
            child:const Text('Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(d,true),
            child:Text(action)),
        ]))==true;
  void _setRowFlag(Map<String,dynamic> m,bool group,
      String key,bool value){
    final list=group?groups:dm;
    for(final raw in list){
      if(raw is Map && '${raw['id']}'=='${m['id']}'){
        raw[key]=value;
      }
    }
    m[key]=value;
  }
  Future<void> _togglePin(Map<String,dynamic> m,bool group) async {
    final next=!chatIsPinned(m);
    setState(()=>_setRowFlag(m,group,'pinned',next));
    try{
      await ApiClient.instance.postJson('/api/chats/pin',
        group?{'groupId':'${m['id']}','pinned':next}
             :{'userId':'${m['id']}','pinned':next});
      if(mounted) {
        snack(context,next?'Chat pinned':'Chat unpinned');
      }
    }catch(e){
      if(mounted){
        setState(()=>_setRowFlag(m,group,'pinned',!next));
        snack(context,'$e');
      }
    }
  }
  Future<void> _toggleMute(Map<String,dynamic> m,bool group) async {
    final next=!chatIsMuted(m);
    setState(()=>_setRowFlag(m,group,'muted',next));
    try{
      await ApiClient.instance.postJson('/api/chats/mute',
        group?{'groupId':'${m['id']}','muted':next}
             :{'userId':'${m['id']}','muted':next});
      if(mounted) {
        snack(context,next?'Chat muted':'Chat unmuted');
      }
    }catch(e){
      if(mounted){
        setState(()=>_setRowFlag(m,group,'muted',!next));
        snack(context,'$e');
      }
    }
  }
  Future<void> _deleteChat(Map<String,dynamic> m,bool group) async {
    if(!await _confirm('Delete chat?',
        'This deletes the chat from your chat list. '
        'The other side keeps their copy.','Delete chat') ||
        !mounted) return;
    final list=group?groups:dm;
    final removed=[for(final raw in list)
      if(raw is Map && '${raw['id']}'=='${m['id']}') raw];
    setState(()=>list.removeWhere(
      (raw)=>raw is Map && '${raw['id']}'=='${m['id']}'));
    _publishUnread();
    try{
      await ApiClient.instance.postJson('/api/chats/delete',
        group?{'groupId':'${m['id']}'}:{'userId':'${m['id']}'});
      if(mounted) snack(context,'Chat deleted');
    }catch(e){
      if(mounted){
        setState(()=>list.addAll(removed));
        _publishUnread();
        snack(context,'$e');
      }
    }
  }
  Future<void> _toggleBlock(Map<String,dynamic> m) async {
    final blocked=chatIsBlocked(m);
    if(!blocked && !await _confirm('Block ${m['name']}?',
        'They will not be able to message or call you. '
        'You can unblock them later.','Block')) return;
    if(!mounted) return;
    setState(()=>_setRowFlag(m,false,'blockedByMe',!blocked));
    try{
      if(blocked){
        await ApiClient.instance.deleteJson('/api/block/${m['id']}');
      } else {
        await ApiClient.instance.postJson('/api/block/${m['id']}');
      }
      if(mounted) {
        snack(context,blocked?'Unblocked':'Blocked');
      }
    }catch(e){
      if(mounted){
        setState(()=>_setRowFlag(m,false,'blockedByMe',blocked));
        snack(context,'$e');
      }
    }
  }
  Future<void> _reportChat(Map<String,dynamic> m) async {
    final choice=await showDialog<String>(context:context,
      builder:(d)=>AlertDialog(
        title:Text('Report ${m['name']}?'),
        content:const Text('Admins will review this student '
          'against the community guidelines.'),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(d),
            child:const Text('Cancel')),
          TextButton(onPressed:()=>Navigator.pop(d,'report'),
            child:const Text('Report only')),
          FilledButton(
            onPressed:()=>Navigator.pop(d,'report-block'),
            child:const Text('Report + Block')),
        ]));
    if(choice==null||!mounted) return;
    try{
      await ApiClient.instance.postJson('/api/chats/report',
        {'userId':'${m['id']}','reason':'Reported from mobile app',
         'block':choice=='report-block'});
      if(choice=='report-block'){
        if(mounted) {
          setState(()=>_setRowFlag(m,false,'blockedByMe',true));
        }
      }
      if(mounted) snack(context,choice=='report-block'
        ? 'Reported and blocked. Thank you.'
        : 'Reported. Thank you.');
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  void _chatMenu(Map<String,dynamic> m,{required bool group}){
    showActionSheet(context,[
      (ExpoIcons.push_pin,
        chatIsPinned(m)?'Unpin chat':'Pin chat',
        ()=>_togglePin(m,group)),
      (chatIsMuted(m)
          ? ExpoIcons.volume_up_rounded
          : ExpoIcons.volume_mute,
        chatIsMuted(m)?'Unmute chat':'Mute chat',
        ()=>_toggleMute(m,group)),
      (ExpoIcons.delete_outline,'Delete chat',
        ()=>_deleteChat(m,group)),
      if(!group) (ExpoIcons.block,
        chatIsBlocked(m)?'Unblock':'Block',
        ()=>_toggleBlock(m)),
      if(!group) (ExpoIcons.flag_outlined,'Report',
        ()=>_reportChat(m)),
    ]);
  }
  Widget chatRow(Map<String,dynamic> m,{required bool group})=>InkWell(
    onTap:() async {
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>group
      ? GroupScreen(groupId:'${m['id']}',name:'${m['name']}')
      : DmScreen(userId:'${m['id']}',name:'${m['name']}',
          publicKey:m['publicKey'] as String?,
          avatar:ApiClient.instance.userMedia(m,'avatar'),online:m['online']==true,
          verified:hasVerifiedBadge(m),pinkBadge:isPinkBadge('${m['name']}'))));
      if(mounted) load(silent:true);
    },
    onLongPress:()=>_chatMenu(m,group:group),
    child:Builder(builder:(rowContext){
      final unread=((m['unread'] ?? m['unreadCount'] ?? 0) as num).toInt();
      final previewRaw='${m['lastMessage'] ?? m['preview'] ?? m['lastText'] ?? m['plain'] ?? m['plainText'] ?? (group?'${m['memberCount'] ?? ''} members':'${m['school'] ?? ''}')}';
      final preview=payloadPreview(previewRaw);
      final dark=Theme.of(rowContext).brightness==Brightness.dark;
      return Padding(padding:const EdgeInsets.symmetric(vertical:7),
      child:Row(children:[
        if(group && ApiClient.instance.mediaUrl(m['avatar'] ?? m['avatar_key'] ?? m['icon'] ?? m['icon_key']).isEmpty)
          Container(width:48,height:48,
            decoration:BoxDecoration(shape:BoxShape.circle,
              border:Border.all(color:MsColors.line,width:1.5),
              boxShadow:dark?const[]:const[BoxShadow(color:Color(0x14000000),blurRadius:10,offset:Offset(0,4))]),
            child:ClipOval(child:Image.asset('assets/icon/icon-512.png',fit:BoxFit.cover)))
        else MsAvatar(name:'${m['name']}',
          imageUrl:ApiClient.instance.mediaUrl(m['avatar'] ?? m['avatar_key'] ?? m['icon'] ?? m['icon_key']),
          radius:24,online:!group && m['online']==true),
        const SizedBox(width:11),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[
            Flexible(child:VerifiedName(name:'${m['name']}',size:15,
              badge:hasVerifiedBadge(m),pink:isPinkBadge('${m['name']}'))),
            if(chatIsPinned(m)) const Padding(
              padding:EdgeInsets.only(left:6),
              child:Icon(ExpoIcons.push_pin,size:13,
                color:MsColors.black)),
            if(chatIsMuted(m)) const Padding(
              padding:EdgeInsets.only(left:5),
              child:Icon(ExpoIcons.volume_mute,size:14,
                color:MsColors.muted)),
          ]),
          const SizedBox(height:2),
          Text(preview,
            style:TextStyle(fontSize:12.5,height:1.3,
              color:unread>0?(dark?Colors.white:MsColors.black):MsColors.muted,
              fontWeight:unread>0?FontWeight.w800:FontWeight.w600),
            maxLines:1,overflow:TextOverflow.ellipsis),
        ])),
        const SizedBox(width:8),
        Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
          Text(chatTime(m['lastAt'] ?? m['last_at']),
            style:TextStyle(fontSize:11,fontWeight:FontWeight.w700,
              color:unread>0?MsColors.red:MsColors.muted)),
          const SizedBox(height:4),
          if(unread>0)
            Container(constraints:const BoxConstraints(minWidth:20),
              padding:const EdgeInsets.symmetric(horizontal:5,vertical:1),
              decoration:BoxDecoration(color:MsColors.red,
                borderRadius:BorderRadius.circular(11),
                boxShadow:const[BoxShadow(color:Color(0x33FF4D4D),blurRadius:8,offset:Offset(0,3))]),
              child:Text(unread>99?'99+':'$unread',textAlign:TextAlign.center,
                style:const TextStyle(color:Colors.white,fontSize:10.5,fontWeight:FontWeight.w900)))
          else const SizedBox(height:16),
        ]),
      ]));
    }));
  @override Widget build(BuildContext c){
    bool match(dynamic raw){final m=Map<String,dynamic>.from(raw as Map);
      return query.isEmpty||'${m['name']}'.toLowerCase().contains(query.toLowerCase());}
    final dark=Theme.of(c).brightness==Brightness.dark;
    Widget divider()=>Padding(padding:const EdgeInsets.only(left:59),
      child:Divider(height:1,color:dark?const Color(0xFF262626):MsColors.line));
    List<Widget> rows(Iterable<dynamic> raw,bool group){
      final list=raw.toList(); final out=<Widget>[];
      for(var i=0;i<list.length;i++){
        out.add(chatRow(Map<String,dynamic>.from(list[i] as Map),group:group));
        if(i<list.length-1) out.add(divider());
      }
      return out;
    }
    return Scaffold(
      floatingActionButton:Container(width:54,height:54,
        decoration:const BoxDecoration(color:MsColors.black,shape:BoxShape.circle,
          boxShadow:[BoxShadow(color:Color(0x40000000),blurRadius:18,offset:Offset(0,8))]),
        child:IconButton(tooltip:'New chat',
          icon:const Icon(ExpoIcons.edit_outlined,color:Colors.white,size:23),
          onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>const FriendsScreen())))),
      body:RefreshIndicator(onRefresh:load,child:ListView(
        padding:const EdgeInsets.fromLTRB(14,6,14,84),children:[
        Container(decoration:msCardDecoration(c,radius:14,
            color:dark?const Color(0xFF1E1E1E):const Color(0xFFF6F3EC)),
          child:TextField(onChanged:(v)=>setState(()=>query=v),
            style:const TextStyle(fontSize:14,fontWeight:FontWeight.w600),
            textInputAction:TextInputAction.search,
            decoration:InputDecoration(hintText:'Search chats',
              prefixIcon:const Icon(ExpoIcons.search_rounded,color:MsColors.muted,size:20),
              suffixIcon:query.isEmpty?null:IconButton(
                icon:const Icon(ExpoIcons.close_rounded,size:19,color:MsColors.muted),
                tooltip:'Clear search',
                onPressed:()=>setState(()=>query='')),
              filled:false,border:InputBorder.none,
              enabledBorder:InputBorder.none,focusedBorder:InputBorder.none,
              contentPadding:const EdgeInsets.symmetric(vertical:11)))),
        const SizedBox(height:12),
        InkWell(onTap:()=>Navigator.push(c,MaterialPageRoute(
            builder:(_)=>const AssistantScreen())),
          borderRadius:BorderRadius.circular(16),
          child:Container(padding:const EdgeInsets.all(11),
            decoration:msCardDecoration(c,radius:16,
              color:dark?const Color(0xFF171717):Colors.white),
            child:Row(children:[
              Stack(clipBehavior:Clip.none,children:[
                Container(width:46,height:46,
                  decoration:BoxDecoration(borderRadius:BorderRadius.circular(13),
                    boxShadow:const[BoxShadow(color:Color(0x26000000),blurRadius:12,offset:Offset(0,5))]),
                  child:ClipRRect(borderRadius:BorderRadius.circular(13),
                    child:Image.asset('assets/icon/icon-512.png',fit:BoxFit.cover))),
                Positioned(right:-3,bottom:-3,child:Container(width:11,height:11,
                  decoration:BoxDecoration(color:MsColors.yellow,shape:BoxShape.circle,
                    border:Border.all(color:Colors.white,width:2)))),
              ]),
              const SizedBox(width:11),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                const VerifiedName(name:'Assistant',size:15.5,badge:true,pink:true),
                SizedBox(height:2),
                Text('Ask me about your schoolwork ...',
                  style:TextStyle(color:MsColors.muted,fontSize:12.5,fontWeight:FontWeight.w600),
                  maxLines:1,overflow:TextOverflow.ellipsis),
              ])),
              const Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
                // Approved pin: small black pushpin + Pinned, no pill.
                Row(mainAxisSize:MainAxisSize.min,children:[
                  Icon(ExpoIcons.push_pin,size:13,color:MsColors.black),
                  SizedBox(width:4),
                  Text('Pinned',style:TextStyle(
                    fontSize:11.5,fontWeight:FontWeight.w800))]),
                SizedBox(height:7),
                const Icon(ExpoIcons.chevron_right_rounded,color:MsColors.muted,size:18),
              ]),
            ]))),
        const SizedBox(height:6),
        if(dm.where(match).isEmpty&&groups.where(match).isEmpty)
          Padding(padding:const EdgeInsets.all(18),child:MsCard(
            padding:const EdgeInsets.all(16),
            child:Column(children:[
              Container(width:44,height:44,
                decoration:const BoxDecoration(color:Color(0xFFFFF0C2),shape:BoxShape.circle),
                child:const Icon(ExpoIcons.chat_bubble_outline_rounded,size:22)),
              const SizedBox(height:9),
              Text(query.isEmpty?'No chats yet':'No chats match your search',
                style:const TextStyle(fontSize:15.5,fontWeight:FontWeight.w900)),
              const SizedBox(height:4),
              Text(query.isEmpty
                  ?'Add friends from Profile, then message them here.'
                  :'Try a different name.',
                textAlign:TextAlign.center,
                style:const TextStyle(color:MsColors.muted,height:1.35,fontSize:12.5)),
            ]))),
        ...rows(sortChatsPinnedFirst(dm.where(match).toList()),false),
        if(groups.where(match).isNotEmpty) ...[
          const Padding(padding:EdgeInsets.fromLTRB(2,14,0,2),
            child:Text('Groups',style:TextStyle(fontSize:15.5,fontWeight:FontWeight.w900,letterSpacing:-0.2))),
          ...rows(sortChatsPinnedFirst(groups.where(match).toList()),true),
        ],
      ])));
  }
}

/// DM: new messages plain and instant (v0.3.17, no key wait, the
/// end-to-end encrypted label stays). OLD encrypted rows decrypt
/// with archived ECDH P-256 + AES-GCM keys restored additively at
/// login, untouched; undecryptable old bubbles show restoring
/// state and request peer-assisted recovery.
class DmScreen extends StatefulWidget {
  final String userId; final String name; final String? publicKey;
  final String? avatar; final bool online; final String? initialText;
  final bool verified; final bool pinkBadge;
  const DmScreen({super.key,required this.userId,required this.name,this.publicKey,this.avatar,this.online=false,this.initialText,this.verified=false,this.pinkBadge=false});
  @override State<DmScreen> createState()=>_DmScreenState();
}
class _DmScreenState extends State<DmScreen> {
  List<Map<String,dynamic>> messages=[]; bool loading=false; String? error;
  List<Map<String,dynamic>> callCards=[];
  final ctl=TextEditingController(); bool sending=false; String? peerPub; bool peerTyping=false; bool peerOnline=false;
  StreamSubscription<Map<String,dynamic>>? _pushSub; Timer? _syncTimer;
  int _lastTypingPing=0; bool _syncing=false;
  int _lastReceiptCursor=0; bool _loadedOnce=false;
  final Map<String,List<int>> _msgSecrets={};
  List<int>? _peerSecret;
  int _lastRecoveryAt=0; String _lastRecoverySet=''; int _lastPendingHelpAt=0;
  final scroll=ChatScroll(); final captionCtl=TextEditingController();
  PickedMedia? pendingMedia; ReplyQuote? replyTo;
  final _hiddenIds=<String>{};
  // Optimistic plain bubbles, kept until the server list confirms
  // them, so sending feels instant with no key or sync wait.
  final _pendingTemps=<Map<String,dynamic>>[];
  String get _cacheKey=>'dm_${ApiClient.instance.myId}_${widget.userId}';
  String get _callsCacheKey=>'dm_calls_${ApiClient.instance.myId}_${widget.userId}';
  String get _typingContext=>'dm:${([ApiClient.instance.myId,widget.userId]..sort()).join(':')}';
  @override void initState(){super.initState();peerPub=widget.publicKey;peerOnline=widget.online;if(widget.initialText!=null)ctl.text=widget.initialText!;_init();}
  @override void dispose(){_pushSub?.cancel();_syncTimer?.cancel();ctl.dispose();captionCtl.dispose();scroll.dispose();super.dispose();}
  Future<void> _init() async {
    // Cache-first: cached conversation paints immediately, no
    // spinner, opened on the latest message at the bottom.
    final cached=await LocalCache.get(_cacheKey);
    final cachedCalls=await LocalCache.get(_callsCacheKey);
    if(mounted&&(cached is List||cachedCalls is List)){
      setState((){
        if(cached is List) messages=
          cached.map((e)=>Map<String,dynamic>.from(e as Map)).toList();
        if(cachedCalls is List) callCards=
          cachedCalls.map((e)=>Map<String,dynamic>.from(e as Map)).toList();
      });
      scroll.jumpToBottom();
    }
    // Push-driven delta sync: a message push syncs at once.
    // No 4s polling and no full-history refetch; a slow 60s
    // delta reconcile while open and resumed only covers a
    // missed push. Nothing runs in the background.
    _pushSub=PushCalls.events.stream.listen((d){
      if(isChatPushKind('${d['kind'] ?? ''}')) load(silent:true);
    });
    // Idle rule: reconcile backs off 60s,120s,300s cap, and
    // while the realtime socket path is healthy it does not
    // fetch at all (changed signals + FCM already sync this
    // chat; a timer fetch would only burn quota). It fetches
    // only when the socket is failing, as the missed-signal
    // safety net. Push still syncs at once either way.
    var idleStep=0;
    void scheduleReconcile(){
      const ladder=[60,120,300];
      _syncTimer=Timer(Duration(seconds:ladder[idleStep]),(){
        if(mounted && !MsRealtime.instance.healthy &&
            WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed) {
          final before=messages.length;
          load(silent:true).then((_){
            idleStep=messages.length>before?0:
              (idleStep<2?idleStep+1:2);
          });
        }
        if(mounted) scheduleReconcile();
      });
    }
    scheduleReconcile();
    await load(silent:true);
  }
  void _pingTyping(String v){
    if(v.trim().isEmpty) return;
    final now=DateTime.now().millisecondsSinceEpoch;
    if(now-_lastTypingPing<2500) return; _lastTypingPing=now;
    ApiClient.instance.postJson('/api/typing',{'context':_typingContext})
      .catchError((_)=>null);
  }
  Future<void> load({bool silent=false}) async {
    if(_syncing) return; _syncing=true;
    if(!silent) setState((){error=null;});
    try{
      // Call-history cards in parallel, quiet and bounded: a
      // slow or failed history fetch keeps the cards already
      // on screen and never delays the messages themselves.
      final callsFuture=ApiClient.instance
        .getJson('/api/calls?peerId=${Uri.encodeComponent(widget.userId)}')
        .then<List<Map<String,dynamic>>?>((r){
          final raw=(r as Map)['calls'];
          if(raw is! List) return null;
          return [for(final e in raw)
            if(e is Map) Map<String,dynamic>.from(e)];
        },onError:(_)=>null)
        .timeout(const Duration(seconds:8),onTimeout:()=>null);
      await KeyService.instance.ensureLocal();
      // First load (and explicit pull-refresh) fetches history;
      // every silent sync after that is ?since= delta only.
      final cursor=silent?chatSinceCursor(messages):0;
      final useDelta=cursor>0;
      final r=await ApiClient.instance.getJson(
        '/api/messages/${widget.userId}${useDelta?'?since=$cursor':''}') as Map;
      final typing=r['typing'];
      peerTyping=typing is List ? typing.isNotEmpty
        : typing==true||r['peerTyping']==true||r['isTyping']==true;
      if(r['online'] is bool) peerOnline=r['online'] as bool;
      final raw=((r['messages'] as List?)??[]);
      if(peerPub==null){
        for(final e in raw){
          final pubs=((e as Map)['peerPublicKeys'] as List?)??[];
          if(pubs.isNotEmpty){ peerPub='${pubs.first}'; break; }
        }
      }
      // Peer public key is only for decrypting OLD encrypted rows;
      // plain sending never waits for it.
      if(peerPub==null&&raw.any((e)=>
          isOldEncrypted(Map<String,dynamic>.from(e as Map)))){
        try{ final f=await ApiClient.instance.getJson('/api/friends') as Map;
          for(final list in [f['friends'],f['incoming'],f['outgoing'],f['suggested']]){
            for(final e in ((list as List?)??[])){
              if('${(e as Map)['id']}'==widget.userId) peerPub=e['publicKey'] as String?;
            }
          }
        }catch(_){}
      }
      if(peerPub!=null&&_peerSecret==null){
        try{ _peerSecret=await KeyService.instance.sharedSecretBytes(peerPub!); }
        catch(_){}
      }
      // Paint cache first: known plaintext (this screen, then the
      // on-device PlainCache) renders instantly; only new or
      // still-unread messages decrypt, in Future.wait chunks with
      // a yield between chunks so scroll/paint never blocks.
      final plainCache=await PlainCache.load();
      final known=<String,String>{for(final m in messages)
        if(m['plain'] is String) '${m['id']}':m['plain'] as String};
      final out=<Map<String,dynamic>>[]; final todo=<Map<String,dynamic>>[];
      for(final e in raw){
        final m=Map<String,dynamic>.from(e as Map);
        if(_hiddenIds.contains('${m['id']}')) continue;
        if(isDeletedMessage(m)){
          m['plain']=null; out.add(m); continue;
        }
        // Plain rows render instantly; only old encrypted rows
        // (ciphertext+iv, no plain) go through archived-key decrypt.
        m['plain']=plainFromServer(m)??known['${m['id']}']
          ??plainCache['dm:${m['id']}'];
        out.add(m);
        if(m['plain']==null&&isOldEncrypted(m)) todo.add(m);
      }
      final merged=useDelta
        ? mergeChatDelta(
            [for(final m in messages)
              if(!'${m['id']}'.startsWith('tmp-')) m],
            out,
            deletedIds:(r['deletedIds'] as List?)??const[])
        : out;
      _pendingTemps.removeWhere((t)=>merged.any((m)=>
        (t['clientId']!=null&&m['clientId']==t['clientId'])||
        (m['fromMe']==true&&m['plain']==t['plain'])));
      merged.addAll(_pendingTemps);
      final freshCalls=await callsFuture;
      final grew=merged.length>messages.length||
        (freshCalls!=null&&freshCalls.length>callCards.length);
      if(freshCalls!=null) callCards=freshCalls;
      messages=merged;
      if(mounted) setState(()=>loading=false);
      scroll.maybeFollow(grew:grew);
      final needRecovery=<String>[];
      for(var i=0;i<todo.length;i+=24){
        final chunk=todo.sublist(i,min(i+24,todo.length));
        await Future.wait(chunk.map((m) async {
          try{
            final r=await KeyService.instance.decryptDmDetailed(m,peerPub);
            m['plain']=r.plain;
            if(r.secret.isNotEmpty) _msgSecrets['${m['id']}']=r.secret;
            PlainCache.put('dm','${m['id']}',r.plain);
          }catch(_){ needRecovery.add('${m['id']}'); }
        }));
        if(mounted) setState((){});
        scroll.keepAtBottomIfFollowing();
        await Future<void>.delayed(Duration.zero);
      }
      await PlainCache.flush();
      await LocalCache.put(_cacheKey,merged);
      await LocalCache.put(_callsCacheKey,callCards);
      final nowMs=DateTime.now().millisecondsSinceEpoch;
      if(needRecovery.isNotEmpty){
        final setKey=(needRecovery.toList()..sort()).join(',');
        if(setKey!=_lastRecoverySet||nowMs-_lastRecoveryAt>60000){
          _lastRecoverySet=setKey; _lastRecoveryAt=nowMs;
          try{ await ApiClient.instance.postJson('/api/messages/recovery/request',
            {'messageIds':needRecovery}); }catch(_){}
        }
      }
      // Help peers recover: re-encrypt copies we can read. At most
      // once a minute per open chat, not on every sync.
      if(nowMs-_lastPendingHelpAt>60000){
        _lastPendingHelpAt=nowMs;
        try{
          final pend=await ApiClient.instance.getJson('/api/messages/recovery/pending') as Map;
          for(final e in ((pend['pending'] as List?)??[])){
            final m=Map<String,dynamic>.from(e as Map);
            try{
              final plain=await KeyService.instance.decryptDm(m,null);
              final key=await KeyService.instance.sharedWith('${m['requesterPublicKey']}');
              final enc=await KeyService.instance.encryptText(key,plain);
              await ApiClient.instance.postJson('/api/messages/recovery/copy',{
                'messageId':m['messageId'],'requesterId':m['requesterId'],
                'ciphertext':enc['ciphertext'],'iv':enc['iv'],
                'helperPublicKey':KeyService.instance.pubJson});
            }catch(_){}
          }
        }catch(_){}
      }
      if(chatReadReceiptNeeded(firstLoad:!_loadedOnce,
          lastReceiptCursor:_lastReceiptCursor,deltaRows:out)){
        _lastReceiptCursor=chatSinceCursor(messages)+1;
        try{ await ApiClient.instance.postJson('/api/read',
          {'context':'dm:${ApiClient.instance.myId}:${widget.userId}'}); }catch(_){}
      }
      _loadedOnce=true;
    }catch(e){ if(messages.isEmpty) error='$e'; }
    _syncing=false;
    if(mounted) setState(()=>loading=false);
  }
  String _optimistic(String payload){
    final clientId=newClientId();
    final temp=<String,dynamic>{
      'id':'tmp-$clientId','clientId':clientId,
      'fromMe':true,'plain':payload,'encrypted':false,
      'createdAt':DateTime.now().millisecondsSinceEpoch,
      'status':'sent'};
    _pendingTemps.add(temp);
    setState(()=>messages=[...messages,temp]);
    scroll.jumpToBottom();
    return clientId;
  }
  Future<void> send() async {
    final text=ctl.text.trim(); if(text.isEmpty||sending) return;
    final reply=replyTo;
    final payload=textPayload(text,reply:reply);
    setState((){sending=true;replyTo=null;});
    ctl.clear(); final clientId=_optimistic(payload);
    try{
      final body=plainDmBody(widget.userId,payload,clientId:clientId);
      try{ await ApiClient.instance.postJson('/api/messages',body); }
      catch(e){ await Outbox.enqueue('/api/messages',body);
        if(mounted) snack(context,'Offline. Message queued and will send when connection returns.'); }
      await load(silent:true); scroll.jumpToBottom();
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>sending=false);
  }
  Future<void> callBack(String kind) async {
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>
      CallScreen(peerName:widget.name,peerId:widget.userId,
        peerAvatar:widget.avatar,kind:kind)));
    // The finished call lands as a card in this timeline.
    if(mounted) await load(silent:true);
  }
  /// Record video note from a missed video call card: native
  /// camera, up to 60 seconds, then the same compressed chat
  /// upload and plain send as every other chat video.
  Future<void> recordVideoNote() async {
    if(sending) return;
    try{
      final f=await ImagePicker().pickVideo(
        source:ImageSource.camera,
        maxDuration:const Duration(seconds:60));
      if(f==null||!mounted) return;
      final lower=f.name.toLowerCase();
      await sendPicked((path:f.path,
        name:f.name.isEmpty?'video-note.mp4':f.name,
        mime:f.mimeType??(lower.endsWith('.mov')
          ?'video/quicktime':lower.endsWith('.webm')
          ?'video/webm':'video/mp4'),
        kind:'video',duration:null));
    }catch(_){
      if(mounted) snack(context,
        'Camera permission is needed for a video note.');
    }
  }
  Future<void> sendSticker(String sticker) async {
    final reply=replyTo;
    if(reply!=null) setState(()=>replyTo=null);
    final payload=stickerPayload(sticker,reply:reply);
    final clientId=_optimistic(payload);
    try{
      await ApiClient.instance.postJson('/api/messages',
        plainDmBody(widget.userId,payload,clientId:clientId));
      await load(silent:true); scroll.jumpToBottom();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  // Correction 12: picking never auto-sends. The preview shows
  // first, the student adds a caption, then taps send.
  Future<void> sendMedia() async {
    final m=await pickChatMedia(context); if(m==null||!mounted) return;
    setState((){pendingMedia=m;captionCtl.clear();});
  }
  Future<void> sendPendingMedia() async {
    final m=pendingMedia; if(m==null||sending) return;
    var caption=captionCtl.text.trim();
    if(caption.isEmpty&&ctl.text.trim().isNotEmpty){
      caption=ctl.text.trim(); ctl.clear();
    }
    final reply=replyTo;
    setState((){pendingMedia=null;captionCtl.clear();replyTo=null;});
    await sendPicked(m,caption:caption,reply:reply);
  }
  Future<void> sendPicked(PickedMedia m,
      {String caption='',ReplyQuote? reply}) async {
    if(sending) return;
    setState(()=>sending=true);
    try{
      final payload=await uploadPlainChatMedia(m,
        caption:caption,reply:reply);
      final clientId=_optimistic(payload);
      await ApiClient.instance.postJson('/api/messages',
        plainDmBody(widget.userId,payload,clientId:clientId));
      await load(silent:true); scroll.jumpToBottom();
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>sending=false);
  }
  // Correction 13 message actions.
  void replyToMessage(Map<String,dynamic> m,String plain)=>
    setState(()=>replyTo=(
      name:m['fromMe']==true?ApiClient.instance.myName:widget.name,
      text:payloadPreview(plain)));
  Future<void> forwardMessage(Map<String,dynamic> m,String plain) async {
    final friends=await showForwardSheet(context);
    if(friends==null||friends.isEmpty||!mounted) return;
    final sent=await forwardPayloadToFriends(
      parseChatPayload(plain),friends,(p)=>decryptMedia(m,p));
    if(mounted) snack(context,sent>0
      ? 'Forwarded to $sent ${sent==1?'friend':'friends'}.'
      : 'That message could not be forwarded.');
  }
  Future<void> reportMessage(Map<String,dynamic> m) async {
    if(!await showReportMessageDialog(context)||!mounted) return;
    try{
      await ApiClient.instance.postJson('/api/report-message',{
        'messageId':'${m['id']}',
        'reportedUserId':m['fromMe']==true
          ?ApiClient.instance.myId:widget.userId,
        'context':'dm:${widget.userId}',
        'reason':'Reported from chat: against community guidelines'});
      if(mounted) snack(context,'Reported. Thank you.');
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> deleteMessage(Map<String,dynamic> m) async {
    if('${m['id']}'.startsWith('tmp-')){
      // Optimistic plain bubble not confirmed by server yet.
      setState((){
        _pendingTemps.removeWhere((t)=>t['id']==m['id']);
        messages.removeWhere((e)=>e['id']==m['id']);
      });
      return;
    }
    final scope=await showDeleteMessageDialog(context,
      own:m['fromMe']==true,
      canEveryone:canDeleteForEveryone(m));
    if(scope==null||!mounted) return;
    setState((){
      if(scope=='me'){
        _hiddenIds.add('${m['id']}');
        messages.removeWhere((e)=>'${e['id']}'=='${m['id']}');
      }else{
        m['deleted']=true; m['deletedByMe']=true; m['plain']=null;
      }
    });
    LocalCache.put(_cacheKey,messages);
    try{
      await ApiClient.instance.postJson('/api/messages/delete',
        {'messageId':'${m['id']}','scope':scope});
    }catch(e){
      if(mounted){
        snack(context,deleteMessageErrorText(e,scope:scope));
        await load(silent:true);
      }
    }
  }
  Future<List<int>?> decryptMedia(Map<String,dynamic> m,ChatPayload p) async {
    final secrets=<List<int>>[];
    final winning=_msgSecrets['${m['id']}'];
    if(winning!=null) secrets.add(winning);
    if(_peerSecret!=null) secrets.add(_peerSecret!);
    // Older key generations: shared secrets are cached in
    // KeyService, so each combo costs one scalarMult ever.
    final ks=KeyService.instance;
    final pubs=<String>{if(peerPub!=null)peerPub!,
      if(m['senderPublicKey']!=null)'${m['senderPublicKey']}',
      if(m['recipientPublicKey']!=null)'${m['recipientPublicKey']}'};
    for(final pub in pubs){
      for(final k in [if(ks.current!=null)ks.current!, ...ks.history]){
        try{ secrets.add(await ks.sharedSecretBytes(pub,k)); }catch(_){}
      }
    }
    return fetchEncryptedMedia(p,secrets);
  }
  String clock(dynamic ms){
    final t=ms is num?ms.toInt():int.tryParse('${ms ?? ''}')??0;
    if(t==0) return '';
    final d=DateTime.fromMillisecondsSinceEpoch(t);
    final h=d.hour%12==0?12:d.hour%12;
    return '$h:${d.minute.toString().padLeft(2,'0')} ${d.hour<12?'am':'pm'}';
  }
  String dayLabel(){
    final items=dmTimelineItems(messages,callCards);
    if(items.isEmpty) return 'Today';
    final t=items.last['ts'];
    final ms=t is num?t.toInt():int.tryParse('${t ?? ''}')??0;
    if(ms==0) return 'Today';
    final d=DateTime.fromMillisecondsSinceEpoch(ms); final now=DateTime.now();
    if(d.year==now.year&&d.month==now.month&&d.day==now.day) return 'Today';
    return '${d.day}/${d.month}/${d.year}';
  }
  @override Widget build(BuildContext c){
    final first=widget.name.trim().split(' ').first;
    return Scaffold(
    backgroundColor:const Color(0xFFF4F0E8),
    appBar:PreferredSize(preferredSize:const Size.fromHeight(98),
      child:SafeArea(bottom:false,child:Container(
        decoration:const BoxDecoration(color:Colors.white,
          boxShadow:[BoxShadow(color:Color(0x0D000000),blurRadius:16,offset:Offset(0,6))]),
        child:DefaultTextStyle(style:const TextStyle(color:MsColors.black,fontFamily:'Nunito'),
        child:Column(children:[
          Padding(padding:const EdgeInsets.fromLTRB(16,5,16,4),
            child:Align(alignment:Alignment.centerLeft,child:MsLogo())),
          const Divider(height:1,color:MsColors.line),
          Expanded(child:Row(children:[
            IconButton(icon:const Icon(ExpoIcons.arrow_back,size:20),tooltip:'Back',
              visualDensity:VisualDensity.compact,
              constraints:const BoxConstraints(minWidth:36,minHeight:36),
              padding:EdgeInsets.zero,
              onPressed:()=>Navigator.maybePop(c)),
            InkWell(onTap:()=>openUserProfile(c,{'id':widget.userId,
                'name':widget.name,'avatar':widget.avatar}),
              customBorder:const CircleBorder(),
              child:MsAvatar(name:widget.name,imageUrl:widget.avatar,radius:19,online:peerOnline)),
            const SizedBox(width:10),
            Expanded(child:InkWell(onTap:()=>openUserProfile(c,
                {'id':widget.userId,'name':widget.name,
                 'avatar':widget.avatar}),
              child:Column(mainAxisAlignment:MainAxisAlignment.center,
              crossAxisAlignment:CrossAxisAlignment.start,children:[
                VerifiedName(name:widget.name,size:15.5,
                  badge:widget.verified||isPinkBadge(widget.name)||widget.name=='Ogunyinka Mercy',
                  pink:widget.pinkBadge||isPinkBadge(widget.name)),
                Row(children:[
                  Container(width:7,height:7,decoration:BoxDecoration(
                    color:peerOnline?MsColors.green:MsColors.muted,shape:BoxShape.circle)),
                  const SizedBox(width:5),
                  Text(peerOnline?'online - encrypted':'encrypted',
                    style:const TextStyle(color:MsColors.muted,fontSize:11.5)),
                ]),
              ]))),
            IconButton(icon:const Icon(ExpoIcons.call_outlined,size:21),
              visualDensity:VisualDensity.compact,
              constraints:const BoxConstraints(minWidth:36,minHeight:36),
              padding:EdgeInsets.zero,
              onPressed:()=>callBack('voice')),
            const SizedBox(width:4),
            IconButton(icon:const Icon(ExpoIcons.videocam_outlined,size:21),
              visualDensity:VisualDensity.compact,
              constraints:const BoxConstraints(minWidth:36,minHeight:36),
              padding:EdgeInsets.zero,
              onPressed:()=>callBack('video')),
            const SizedBox(width:8),
          ])),
        ]))))),
    body:Column(children:[
      const SizedBox(height:7),
      Container(padding:const EdgeInsets.symmetric(horizontal:11,vertical:5),
        decoration:msCardDecoration(c,radius:999),
        child:const Row(mainAxisSize:MainAxisSize.min,children:[
          Icon(ExpoIcons.lock,size:12,color:MsColors.muted),SizedBox(width:5),
          Text('Messages are end-to-end encrypted',
            style:TextStyle(color:MsColors.muted,fontSize:11.5,fontWeight:FontWeight.w600)),
        ])),
      const SizedBox(height:6),
      Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:3),
        decoration:BoxDecoration(color:const Color(0xFFE9E4D8),borderRadius:BorderRadius.circular(8)),
        child:Text(dayLabel(),style:const TextStyle(color:MsColors.muted,fontSize:11,fontWeight:FontWeight.w700))),
      Expanded(child: messages.isEmpty&&callCards.isEmpty
        ? Center(child:Padding(padding:const EdgeInsets.all(22),
            child:Text(error==null?'No messages yet. Say hello.'
              :'Messages will appear here when connection returns.',
              textAlign:TextAlign.center,
              style:const TextStyle(color:MsColors.muted,fontWeight:FontWeight.w600))))
        : Stack(children:[
          RefreshIndicator(onRefresh:load,child:ListView(
            controller:scroll.controller,
            padding:const EdgeInsets.fromLTRB(12,10,12,6),children:[
            for(final item in dmTimelineItems(messages,callCards))
            Builder(builder:(_){
              final call=item['call'] as Map<String,dynamic>?;
              if(call!=null) return CallHistoryCard(call:call,
                clockText:clock(call['createdAt']),
                onCallBack:()=>callBack(callCardKind(call)),
                onRecordVideoNote:recordVideoNote);
              final m=item['message'] as Map<String,dynamic>;
              final own=m['fromMe']==true;
              final deleted=isDeletedMessage(m);
              final plain=deleted?null:m['plain'] as String?;
              final payloadKind=plain==null?'':parseChatPayload(plain).kind;
              final tight=payloadKind=='image'||payloadKind=='video'||
                payloadKind=='sticker'||payloadKind=='legacy-media';
              final read='${m['status'] ?? ''}'.toLowerCase().contains('read')||
                '${m['status'] ?? ''}'.toLowerCase().contains('seen')||m['read']==true;
              final bubble=Align(alignment:own?Alignment.centerRight:Alignment.centerLeft,
                child:GestureDetector(
                  onLongPress:deleted
                    ? ()=>showActionSheet(c,[
                        (ExpoIcons.delete_outline,'Delete',
                          ()=>deleteMessage(m))])
                    : plain==null?null:()=>showMessageActions(c,
                        onReply:()=>replyToMessage(m,plain),
                        onForward:()=>forwardMessage(m,plain),
                        onCopy:()=>copyText(c,payloadPreview(plain)),
                        onReport:()=>reportMessage(m),
                        onDelete:()=>deleteMessage(m)),
                  child:Container(margin:const EdgeInsets.only(bottom:7),
                    padding:EdgeInsets.fromLTRB(tight?5:11,tight?5:8,11,6),
                    constraints:BoxConstraints(maxWidth:MediaQuery.of(c).size.width*0.78),
                    decoration:BoxDecoration(color:own?MsColors.black:Colors.white,
                      borderRadius:BorderRadius.only(
                        topLeft:const Radius.circular(16),topRight:const Radius.circular(16),
                        bottomLeft:Radius.circular(own?16:5),
                        bottomRight:Radius.circular(own?5:16)),
                      border:own?null:Border.all(color:MsColors.line),
                      boxShadow:const [BoxShadow(color:Color(0x14000000),blurRadius:10,offset:Offset(0,4))]),
                    child:deleted
                      ? Column(crossAxisAlignment:CrossAxisAlignment.end,mainAxisSize:MainAxisSize.min,children:[
                          deletedBubble(own||m['deletedByMe']==true),
                          const SizedBox(height:2),
                          Text(clock(m['createdAt']),
                            style:TextStyle(color:own?Colors.white60:MsColors.muted,fontSize:10)),
                        ])
                      : plain==null
                      ? Row(mainAxisSize:MainAxisSize.min,children:[
                          Icon(ExpoIcons.schedule,size:15,color:own?Colors.white70:MsColors.muted),
                          const SizedBox(width:6),
                          Flexible(child:Text('Message unavailable, restoring in a moment',
                            style:TextStyle(color:own?Colors.white:MsColors.black)))])
                      : Column(crossAxisAlignment:CrossAxisAlignment.end,mainAxisSize:MainAxisSize.min,children:[
                          Align(alignment:Alignment.centerLeft,child:mediaBubble(c,plain,own,decryptor:(p)=>decryptMedia(m,p))),
                          const SizedBox(height:2),
                          Row(mainAxisSize:MainAxisSize.min,children:[
                            Text(clock(m['createdAt']),
                              style:TextStyle(color:own?Colors.white60:MsColors.muted,fontSize:10)),
                            if(own) ...[const SizedBox(width:3),
                              Icon(ExpoIcons.done_all,size:14,
                                color:read?MsColors.green:Colors.white60)],
                          ]),
                        ]))));
              if(plain==null||deleted) return bubble;
              return SwipeToReply(swipeKey:ValueKey('swipe-dm-${m['id']}'),
                onReply:()=>replyToMessage(m,plain),child:bubble);
            }),
            if(peerTyping) Align(alignment:Alignment.centerLeft,child:Column(
              crossAxisAlignment:CrossAxisAlignment.start,children:[
                Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),
                  decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(14)),
                  child:const Text('...',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:2,color:MsColors.black))),
                const SizedBox(height:4),
                Text('$first is typing...',style:const TextStyle(color:MsColors.muted,fontSize:12)),
              ])),
          ])),
          Positioned(right:14,bottom:14,
            child:JumpToLatestButton(scroll:scroll)),
        ])),
      if(replyTo!=null) ReplyQuoteBar(quote:replyTo!,
        onCancel:()=>setState(()=>replyTo=null)),
      if(pendingMedia!=null) ChatMediaPreview(media:pendingMedia!,
        captionCtl:captionCtl,sending:sending,
        onCancel:()=>setState((){pendingMedia=null;captionCtl.clear();}),
        onSend:sendPendingMedia),
      chatComposer(c,ctl,'Message $first...',
        () async { if(pendingMedia!=null){ await sendPendingMedia(); }
          else { await send(); } },
        sendMedia,
        (m) async { final r=replyTo;
          if(r!=null) setState(()=>replyTo=null);
          await sendPicked(m,reply:r); },
        sending:sending,onSticker:sendSticker,onChanged:_pingTyping),
    ]));
  }
}

/// Group: new messages plain and instant (v0.3.17, no group key or
/// wrap needed, the end-to-end encrypted label stays). OLD
/// encrypted rows decrypt with archived AES-GCM group keys wrapped
/// per member with ECDH, untouched; missing wrap requests recovery
/// and members with the key fill wraps additively.
class GroupScreen extends StatefulWidget {
  final String groupId; final String name;
  const GroupScreen({super.key,required this.groupId,required this.name});
  @override State<GroupScreen> createState()=>_GroupScreenState();
}
class _GroupScreenState extends State<GroupScreen> {
  List<Map<String,dynamic>> messages=[]; bool loading=false; String? error;
  final ctl=TextEditingController(); SecretKey? groupKey; String? note;
  List<List<int>> _groupSecrets=[]; // every key generation we hold
  StreamSubscription<Map<String,dynamic>>? _pushSub; Timer? _syncTimer;
  int _lastTypingPing=0; bool _syncing=false; List<String> typingNames=[];
  int _lastReceiptCursor=0; bool _loadedOnce=false;
  final scroll=ChatScroll(); final captionCtl=TextEditingController();
  PickedMedia? pendingMedia; ReplyQuote? replyTo; bool sending=false;
  final _hiddenIds=<String>{};
  final _pendingTemps=<Map<String,dynamic>>[];
  String get _cacheKey=>'group_${ApiClient.instance.myId}_${widget.groupId}';
  @override void initState(){super.initState();_init();}
  @override void dispose(){_pushSub?.cancel();_syncTimer?.cancel();ctl.dispose();captionCtl.dispose();scroll.dispose();super.dispose();}
  Future<void> _init() async {
    final cached=await LocalCache.get(_cacheKey);
    if(cached is List && mounted){
      setState(()=>messages=
        cached.map((e)=>Map<String,dynamic>.from(e as Map)).toList());
      scroll.jumpToBottom();
    }
    // Push-driven ?since= delta sync, no 4s polling or
    // full-history refetch; slow 60s delta reconcile while
    // open and resumed only covers a missed push.
    _pushSub=PushCalls.events.stream.listen((d){
      if(isChatPushKind('${d['kind'] ?? ''}')) load(silent:true);
    });
    // Idle rule: reconcile backs off 60s,120s,300s cap, and
    // while the realtime socket path is healthy it does not
    // fetch at all (changed signals + FCM already sync this
    // chat; a timer fetch would only burn quota). It fetches
    // only when the socket is failing, as the missed-signal
    // safety net. Push still syncs at once either way.
    var idleStep=0;
    void scheduleReconcile(){
      const ladder=[60,120,300];
      _syncTimer=Timer(Duration(seconds:ladder[idleStep]),(){
        if(mounted && !MsRealtime.instance.healthy &&
            WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed) {
          final before=messages.length;
          load(silent:true).then((_){
            idleStep=messages.length>before?0:
              (idleStep<2?idleStep+1:2);
          });
        }
        if(mounted) scheduleReconcile();
      });
    }
    scheduleReconcile();
    await load(silent:true);
  }
  void _pingTyping(String v){
    if(v.trim().isEmpty) return;
    final now=DateTime.now().millisecondsSinceEpoch;
    if(now-_lastTypingPing<2500) return; _lastTypingPing=now;
    ApiClient.instance.postJson('/api/typing',
      {'context':'group:${widget.groupId}'}).catchError((_)=>null);
  }
  Future<SecretKey?> resolveKey(Map<String,dynamic> g) async {
    final ks=KeyService.instance;
    final stored=ks.groupKeys[widget.groupId]??[];
    final candidates=<List<int>>[for(final s in stored)
      if(base64DecodeSafe(s).length==32) base64DecodeSafe(s)];
    final wraps=<Map<String,dynamic>>[
      if(g['myWrap'] is Map) Map<String,dynamic>.from(g['myWrap'] as Map),
      for(final e in ((g['myWrapHistory'] as List?)??[])) Map<String,dynamic>.from(e as Map)];
    for(final w in wraps){
      if(w['wrapperPublicKey']==null) continue;
      for(final mine in [if(ks.current!=null)ks.current!, ...ks.history]){
        try{
          final shared=await ks.sharedWith('${w['wrapperPublicKey']}',mine);
          final raw=await ks.decryptBytes(shared,'${w['wrappedKey']}','${w['iv']}');
          candidates.add(raw); await ks.saveGroupKey(widget.groupId,raw);
        }catch(_){}
      }
    }
    // Plain era: never create a new group key or wraps for new
    // messages. Archived generations above are only for reading
    // OLD encrypted rows. No key anywhere + wraps exist means ask
    // a member to restore our wrap additively, as before.
    if(candidates.isEmpty){
      final members=((g['members'] as List?)??[]);
      final anyWrap=members.any((e)=>(e as Map)['hasWrap']==true);
      if(anyWrap){
        try{ await ApiClient.instance.postJson(
          '/api/groups/${widget.groupId}/wrap/request'); }catch(_){}
        note='Older group messages are restoring. A member opening the group will restore your access in a moment. New messages send normally.';
      }
      return null;
    }
    // Every generation stays available for decrypting older
    // messages and media. Keys are additive, never dropped.
    final seen=<String>{};
    _groupSecrets=[for(final raw in candidates)
      if(seen.add(base64Encode(raw))) raw];
    // Fill missing/requested wraps additively for other members.
    final raw=candidates.first;
    for(final e in ((g['members'] as List?)??[])){
      final m=Map<String,dynamic>.from(e as Map);
      if(m['publicKey']==null || '${m['id']}'==ApiClient.instance.myId) continue;
      if(m['hasWrap']==true && m['needsWrap']!=true) continue;
      try{
        final shared=await ks.sharedWith('${m['publicKey']}');
        final enc=await ks.encryptBytes(shared,raw);
        await ApiClient.instance.postJson('/api/groups/${widget.groupId}/wrap',
          {'userId':m['id'],'wrappedKey':enc['wrappedKey'],'iv':enc['iv'],
           'wrapperPublicKey':ks.pubJson,'recoveryOnly':m['hasWrap']==true});
      }catch(_){}
    }
    return SecretKey(raw);
  }
  Future<void> load({bool silent=false}) async {
    if(_syncing) return; _syncing=true;
    if(!silent) setState((){error=null;note=null;});
    try{
      await KeyService.instance.ensureLocal();
      final cursor=silent?chatSinceCursor(messages):0;
      final useDelta=cursor>0;
      final r=await ApiClient.instance.getJson(
        '/api/groups/${widget.groupId}/messages${useDelta?'?since=$cursor':''}') as Map;
      // Archived group keys are resolved only when OLD encrypted
      // rows are present; an all-plain group never waits for a key
      // and skips the groups fetch entirely.
      final rawRows=((r['messages'] as List?)??[]);
      if(_groupSecrets.isEmpty&&rawRows.any((e)=>
          isOldEncrypted(Map<String,dynamic>.from(e as Map)))){
        note=null;
        Map<String,dynamic>? g;
        final gr=await ApiClient.instance.getJson('/api/groups') as Map;
        for(final e in ((gr['groups'] as List?)??[])){
          if('${(e as Map)['id']}'==widget.groupId) g=Map<String,dynamic>.from(e);
        }
        if(g!=null) groupKey=await resolveKey(g);
      }
      // Paint cache first, decrypt only new messages in
      // Future.wait chunks, trying every group key generation.
      final plainCache=await PlainCache.load();
      final known=<String,String>{for(final m in messages)
        if(m['plain'] is String) '${m['id']}':m['plain'] as String};
      final out=<Map<String,dynamic>>[]; final todo=<Map<String,dynamic>>[];
      for(final e in ((r['messages'] as List?)??[])){
        final m=Map<String,dynamic>.from(e as Map);
        if(_hiddenIds.contains('${m['id']}')) continue;
        if(isDeletedMessage(m)){
          m['plain']=null; out.add(m); continue;
        }
        m['plain']=plainFromServer(m)??known['${m['id']}']
          ??plainCache['group:${m['id']}'];
        out.add(m);
        if(m['plain']==null&&isOldEncrypted(m)&&
            _groupSecrets.isNotEmpty) todo.add(m);
      }
      final merged=useDelta
        ? mergeChatDelta(
            [for(final m in messages)
              if(!'${m['id']}'.startsWith('tmp-')) m],
            out,
            deletedIds:(r['deletedIds'] as List?)??const[])
        : out;
      _pendingTemps.removeWhere((t)=>merged.any((m)=>
        (t['clientId']!=null&&m['clientId']==t['clientId'])||
        (m['fromMe']==true&&m['plain']==t['plain'])));
      merged.addAll(_pendingTemps);
      final grew=merged.length>messages.length;
      messages=merged;
      if(mounted) setState(()=>loading=false);
      scroll.maybeFollow(grew:grew);
      for(var i=0;i<todo.length;i+=24){
        final chunk=todo.sublist(i,min(i+24,todo.length));
        await Future.wait(chunk.map((m) async {
          for(final secret in _groupSecrets){
            try{
              m['plain']=await KeyService.instance.decryptText(
                SecretKey(secret),'${m['ciphertext']}','${m['iv']}');
              PlainCache.put('group','${m['id']}',m['plain'] as String);
              break;
            }catch(_){}
          }
        }));
        if(mounted) setState((){});
        scroll.keepAtBottomIfFollowing();
        await Future<void>.delayed(Duration.zero);
      }
      await PlainCache.flush();
      final typing=r['typing'];
      typingNames=typing is List?typing.map((e)=>'$e').toList():[];
      await LocalCache.put(_cacheKey,merged);
      if(chatReadReceiptNeeded(firstLoad:!_loadedOnce,
          lastReceiptCursor:_lastReceiptCursor,deltaRows:out)){
        _lastReceiptCursor=chatSinceCursor(messages)+1;
        try{ await ApiClient.instance.postJson('/api/read',{'context':'group:${widget.groupId}'}); }catch(_){}
      }
      _loadedOnce=true;
    }catch(e){ if(messages.isEmpty) error='$e'; }
    _syncing=false;
    if(mounted) setState(()=>loading=false);
  }
  String _optimistic(String payload){
    final clientId=newClientId();
    final temp=<String,dynamic>{
      'id':'tmp-$clientId','clientId':clientId,
      'fromMe':true,'plain':payload,'encrypted':false,
      'senderName':ApiClient.instance.myName,
      'createdAt':DateTime.now().millisecondsSinceEpoch,
      'status':'sent'};
    _pendingTemps.add(temp);
    setState(()=>messages=[...messages,temp]);
    scroll.jumpToBottom();
    return clientId;
  }
  Future<void> sendSticker(String sticker) async {
    final reply=replyTo;
    if(reply!=null) setState(()=>replyTo=null);
    final payload=stickerPayload(sticker,reply:reply);
    final clientId=_optimistic(payload);
    try{
      await ApiClient.instance.postJson(
        '/api/groups/${widget.groupId}/messages',
        plainGroupBody(payload,clientId:clientId));
      await load(silent:true); scroll.jumpToBottom();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> send() async {
    final text=ctl.text.trim(); if(text.isEmpty||sending) return;
    final reply=replyTo;
    final payload=textPayload(text,reply:reply);
    setState((){sending=true;replyTo=null;});
    ctl.clear(); final clientId=_optimistic(payload);
    try{
      final body=plainGroupBody(payload,clientId:clientId);
      try{ await ApiClient.instance.postJson(
          '/api/groups/${widget.groupId}/messages',body); }
      catch(e){ await Outbox.enqueue(
          '/api/groups/${widget.groupId}/messages',body);
        if(mounted) snack(context,'Offline. Message queued.'); }
      await load(silent:true); scroll.jumpToBottom();
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>sending=false);
  }
  // Correction 12: picking never auto-sends in group either.
  Future<void> sendMedia() async {
    final m=await pickChatMedia(context); if(m==null||!mounted) return;
    setState((){pendingMedia=m;captionCtl.clear();});
  }
  Future<void> sendPendingMedia() async {
    final m=pendingMedia; if(m==null||sending) return;
    var caption=captionCtl.text.trim();
    if(caption.isEmpty&&ctl.text.trim().isNotEmpty){
      caption=ctl.text.trim(); ctl.clear();
    }
    final reply=replyTo;
    setState((){pendingMedia=null;captionCtl.clear();replyTo=null;});
    await sendPicked(m,caption:caption,reply:reply);
  }
  Future<void> sendPicked(PickedMedia m,
      {String caption='',ReplyQuote? reply}) async {
    if(sending) return;
    setState(()=>sending=true);
    try{
      final payload=await uploadPlainChatMedia(m,
        caption:caption,reply:reply);
      final clientId=_optimistic(payload);
      await ApiClient.instance.postJson(
        '/api/groups/${widget.groupId}/messages',
        plainGroupBody(payload,clientId:clientId));
      await load(silent:true); scroll.jumpToBottom();
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>sending=false);
  }
  // Correction 13 message actions.
  String senderNameOf(Map<String,dynamic> m)=>m['fromMe']==true
    ? ApiClient.instance.myName
    : ('${m['senderName'] ?? ''}'.isNotEmpty
        ? '${m['senderName']}' : 'Student');
  String senderIdOf(Map<String,dynamic> m)=>m['fromMe']==true
    ? ApiClient.instance.myId
    : '${m['senderId'] ?? m['sender_id'] ?? m['user_id'] ?? m['uid'] ?? ''}';
  void replyToMessage(Map<String,dynamic> m,String plain)=>
    setState(()=>replyTo=(name:senderNameOf(m),
      text:payloadPreview(plain)));
  Future<void> forwardMessage(Map<String,dynamic> m,String plain) async {
    final friends=await showForwardSheet(context);
    if(friends==null||friends.isEmpty||!mounted) return;
    final sent=await forwardPayloadToFriends(parseChatPayload(plain),
      friends,(p)=>fetchEncryptedMedia(p,_groupSecrets));
    if(mounted) snack(context,sent>0
      ? 'Forwarded to $sent ${sent==1?'friend':'friends'}.'
      : 'That message could not be forwarded.');
  }
  Future<void> reportMessage(Map<String,dynamic> m) async {
    if(!await showReportMessageDialog(context)||!mounted) return;
    try{
      await ApiClient.instance.postJson('/api/report-message',{
        'messageId':'${m['id']}','reportedUserId':senderIdOf(m),
        'context':'group:${widget.groupId}',
        'reason':'Reported from chat: against community guidelines'});
      if(mounted) snack(context,'Reported. Thank you.');
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> deleteMessage(Map<String,dynamic> m) async {
    if('${m['id']}'.startsWith('tmp-')){
      // Optimistic plain bubble not confirmed by server yet.
      setState((){
        _pendingTemps.removeWhere((t)=>t['id']==m['id']);
        messages.removeWhere((e)=>e['id']==m['id']);
      });
      return;
    }
    final scope=await showDeleteMessageDialog(context,
      own:m['fromMe']==true,
      canEveryone:canDeleteForEveryone(m));
    if(scope==null||!mounted) return;
    setState((){
      if(scope=='me'){
        _hiddenIds.add('${m['id']}');
        messages.removeWhere((e)=>'${e['id']}'=='${m['id']}');
      }else{
        m['deleted']=true; m['deletedByMe']=true; m['plain']=null;
      }
    });
    LocalCache.put(_cacheKey,messages);
    try{
      await ApiClient.instance.postJson('/api/messages/delete',
        {'messageId':'${m['id']}','scope':scope,
         'groupId':widget.groupId});
    }catch(e){
      if(mounted){
        snack(context,deleteMessageErrorText(e,scope:scope));
        await load(silent:true);
      }
    }
  }
  String clock(dynamic ms){
    final t=ms is num?ms.toInt():int.tryParse('${ms ?? ''}')??0;
    if(t==0) return '';
    final d=DateTime.fromMillisecondsSinceEpoch(t);
    final h=d.hour%12==0?12:d.hour%12;
    return '$h:${d.minute.toString().padLeft(2,'0')} ${d.hour<12?'am':'pm'}';
  }
  @override Widget build(BuildContext c)=>Scaffold(
    backgroundColor:const Color(0xFFF7F2E9),
    appBar:PreferredSize(preferredSize:const Size.fromHeight(98),
      child:SafeArea(bottom:false,child:Container(
        decoration:const BoxDecoration(color:Colors.white,
          boxShadow:[BoxShadow(color:Color(0x0D000000),blurRadius:16,offset:Offset(0,6))]),
        child:DefaultTextStyle(style:const TextStyle(color:MsColors.black,fontFamily:'Nunito'),
        child:Column(children:[
          const Padding(padding:EdgeInsets.fromLTRB(16,5,16,4),
            child:Align(alignment:Alignment.centerLeft,child:MsLogo())),
          const Divider(height:1,color:MsColors.line),
          Expanded(child:Row(children:[
            IconButton(icon:const Icon(ExpoIcons.arrow_back,size:20),tooltip:'Back',
              visualDensity:VisualDensity.compact,
              constraints:const BoxConstraints(minWidth:36,minHeight:36),
              padding:EdgeInsets.zero,
              onPressed:()=>Navigator.maybePop(c)),
            Container(width:38,height:38,
              decoration:BoxDecoration(shape:BoxShape.circle,
                border:Border.all(color:MsColors.line,width:1.5)),
              child:ClipOval(child:Image.asset('assets/icon/icon-512.png',fit:BoxFit.cover))),
            const SizedBox(width:10),
            Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,
              crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text(widget.name,style:const TextStyle(fontSize:15.5,fontWeight:FontWeight.w900),
                  overflow:TextOverflow.ellipsis),
                const Row(children:[
                  Icon(ExpoIcons.lock,size:12,color:MsColors.green),SizedBox(width:4),
                  Text('encrypted group',
                    style:TextStyle(color:MsColors.muted,fontSize:11.5,fontWeight:FontWeight.w700)),
                ]),
              ])),
            IconButton(icon:const Icon(ExpoIcons.call_outlined,size:21),
              tooltip:'Voice call',
              visualDensity:VisualDensity.compact,
              constraints:const BoxConstraints(minWidth:36,minHeight:36),
              padding:EdgeInsets.zero,
              onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>CallScreen(
                peerName:widget.name,groupId:widget.groupId,kind:'voice')))),
            IconButton(icon:const Icon(ExpoIcons.videocam_outlined,size:22),
              tooltip:'Video call',
              visualDensity:VisualDensity.compact,
              constraints:const BoxConstraints(minWidth:36,minHeight:36),
              padding:EdgeInsets.zero,
              onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>CallScreen(
                peerName:widget.name,groupId:widget.groupId,kind:'video')))),
            const SizedBox(width:8),
          ])),
        ]))))),
    body:Column(children:[
      const SizedBox(height:7),
      Container(padding:const EdgeInsets.symmetric(horizontal:11,vertical:5),
        decoration:msCardDecoration(c,radius:999),
        child:const Row(mainAxisSize:MainAxisSize.min,children:[
          Icon(ExpoIcons.lock,size:12,color:MsColors.muted),SizedBox(width:5),
          Text('Messages are end-to-end encrypted',
            style:TextStyle(color:MsColors.muted,fontSize:11.5,fontWeight:FontWeight.w700)),
        ])),
      if(note!=null) Container(margin:const EdgeInsets.fromLTRB(14,8,14,0),
        padding:const EdgeInsets.all(10),
        decoration:msCardDecoration(c,radius:16,color:const Color(0xFFFFF3D6)),
        child:Row(children:[
          const Icon(ExpoIcons.schedule,size:18),const SizedBox(width:8),
          Expanded(child:Text(note!,style:const TextStyle(fontSize:12,height:1.35,color:MsColors.black))),
        ])),
      Expanded(child: messages.isEmpty
        ? Center(child:Padding(padding:const EdgeInsets.all(22),
            child:Text(error==null?'No group messages yet.'
              :'Messages will appear here when connection returns.',
              textAlign:TextAlign.center,
              style:const TextStyle(color:MsColors.muted,fontWeight:FontWeight.w600))))
        : Stack(children:[
          RefreshIndicator(onRefresh:load,child:ListView(
            controller:scroll.controller,
            padding:const EdgeInsets.fromLTRB(12,10,12,6),children:[
            for(final m in messages) Builder(builder:(_){
              final own=m['fromMe']==true;
              final deleted=isDeletedMessage(m);
              final plain=deleted?null:m['plain'] as String?;
              final bubble=Align(alignment:own?Alignment.centerRight:Alignment.centerLeft,
                child:GestureDetector(
                  onLongPress:deleted
                    ? ()=>showActionSheet(c,[
                        (ExpoIcons.delete_outline,'Delete',
                          ()=>deleteMessage(m))])
                    : plain==null?null:()=>showMessageActions(c,
                        onReply:()=>replyToMessage(m,plain),
                        onForward:()=>forwardMessage(m,plain),
                        onCopy:()=>copyText(c,payloadPreview(plain)),
                        onReport:()=>reportMessage(m),
                        onDelete:()=>deleteMessage(m)),
                child:Container(margin:const EdgeInsets.only(bottom:7),
                  padding:const EdgeInsets.fromLTRB(11,8,11,6),
                  constraints:BoxConstraints(maxWidth:MediaQuery.of(c).size.width*0.78),
                  decoration:BoxDecoration(color:own?MsColors.black:Colors.white,
                    borderRadius:BorderRadius.only(
                      topLeft:const Radius.circular(16),topRight:const Radius.circular(16),
                      bottomLeft:Radius.circular(own?16:5),
                      bottomRight:Radius.circular(own?5:16)),
                    border:own?null:Border.all(color:MsColors.line),
                    boxShadow:const[BoxShadow(color:Color(0x14000000),blurRadius:10,offset:Offset(0,4))]),
                  child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
                    if(!own && '${m['senderName'] ?? ''}'.isNotEmpty) ...[
                      InkWell(onTap:()=>openUserProfile(c,{
                          'id':m['senderId'] ?? m['sender_id'] ??
                            m['user_id'] ?? m['uid'],
                          'name':'${m['senderName']}',
                          'avatar':'${m['senderAvatar'] ?? ''}'.isNotEmpty ? m['senderAvatar'] : ApiClient.instance.userMedia(m,'avatar')}),
                        child:VerifiedName(name:'${m['senderName']}',size:12.5,
                          badge:hasVerifiedBadge({...m,'name':'${m['senderName']}'}),
                          pink:isPinkBadge('${m['senderName']}'))),
                      const SizedBox(height:3)],
                    if(deleted) deletedBubble(own||m['deletedByMe']==true)
                    else if(plain==null) Row(mainAxisSize:MainAxisSize.min,children:[
                      Icon(ExpoIcons.schedule,size:15,color:own?Colors.white70:MsColors.muted),
                      const SizedBox(width:6),
                      Flexible(child:Text('Message unavailable, restoring in a moment',
                        style:TextStyle(color:own?Colors.white:MsColors.black)))])
                    else mediaBubble(c,plain,own,decryptor:(p)=>fetchEncryptedMedia(p,_groupSecrets)),
                    const SizedBox(height:2),
                    Align(alignment:Alignment.centerRight,child:Row(
                      mainAxisSize:MainAxisSize.min,children:[
                      Text(clock(m['createdAt']),
                        style:TextStyle(color:own?Colors.white60:MsColors.muted,fontSize:10)),
                      if(own) ...[const SizedBox(width:3),
                        const Icon(ExpoIcons.done_all,size:14,color:Colors.white60)],
                    ])),
                  ]))));
              if(plain==null||deleted) return bubble;
              return SwipeToReply(
                swipeKey:ValueKey('swipe-group-${m['id']}'),
                onReply:()=>replyToMessage(m,plain),child:bubble);
            })])),
          Positioned(right:14,bottom:14,
            child:JumpToLatestButton(scroll:scroll)),
        ])),
      if(typingNames.isNotEmpty) Align(alignment:Alignment.centerLeft,
        child:Padding(padding:const EdgeInsets.fromLTRB(14,2,14,4),
          child:Text('${typingNames.first.split(' ').first} is typing...',
            style:const TextStyle(color:MsColors.muted,fontSize:12,
              fontWeight:FontWeight.w700)))),
      if(replyTo!=null) ReplyQuoteBar(quote:replyTo!,
        onCancel:()=>setState(()=>replyTo=null)),
      if(pendingMedia!=null) ChatMediaPreview(media:pendingMedia!,
        captionCtl:captionCtl,sending:sending,
        onCancel:()=>setState((){pendingMedia=null;captionCtl.clear();}),
        onSend:sendPendingMedia),
      chatComposer(c,ctl,'Message group...',
        () async { if(pendingMedia!=null){ await sendPendingMedia(); }
          else { await send(); } },
        sendMedia,
        (m) async { final r=replyTo;
          if(r!=null) setState(()=>replyTo=null);
          await sendPicked(m,reply:r); },
        sending:sending,onSticker:sendSticker,onChanged:_pingTyping),
    ]));
}
List<int> base64DecodeSafe(String s){ try{ return base64Decode(s); }catch(_){ return []; } }

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});
  @override State<AssistantScreen> createState()=>_AssistantScreenState();
}
class _AssistantScreenState extends State<AssistantScreen> {
  final ctl=TextEditingController();
  final scroll=ChatScroll();
  final msgs=<Map<String,dynamic>>[];
  bool busy=false; PickedMedia? pending;
  // Persistent on-device Assistant history for this student only.
  // Server still wipes its copy within 24 hours; local cache stays
  // on the phone until the student clears app data. No cross-student
  // memory: cache key is scoped to the signed-in user id.
  String get cacheKey=>'assistant_cache_${ApiClient.instance.myId}';
  @override void initState(){super.initState();restoreCache();}
  @override void dispose(){ctl.dispose();scroll.dispose();super.dispose();}
  Future<void> restoreCache() async {
    try{
      final prefs=await SharedPreferences.getInstance();
      final raw=prefs.getString(cacheKey);
      if(raw==null||raw.isEmpty) return;
      final list=jsonDecode(raw) as List;
      final restored=list.map((e){
        final m=Map<String,dynamic>.from(e as Map);
        final text='${m['text'] ?? ''}';
        if(m['own']!=true && (text.contains('TimeoutException') ||
            text.contains('Future not completed') ||
            text.startsWith('Exception:'))){
          m['text']='Assistant took too long to reply. Please try again.';
          m['retry']=true;
        }
        return m;
      }).toList();
      if(mounted){
        setState(()=>msgs.addAll(restored));
        scroll.jumpToBottom();
      }
    }catch(_){}
  }
  Future<void> saveCache() async {
    try{
      final prefs=await SharedPreferences.getInstance();
      final keep=msgs.length>500?msgs.sublist(msgs.length-500):msgs;
      await prefs.setString(cacheKey,jsonEncode(keep));
    }catch(_){}
  }
  Future<void> askAssistant(String message,{String imageUrl='',
      Map<String,dynamic>? failed}) async {
    try{
      final r=await ApiClient.instance.postJson('/api/assistant/chat',
        {'message':message,if(imageUrl.isNotEmpty)'imageUrl':imageUrl},
        const Duration(seconds:90));
      final reply='${(r as Map)['reply'] ?? ''}'.trim();
      if(reply.isEmpty) throw Exception('empty reply');
      setState((){
        if(failed!=null) msgs.remove(failed);
        msgs.add({'text':reply,'own':false,
          'at':DateTime.now().millisecondsSinceEpoch});
      });
      scroll.maybeFollow(grew:true);
    }catch(_){
      // Never show raw TimeoutException or exception text to a student.
      setState((){
        if(failed!=null) msgs.remove(failed);
        msgs.add({'text':'Assistant took too long to reply. '
            'Check your connection, then tap Try again.',
          'own':false,'retry':true,'retryMessage':message,
          'retryImageUrl':imageUrl,
          'at':DateTime.now().millisecondsSinceEpoch});
      });
      scroll.maybeFollow(grew:true);
    }
    await saveCache();
  }
  Future<void> send() async {
    final caption=ctl.text.trim();
    if(busy||(caption.isEmpty&&pending==null)) return;
    final picked=pending;
    setState((){busy=true;pending=null;ctl.clear();});
    try{
      if(picked==null){
        setState(()=>msgs.add({'text':caption,'own':true,
          'at':DateTime.now().millisecondsSinceEpoch}));
        scroll.jumpToBottom();
        await saveCache();
        await askAssistant(caption);
      } else {
        final lite=await uploadLiteMedia(
          picked.path,'assistant',picked.mime);
        final up={'key':lite.key,'url':lite.url};
        final marker=mediaMarker(up,picked,caption:caption);
        setState(()=>msgs.add({'text':marker,'own':true,
          'at':DateTime.now().millisecondsSinceEpoch}));
        scroll.jumpToBottom();
        await saveCache();
        final url=ApiClient.instance.mediaUrl(lite.url);
        await askAssistant(
          caption.isEmpty
            ? 'Please solve the assignment in the picture step by step.'
            : caption,
          imageUrl:url);
      }
    }catch(_){
      setState(()=>msgs.add({'text':'That picture could not be sent. '
          'Check your connection, then try again.','own':false,'retry':true,
        'retryMessage':caption,'retryImageUrl':'',
        'at':DateTime.now().millisecondsSinceEpoch}));
      await saveCache();
    }
    if(mounted) setState(()=>busy=false);
  }
  Future<void> sendMedia() async {
    if(busy) return;
    final m=await pickChatMedia(context); if(m==null) return;
    // Select first, add text, then send together. Nothing uploads
    // or sends until the student taps send.
    setState(()=>pending=m);
  }
  Future<void> retryMessage(Map<String,dynamic> m) async {
    if(busy) return;
    final message='${m['retryMessage'] ?? ''}'.trim();
    if(message.isEmpty){ snack(context,'Write your question again, then send.'); return; }
    setState(()=>busy=true);
    await askAssistant(message,
      imageUrl:'${m['retryImageUrl'] ?? ''}',failed:m);
    if(mounted) setState(()=>busy=false);
  }
  Future<void> sendPrompt(String prompt) async {
    ctl.text=prompt; await send();
  }
  String clock(dynamic ms){
    final t=ms is num?ms.toInt():0;
    if(t==0) return '';
    final d=DateTime.fromMillisecondsSinceEpoch(t);
    final h=d.hour%12==0?12:d.hour%12;
    return '$h:${d.minute.toString().padLeft(2,'0')} ${d.hour<12?'AM':'PM'}';
  }
  @override Widget build(BuildContext c){
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:3),
      body:SafeArea(child:Column(children:[
        Padding(padding:const EdgeInsets.fromLTRB(6,6,6,6),child:Row(children:[
          IconButton(icon:const Icon(ExpoIcons.arrow_back_ios_new,size:20),
            visualDensity:VisualDensity.compact,
            constraints:const BoxConstraints(minWidth:36,minHeight:36),
            padding:EdgeInsets.zero,
            onPressed:()=>Navigator.pop(c)),
          ClipRRect(borderRadius:BorderRadius.circular(10),
            child:Image.asset('assets/icon/icon-512.png',width:38,height:38,fit:BoxFit.cover)),
          const SizedBox(width:8),
          const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            // Scale-down fit: the full approved title always shows
            // at 390 wide, never ellipsised.
            FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,
              child:Row(mainAxisSize:MainAxisSize.min,children:[
                Text('MiddleSchools Assistant',maxLines:1,softWrap:false,
                  style:TextStyle(fontSize:16.5,fontWeight:FontWeight.w900,
                    letterSpacing:-0.2)),
                SizedBox(width:5),MsVerifiedBadge(pink:true,size:16)])),
            Row(children:[Icon(ExpoIcons.circle,size:7,color:MsColors.green),SizedBox(width:5),
              Expanded(child:Text('Schoolwork help - private to you',
                maxLines:1,overflow:TextOverflow.ellipsis,
                style:TextStyle(color:MsColors.muted,fontSize:12)))]),
          ])),
          IconButton(icon:const Icon(ExpoIcons.more_vert,size:20),
            visualDensity:VisualDensity.compact,
            constraints:const BoxConstraints(minWidth:36,minHeight:36),
            padding:EdgeInsets.zero,
            onPressed:()=>showActionSheet(c,[
              (ExpoIcons.delete_outline,'Clear local cache',() async {
                final prefs=await SharedPreferences.getInstance();
                await prefs.remove(cacheKey);
                if(mounted) setState(()=>msgs.clear());
              }),
            ])),
          // No call buttons: MiddleSchools Assistant cannot be called.
        ])),
        // Zenas rectification: no line under Assistant header,
        // exactly like approved design.
        Expanded(child:msgs.isEmpty
          ? Align(alignment:Alignment.topCenter,
              child:Padding(padding:const EdgeInsets.fromLTRB(16,18,16,0),
              child:MsCard(
              padding:const EdgeInsets.symmetric(horizontal:16,vertical:16),
              child:Column(mainAxisSize:MainAxisSize.min,children:[
                Container(width:44,height:44,
                  decoration:BoxDecoration(borderRadius:BorderRadius.circular(13),
                    boxShadow:const[BoxShadow(color:Color(0x26000000),blurRadius:12,offset:Offset(0,5))]),
                  child:ClipRRect(borderRadius:BorderRadius.circular(13),
                    child:Image.asset('assets/icon/icon-512.png',fit:BoxFit.cover))),
                const SizedBox(height:10),
                const Text('Ask a schoolwork question',
                  style:TextStyle(fontSize:15.5,fontWeight:FontWeight.w900)),
                const SizedBox(height:4),
                const Text('MiddleSchools Assistant explains step by step, private to you.',
                  textAlign:TextAlign.center,
                  style:TextStyle(color:MsColors.muted,height:1.35,fontSize:12.5)),
              ]))))
          : Stack(children:[
            ListView(controller:scroll.controller,
              padding:const EdgeInsets.fromLTRB(14,10,14,6),children:[
              Center(child:Container(
                padding:const EdgeInsets.symmetric(horizontal:12,vertical:4),
                decoration:BoxDecoration(color:MsColors.grey,borderRadius:BorderRadius.circular(14)),
                child:const Text('Today',style:TextStyle(color:MsColors.muted,fontSize:12,fontWeight:FontWeight.w700)))),
              const SizedBox(height:10),
              for(final m in msgs) ...[
                if(m['own']==true)
                  Align(alignment:Alignment.centerRight,child:Column(
                    crossAxisAlignment:CrossAxisAlignment.end,children:[
                    Container(
                      padding:const EdgeInsets.all(12),
                      constraints:BoxConstraints(maxWidth:MediaQuery.of(c).size.width*0.80),
                      decoration:const BoxDecoration(color:MsColors.black,
                        borderRadius:BorderRadius.only(
                          topLeft:Radius.circular(17),topRight:Radius.circular(17),
                          bottomLeft:Radius.circular(17),bottomRight:Radius.circular(5)),
                        boxShadow:[BoxShadow(color:Color(0x26000000),blurRadius:12,offset:Offset(0,5))]),
                      child:mediaBubble(c,'${m['text']}',true)),
                    const SizedBox(height:3),
                    Row(mainAxisSize:MainAxisSize.min,children:[
                      Text(clock(m['at']),style:const TextStyle(color:MsColors.muted,fontSize:11)),
                      const SizedBox(width:3),
                      const Icon(ExpoIcons.done_all,size:14,color:MsColors.green)]),
                  ]))
                else
                  Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    ClipRRect(borderRadius:BorderRadius.circular(9),
                      child:Image.asset('assets/icon/icon-512.png',width:38,height:38,fit:BoxFit.cover)),
                    const SizedBox(width:8),
                    Expanded(child:Container(
                      decoration:msCardDecoration(c,radius:16),
                      child:ClipRRect(borderRadius:BorderRadius.circular(16),
                        child:IntrinsicHeight(child:Row(
                          crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                          Container(width:3,color:MsColors.green),
                          Expanded(child:Padding(padding:const EdgeInsets.all(12),
                            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        const VerifiedName(name:'MiddleSchools Assistant',
                          size:14.5,badge:true,pink:true),
                        const SizedBox(height:6),
                        mediaBubble(c,'${m['text']}',false),
                        if(m['retry']==true) Padding(
                          padding:const EdgeInsets.only(top:9),
                          child:SizedBox(height:38,child:FilledButton.icon(
                            onPressed:busy?null:()=>retryMessage(m),
                            style:FilledButton.styleFrom(
                              backgroundColor:MsColors.black,
                              foregroundColor:Colors.white,
                              shape:RoundedRectangleBorder(
                                borderRadius:BorderRadius.circular(12))),
                            icon:const Icon(ExpoIcons.reply_outlined,size:17),
                            label:const Text('Try again',
                              style:TextStyle(fontWeight:FontWeight.w900))))),
                        const SizedBox(height:8),
                        Row(children:[
                          InkWell(onTap:()=>copyText(c,'${m['text']}'),
                            child:const Icon(ExpoIcons.copy_outlined,size:18,color:MsColors.muted)),
                          const SizedBox(width:14),
                          InkWell(onTap:(){
                              setState(()=>m['feedback']=m['feedback']=='up'?null:'up');
                              saveCache();
                            },
                            child:Icon(m['feedback']=='up'
                                ?ExpoIcons.thumb_up:ExpoIcons.thumb_up_outlined,
                              size:18,color:m['feedback']=='up'
                                ?MsColors.green:MsColors.muted)),
                          const SizedBox(width:14),
                          InkWell(onTap:(){
                              setState(()=>m['feedback']=m['feedback']=='down'?null:'down');
                              saveCache();
                            },
                            child:Icon(m['feedback']=='down'
                                ?ExpoIcons.thumb_down:ExpoIcons.thumb_down_outlined,
                              size:18,color:m['feedback']=='down'
                                ?MsColors.red:MsColors.muted)),
                          const Spacer(),
                          Text(clock(m['at']),style:const TextStyle(color:MsColors.muted,fontSize:11)),
                        ]),
                            ]))),
                        ]))))),
                  ]),
                const SizedBox(height:10),
              ],
            ]),
            Positioned(right:14,bottom:14,
            child:JumpToLatestButton(scroll:scroll)),
          ])),
        if(busy) const LinearProgressIndicator(color:MsColors.yellow),
        Padding(padding:const EdgeInsets.fromLTRB(14,6,14,0),
          child:Wrap(spacing:8,runSpacing:8,children:[
            for(final chip in [
              (ExpoIcons.calculate_outlined,'Help with Maths','Help me with this Maths question step by step: '),
              (ExpoIcons.menu_book_outlined,'Explain a topic','Explain this topic for my class: '),
              (ExpoIcons.help_outline,'Quiz me','Quiz me on this subject, one question at a time: '),
              (ExpoIcons.description_outlined,'Summarise my notes','Summarise these notes for revision: '),
            ])
              InkWell(borderRadius:BorderRadius.circular(14),
                onTap:busy?null:(){
                  ctl.text=chip.$3;
                  ctl.selection=TextSelection.collapsed(offset:ctl.text.length);
                },
                child:Container(
                  padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),
                  decoration:msCardDecoration(c,radius:14),
                  child:Row(mainAxisSize:MainAxisSize.min,children:[
                    Icon(chip.$1,size:17),const SizedBox(width:6),
                    Text(chip.$2,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:13)),
                  ]))),
          ])),
        Container(margin:const EdgeInsets.fromLTRB(14,8,14,0),
          padding:const EdgeInsets.all(11),
          decoration:msCardDecoration(c,radius:13,color:const Color(0xFFFFF6DC)),
          child:const Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Icon(ExpoIcons.shield_outlined,size:20),SizedBox(width:8),
            Expanded(child:Text(
              'Note: This chat is saved in local cache on your phone only. For schoolwork only.',
              style:TextStyle(height:1.35,fontSize:12.5,color:MsColors.black)))])),
        if(pending!=null) Container(
          margin:const EdgeInsets.fromLTRB(14,8,14,0),
          padding:const EdgeInsets.all(9),
          decoration:msCardDecoration(c,radius:16),
          child:Row(children:[
            ClipRRect(borderRadius:BorderRadius.circular(11),
              child:pending!.kind=='image'
                ? Image.file(File(pending!.path),width:58,height:58,fit:BoxFit.cover,
                    errorBuilder:(_,__,___)=>const SizedBox(width:58,height:58,
                      child:Icon(ExpoIcons.photo_outlined,size:26)))
                : Container(width:58,height:58,color:MsColors.grey,
                    child:Icon(pending!.kind=='video'
                      ?ExpoIcons.videocam_outlined:ExpoIcons.insert_drive_file_outlined,
                      size:26))),
            const SizedBox(width:11),
            const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
              children:[
                Text('Picture ready',style:TextStyle(fontWeight:FontWeight.w900)),
                SizedBox(height:2),
                Text('Add your question below, then tap send.',
                  style:TextStyle(color:MsColors.muted,fontSize:12.5,height:1.3)),
              ])),
            IconButton(icon:const Icon(ExpoIcons.close_rounded),
              tooltip:'Remove picture',
              onPressed:busy?null:()=>setState(()=>pending=null)),
          ])),
        SafeArea(child:Padding(padding:const EdgeInsets.fromLTRB(14,8,14,10),
          child:Row(children:[
          Expanded(child:Container(decoration:msCardDecoration(c,radius:24),
            child:TextField(controller:ctl,
              style:const TextStyle(fontSize:14,fontWeight:FontWeight.w600),
              textInputAction:TextInputAction.send,
              decoration:InputDecoration(hintText:pending==null?'Ask about your schoolwork...':'Add a caption...',
                filled:false,border:InputBorder.none,
                enabledBorder:InputBorder.none,focusedBorder:InputBorder.none,
                contentPadding:const EdgeInsets.fromLTRB(16,11,4,11),
                suffixIcon:IconButton(icon:const Icon(ExpoIcons.attach_file,size:21),
                  visualDensity:VisualDensity.compact,
                  constraints:const BoxConstraints(minWidth:36,minHeight:36),
                  padding:EdgeInsets.zero,
                  tooltip:'Attach picture, video or file',onPressed:busy?null:sendMedia)),
              onSubmitted:(_)=>send()))),
          const SizedBox(width:8),
          InkWell(onTap:busy?null:send,customBorder:const CircleBorder(),
            child:Container(width:46,height:46,
              decoration:const BoxDecoration(color:MsColors.yellow,shape:BoxShape.circle,
                boxShadow:[BoxShadow(color:Color(0x40FFC531),blurRadius:16,offset:Offset(0,7))]),
              child:const Icon(ExpoIcons.send_rounded,size:21,color:MsColors.black))),
        ]))),
      ])),
    );
  }
}
