import 'dart:async';
import '../../host/expo_icons.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;
import 'dart:typed_data' show Uint8List;
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../../host/crypto_keys.dart';
import '../../host/offline.dart';
import '../../host/push_calls.dart';
import '../../host/cache_sync.dart';
import '../menu/menu_screens.dart';
import '../calls/call_screen.dart';
import '../friends/friends_screen.dart';
import '../profile/profile_screen.dart';
import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:video_player/video_player.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;


/// Chat payloads match the PWA exactly (app.js/app2.js sendPayload,
/// sendChatImage, toggleRecord, messageBubble). The encrypted
/// message text is JSON: {kind:'text',text}, {kind:'sticker',
/// sticker:id}, and for media {kind:'image'|'audio'|'video',
/// mediaKey, iv, mime} where the media bytes themselves are
/// AES-GCM encrypted with the chat key and uploaded raw to
/// /api/upload-encrypted. Voice adds duration (and PWA peaks).
/// Old mobile MS_MEDIA:/MS_STICKER: markers still render, but are
/// never sent any more, so the PWA no longer shows them raw.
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
String textPayload(String text)=>jsonEncode({'kind':'text','text':text});
String stickerPayload(String id)=>jsonEncode({'kind':'sticker','sticker':id});
String mediaPayload({required String kind,required String mediaKey,
    required String iv,required String mime,double? duration,String? name,
    String? caption})=>jsonEncode({'kind':kind,'mediaKey':mediaKey,'iv':iv,
  'mime':mime,
  if(duration!=null)'duration':(duration*10).round()/10,
  if(name!=null&&name.isNotEmpty)'name':name,
  if(caption!=null&&caption.trim().isNotEmpty)'caption':caption.trim()});

class ChatPayload {
  final String kind; // text|sticker|image|audio|video|file|unavailable|legacy-media|legacy-sticker
  final String text; final String stickerId; final String mediaKey;
  final String iv; final String mime; final double? duration;
  final List<double> peaks; final String name; final String caption;
  final String legacyUrl; final String legacyKind;
  final String replyName; final String replyText; final String raw;
  const ChatPayload({required this.kind,required this.raw,this.text='',
    this.stickerId='',this.mediaKey='',this.iv='',this.mime='',
    this.duration,this.peaks=const[],this.name='',this.caption='',
    this.legacyUrl='',this.legacyKind='',this.replyName='',this.replyText=''});
  bool get isEncryptedMedia=>
    (kind=='image'||kind=='audio'||kind=='video'||kind=='file')&&
    mediaKey.isNotEmpty&&iv.isNotEmpty;
}
ChatPayload parseChatPayload(String plain){
  if(plain.startsWith('MS_STICKER:')){
    final v=plain.substring(11).trim();
    return isStickerId(v)
      ? ChatPayload(kind:'sticker',stickerId:v,raw:plain)
      : ChatPayload(kind:'legacy-sticker',text:v,raw:plain);
  }
  if(plain.startsWith('MS_MEDIA:')){
    try{
      final m=Map<String,dynamic>.from(jsonDecode(plain.substring(9)) as Map);
      return ChatPayload(kind:'legacy-media',raw:plain,
        legacyUrl:'${m['url'] ?? ''}',legacyKind:'${m['kind'] ?? ''}',
        mime:'${m['mime'] ?? ''}',caption:'${m['caption'] ?? ''}',
        name:'${m['name'] ?? ''}');
    }catch(_){ return ChatPayload(kind:'text',text:plain,raw:plain); }
  }
  try{
    final o=jsonDecode(plain);
    if(o is Map && o['kind'] is String){
      final m=Map<String,dynamic>.from(o);
      final reply=m['reply'] is Map
        ? Map<String,dynamic>.from(m['reply'] as Map)
        : const <String,dynamic>{};
      ChatPayload make(String kind)=>ChatPayload(kind:kind,raw:plain,
        text:'${m['text'] ?? ''}',stickerId:'${m['sticker'] ?? ''}',
        mediaKey:'${m['mediaKey'] ?? ''}',iv:'${m['iv'] ?? ''}',
        mime:'${m['mime'] ?? ''}',
        duration:m['duration'] is num?(m['duration'] as num).toDouble():null,
        peaks:((m['peaks'] as List?)??[]).whereType<num>()
          .map((e)=>e.toDouble()).toList(),
        name:'${m['name'] ?? ''}',caption:'${m['caption'] ?? ''}',
        replyName:'${reply['name'] ?? ''}',replyText:'${reply['text'] ?? ''}');
      switch(m['kind']){
        case 'text': return make('text');
        case 'sticker':
          return isStickerId('${m['sticker'] ?? ''}')
            ? make('sticker')
            : ChatPayload(kind:'text',text:'Sticker',raw:plain);
        case 'image': case 'video': case 'file': return make('${m['kind']}');
        case 'audio': case 'voice': return make('audio');
        case 'unavailable': return make('unavailable');
      }
    }
  }catch(_){}
  // Plain text: messages sent by older mobile builds, rendered as
  // text exactly like the PWA renders non-JSON message text.
  return ChatPayload(kind:'text',text:plain,raw:plain);
}
String payloadPreview(String plain){
  final p=parseChatPayload(plain);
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
        const Text('Picture, video or file. It travels inside the encrypted message.',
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
    : await picker.pickImage(source:choice=='camera'?ImageSource.camera:ImageSource.gallery,imageQuality:85);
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
/// Encrypt picked media with the chat key and upload the cipher
/// bytes raw to /api/upload-encrypted, exactly like the PWA
/// (sendChatImage/toggleRecord). Returns the payload JSON string
/// to encrypt as the message text. Voice mime is audio/mp4.
Future<String> uploadEncryptedChatMedia(SecretKey key,PickedMedia m) async {
  final bytes=await File(m.path).readAsBytes();
  if(bytes.length>5900000)
    throw Exception('That file is too big to send in chat (about 6MB max).');
  final enc=await KeyService.instance.encryptMediaBytes(key,bytes);
  final res=await http.post(
    Uri.parse('${ApiClient.base}/api/upload-encrypted'),
    headers:{'Content-Type':'application/octet-stream',
      if(ApiClient.instance.signedIn)'Cookie':ApiClient.instance.cookie!},
    body:enc.cipher).timeout(const Duration(seconds:60));
  dynamic data;
  try{ data=jsonDecode(res.body); }catch(_){ data={}; }
  if(res.statusCode<200||res.statusCode>=300)
    throw Exception(data is Map&&data['error']!=null
      ? '${data['error']}' : 'Upload failed (${res.statusCode}).');
  final mediaKey='${(data as Map)['key'] ?? ''}';
  if(mediaKey.isEmpty) throw Exception('Upload failed.');
  final kind=m.kind=='image'?'image':m.kind=='audio'?'audio'
    :m.kind=='video'?'video':'file';
  return mediaPayload(kind:kind,mediaKey:mediaKey,iv:enc.iv,mime:m.mime,
    duration:m.duration,name:kind=='file'?m.name:null);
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
      final res=await http.get(Uri.parse(url),
        headers:ApiClient.instance.mediaHeadersFor(url))
        .timeout(const Duration(seconds:30));
      if(res.statusCode!=200) return null;
      final seen=<String>{};
      for(final secret in secretCandidates){
        if(secret.isEmpty||!seen.add(base64Encode(secret))) continue;
        try{
          return await KeyService.instance
            .decryptMediaBytes(SecretKey(secret),res.bodyBytes,p.iv);
        }catch(_){}
      }
      return null;
    }catch(_){ return null; }
  }();
  if(_mediaBytesCache.length>80) _mediaBytesCache.remove(_mediaBytesCache.keys.first);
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
      final url=stickerUrl(p.stickerId);
      content=Image.network(url,
        headers:ApiClient.instance.mediaHeadersFor(url),
        width:132,height:132,fit:BoxFit.contain,
        errorBuilder:(_,__,___)=>const SizedBox(width:132,height:132,
          child:Icon(ExpoIcons.emoji_emotions_outlined,size:44)));
      break;
    case 'image':
      content=_EncryptedImage(payload:p,decryptor:decryptor,own:own);
      break;
    case 'audio':
      content=_EncryptedVoice(payload:p,decryptor:decryptor,own:own);
      break;
    case 'video':
      content=_EncryptedVideo(payload:p,decryptor:decryptor,own:own);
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
    default:
      content=SelectableText(p.text,
        style:TextStyle(color:fg,fontSize:14,height:1.35,
          fontWeight:FontWeight.w600));
  }
  // Legacy media renders its own caption; never show it twice.
  if(p.kind=='legacy-media') return content;
  if(p.replyText.isEmpty&&p.caption.isEmpty) return content;
  return Column(crossAxisAlignment:CrossAxisAlignment.start,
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
Widget _legacyMediaBubble(BuildContext c,ChatPayload p,bool own){
  final fg=own?Colors.white:MsColors.black;
  final url=ApiClient.instance.mediaUrl(p.legacyUrl);
  if(p.legacyKind=='image'&&url.isNotEmpty){
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      InkWell(onTap:()=>showMsImageViewer(c,url),
        borderRadius:BorderRadius.circular(12),
        child:ClipRRect(borderRadius:BorderRadius.circular(12),
          child:Image.network(url,headers:ApiClient.instance.mediaHeadersFor(url),width:232,height:190,fit:BoxFit.cover,
            errorBuilder:(_,__,___)=>const SizedBox(width:232,height:190,
              child:Icon(ExpoIcons.broken_image_outlined,size:34))))),
      if(p.caption.isNotEmpty) Padding(
        padding:const EdgeInsets.fromLTRB(5,7,5,2),
        child:Text(p.caption,style:TextStyle(
          color:fg,fontSize:14,height:1.35,fontWeight:FontWeight.w600))),
    ]);
  }
  if(p.legacyKind=='audio'&&url.isNotEmpty) return VoiceBubble(url:url,own:own);
  return ListTile(contentPadding:EdgeInsets.zero,dense:true,
    leading:Icon(p.legacyKind=='video'?ExpoIcons.play_circle_outline:ExpoIcons.insert_drive_file_outlined,
      color:fg,size:28),
    title:Text(p.legacyKind=='video'?'Video':'File',style:TextStyle(color:fg)),
    subtitle:Text(p.legacyKind=='video'?'Video - tap to play':'File - tap to open',
      style:TextStyle(color:own?Colors.white60:MsColors.muted)),
    onTap:()=>launchUrl(Uri.parse(url),mode:LaunchMode.externalApplication));
}
class _EncryptedImage extends StatelessWidget {
  final ChatPayload payload; final ChatMediaDecryptor? decryptor; final bool own;
  const _EncryptedImage({required this.payload,required this.decryptor,required this.own});
  @override Widget build(BuildContext c)=>FutureBuilder<List<int>?>(
    future:decryptor==null?Future.value(null):decryptor!(payload),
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
          child:InteractiveViewer(child:Image.memory(Uint8List.fromList(data),fit:BoxFit.contain)))),
        borderRadius:BorderRadius.circular(12),
        child:ClipRRect(borderRadius:BorderRadius.circular(12),
          child:Image.memory(Uint8List.fromList(data),width:232,height:190,fit:BoxFit.cover,
            errorBuilder:(_,__,___)=>const SizedBox(width:232,height:190,
              child:Icon(ExpoIcons.broken_image_outlined,size:34)))));
    });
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
class _EncryptedVideo extends StatefulWidget {
  final ChatPayload payload; final ChatMediaDecryptor? decryptor; final bool own;
  const _EncryptedVideo({required this.payload,required this.decryptor,required this.own});
  @override State<_EncryptedVideo> createState()=>_EncryptedVideoState();
}
class _EncryptedVideoState extends State<_EncryptedVideo> {
  VideoPlayerController? controller; bool failed=false;
  @override void initState(){ super.initState(); _resolve(); }
  Future<void> _resolve() async {
    final bytes=widget.decryptor==null?null:await widget.decryptor!(widget.payload);
    if(bytes==null){ if(mounted) setState(()=>failed=true); return; }
    final f=await _writeTempMedia(widget.payload,bytes,'mp4');
    final ctl=VideoPlayerController.file(f);
    try{
      await ctl.initialize();
      if(!mounted){ await ctl.dispose(); return; }
      setState(()=>controller=ctl);
    }catch(_){ await ctl.dispose(); if(mounted) setState(()=>failed=true); }
  }
  @override void dispose(){ controller?.dispose(); super.dispose(); }
  @override Widget build(BuildContext c){
    final ctl=controller;
    if(ctl==null)
      return SizedBox(width:232,height:160,child:Center(child:Icon(
        failed?ExpoIcons.broken_image_outlined:ExpoIcons.play_circle_outline,
        size:38,color:widget.own?Colors.white60:MsColors.muted)));
    final size=ctl.value.size;
    final ratio=size.height==0?16/9:size.width/size.height;
    return InkWell(
      onTap:()=>setState(()=>ctl.value.isPlaying?ctl.pause():ctl.play()),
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
            final id=ids[i]; final url=stickerUrl(id);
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
                  child:Image.network(url,
                    headers:ApiClient.instance.mediaHeadersFor(url),
                    fit:BoxFit.contain,
                    errorBuilder:(_,__,___)=>const Icon(
                      ExpoIcons.emoji_emotions_outlined,size:26))),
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
      await recorder.start(const RecordConfig(encoder:AudioEncoder.aacLc,
        bitRate:64000,sampleRate:44100),path:path);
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

/// In-app voice-note player inside the encrypted bubble. Plays a
/// decrypted temp file, or a legacy media URL with cookie headers.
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
        final headers=ApiClient.instance.mediaHeadersFor(widget.url);
        if(headers==null){ await player.play(UrlSource(widget.url)); }
        else {
          final res=await http.get(Uri.parse(widget.url),headers:headers)
            .timeout(const Duration(seconds:30));
          if(res.statusCode!=200) throw Exception('voice ${res.statusCode}');
          final dir=await getTemporaryDirectory();
          final f=File('${dir.path}/voice_${widget.url.hashCode}.m4a');
          await f.writeAsBytes(res.bodyBytes);
          await player.play(DeviceFileSource(f.path));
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

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});
  @override State<ChatsScreen> createState()=>_ChatsScreenState();
}
class _ChatsScreenState extends State<ChatsScreen> {
  List<dynamic> dm=[]; List<dynamic> groups=[];
  bool loading=false; String? error; String query='';
  StreamSubscription<Map<String,dynamic>>? _pushSub;
  @override void initState(){super.initState();_init();}
  @override void dispose(){_pushSub?.cancel();super.dispose();}
  Future<void> _init() async {
    final cached=await LocalCache.get('chats_${ApiClient.instance.myId}');
    if(cached is Map && mounted) setState((){
      dm=(cached['dm'] as List?)??[]; groups=(cached['groups'] as List?)??[];});
    _pushSub=PushCalls.events.stream.listen((_)=>load(silent:true));
    await load(silent:true);
  }
  Future<void> load({bool silent=false}) async {
    try{ final r=await ApiClient.instance.getJson('/api/chats/list');
      dm=((r as Map)['dm'] as List?)??[]; groups=(r['groups'] as List?)??[];
      await LocalCache.put('chats_${ApiClient.instance.myId}',
        {'dm':dm,'groups':groups});
      error=null;
    }catch(e){ if(dm.isEmpty&&groups.isEmpty) error='$e'; }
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
  Widget chatRow(Map<String,dynamic> m,{required bool group})=>InkWell(
    onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>group
      ? GroupScreen(groupId:'${m['id']}',name:'${m['name']}')
      : DmScreen(userId:'${m['id']}',name:'${m['name']}',
          publicKey:m['publicKey'] as String?,
          avatar:'${m['avatar'] ?? ''}',online:m['online']==true,
          verified:hasVerifiedBadge(m),pinkBadge:isPinkBadge('${m['name']}')))),
    onLongPress:group?null:()=>showActionSheet(context,[
      (ExpoIcons.copy,'Copy name',()=>copyText(context,'${m['name']}')),
      (ExpoIcons.block,'Block',() async {
        try{await ApiClient.instance.postJson('/api/block/${m['id']}');
          if(context.mounted) snack(context,'Blocked'); load();
        }catch(e){if(context.mounted) snack(context,'$e');}}),
      (ExpoIcons.flag_outlined,'Report',() async {
        try{await ApiClient.instance.postJson('/api/report-user/${m['id']}',
          {'reason':'Reported from mobile app'});
          if(context.mounted) snack(context,'Reported. Thank you.');
        }catch(e){if(context.mounted) snack(context,'$e');}}),
    ]),
    child:Builder(builder:(rowContext){
      final unread=((m['unread'] ?? m['unreadCount'] ?? 0) as num).toInt();
      final preview='${m['lastMessage'] ?? m['preview'] ?? m['lastText'] ?? (group?'${m['memberCount'] ?? ''} members':'${m['school'] ?? ''}')}';
      final dark=Theme.of(rowContext).brightness==Brightness.dark;
      return Padding(padding:const EdgeInsets.symmetric(vertical:7),
      child:Row(children:[
        if(group && '${m['avatar'] ?? m['icon'] ?? ''}'.isEmpty)
          Container(width:48,height:48,
            decoration:BoxDecoration(shape:BoxShape.circle,
              border:Border.all(color:MsColors.line,width:1.5),
              boxShadow:dark?const[]:const[BoxShadow(color:Color(0x14000000),blurRadius:10,offset:Offset(0,4))]),
            child:ClipOval(child:Image.asset('assets/icon/icon-512.png',fit:BoxFit.cover)))
        else MsAvatar(name:'${m['name']}',
          imageUrl:'${m['avatar'] ?? m['icon'] ?? ''}',
          radius:24,online:!group && m['online']==true),
        const SizedBox(width:11),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          VerifiedName(name:'${m['name']}',size:15,
            badge:hasVerifiedBadge(m),pink:isPinkBadge('${m['name']}')),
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
        ...rows(dm.where(match),false),
        if(groups.where(match).isNotEmpty) ...[
          const Padding(padding:EdgeInsets.fromLTRB(2,14,0,2),
            child:Text('Groups',style:TextStyle(fontSize:15.5,fontWeight:FontWeight.w900,letterSpacing:-0.2))),
          ...rows(groups.where(match),true),
        ],
      ])));
  }
}

/// Real encrypted DM: ECDH P-256 + AES-GCM compatible with PWA.
/// Keys restored additively at login; undecryptable bubbles show
/// restoring state and request peer-assisted recovery.
class DmScreen extends StatefulWidget {
  final String userId; final String name; final String? publicKey;
  final String? avatar; final bool online; final String? initialText;
  final bool verified; final bool pinkBadge;
  const DmScreen({super.key,required this.userId,required this.name,this.publicKey,this.avatar,this.online=false,this.initialText,this.verified=false,this.pinkBadge=false});
  @override State<DmScreen> createState()=>_DmScreenState();
}
class _DmScreenState extends State<DmScreen> {
  List<Map<String,dynamic>> messages=[]; bool loading=false; String? error;
  final ctl=TextEditingController(); bool sending=false; String? peerPub; bool peerTyping=false; bool peerOnline=false;
  StreamSubscription<Map<String,dynamic>>? _pushSub; Timer? _syncTimer;
  int _lastTypingPing=0; bool _syncing=false;
  final Map<String,List<int>> _msgSecrets={};
  List<int>? _peerSecret;
  int _lastRecoveryAt=0; String _lastRecoverySet=''; int _lastPendingHelpAt=0;
  String get _cacheKey=>'dm_${ApiClient.instance.myId}_${widget.userId}';
  String get _typingContext=>'dm:${([ApiClient.instance.myId,widget.userId]..sort()).join(':')}';
  @override void initState(){super.initState();peerPub=widget.publicKey;peerOnline=widget.online;if(widget.initialText!=null)ctl.text=widget.initialText!;_init();}
  @override void dispose(){_pushSub?.cancel();_syncTimer?.cancel();ctl.dispose();super.dispose();}
  Future<void> _init() async {
    // Cache-first: cached conversation paints immediately, no spinner.
    final cached=await LocalCache.get(_cacheKey);
    if(cached is List && mounted) setState(()=>messages=
      cached.map((e)=>Map<String,dynamic>.from(e as Map)).toList());
    _pushSub=PushCalls.events.stream.listen((_)=>load(silent:true));
    // Foreground-only silent sync so typing/replies enter without
    // refresh; FCM wakes it instantly, nothing polls in background.
    _syncTimer=Timer.periodic(const Duration(seconds:4),(_) {
      if(mounted) load(silent:true);
    });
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
      await KeyService.instance.ensureLocal();
      if(peerPub==null){
        try{ final f=await ApiClient.instance.getJson('/api/friends') as Map;
          for(final list in [f['friends'],f['incoming'],f['outgoing'],f['suggested']]){
            for(final e in ((list as List?)??[])){
              if('${(e as Map)['id']}'==widget.userId) peerPub=e['publicKey'] as String?;
            }
          }
        }catch(_){}
      }
      final r=await ApiClient.instance.getJson('/api/messages/${widget.userId}') as Map;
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
        m['plain']=known['${m['id']}']??plainCache['dm:${m['id']}'];
        out.add(m);
        if(m['plain']==null) todo.add(m);
      }
      messages=out;
      if(mounted) setState(()=>loading=false);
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
        await Future<void>.delayed(Duration.zero);
      }
      await PlainCache.flush();
      await LocalCache.put(_cacheKey,out);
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
      // once a minute per open chat, not on every 4s sync.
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
      try{ await ApiClient.instance.postJson('/api/read',
        {'context':'dm:${ApiClient.instance.myId}:${widget.userId}'}); }catch(_){}
    }catch(e){ if(messages.isEmpty) error='$e'; }
    _syncing=false;
    if(mounted) setState(()=>loading=false);
  }
  Future<void> send() async {
    final text=ctl.text.trim(); if(text.isEmpty||sending) return;
    if(peerPub==null){ snack(context,'This student has not opened encrypted chat yet. Ask them to open MiddleSchools once.'); return; }
    setState(()=>sending=true);
    try{
      final key=await KeyService.instance.sharedWith(peerPub!);
      final enc=await KeyService.instance.encryptText(key,textPayload(text));
      final body={'to':widget.userId,'ciphertext':enc['ciphertext'],'iv':enc['iv'],
        'senderPublicKey':KeyService.instance.pubJson,'recipientPublicKey':peerPub};
      try{ await ApiClient.instance.postJson('/api/messages',body); }
      catch(e){ await Outbox.enqueue('/api/messages',body);
        if(mounted) snack(context,'Offline. Message queued and will send when connection returns.'); }
      ctl.clear(); await load();
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>sending=false);
  }
  Future<void> sendSticker(String sticker) async {
    if(peerPub==null){ snack(context,'This student has not opened encrypted chat yet.'); return; }
    try{
      final key=await KeyService.instance.sharedWith(peerPub!);
      final enc=await KeyService.instance.encryptText(key,stickerPayload(sticker));
      await ApiClient.instance.postJson('/api/messages',{'to':widget.userId,
        'ciphertext':enc['ciphertext'],'iv':enc['iv'],
        'senderPublicKey':KeyService.instance.pubJson,'recipientPublicKey':peerPub});
      await load(silent:true);
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> sendMedia() async {
    final m=await pickChatMedia(context); if(m==null) return;
    await sendPicked(m);
  }
  Future<void> sendPicked(PickedMedia m) async {
    if(sending) return;
    if(peerPub==null){ if(mounted) snack(context,'This student has not opened encrypted chat yet.'); return; }
    setState(()=>sending=true);
    try{
      final key=await KeyService.instance.sharedWith(peerPub!);
      final payload=await uploadEncryptedChatMedia(key,m);
      final enc=await KeyService.instance.encryptText(key,payload);
      await ApiClient.instance.postJson('/api/messages',{'to':widget.userId,
        'ciphertext':enc['ciphertext'],'iv':enc['iv'],
        'senderPublicKey':KeyService.instance.pubJson,'recipientPublicKey':peerPub});
      await load();
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>sending=false);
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
    if(messages.isEmpty) return 'Today';
    final t=messages.last['createdAt'];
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
              onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>CallScreen(
                peerName:widget.name,peerId:widget.userId,kind:'voice')))),
            const SizedBox(width:4),
            IconButton(icon:const Icon(ExpoIcons.videocam_outlined,size:21),
              visualDensity:VisualDensity.compact,
              constraints:const BoxConstraints(minWidth:36,minHeight:36),
              padding:EdgeInsets.zero,
              onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>CallScreen(
                peerName:widget.name,peerId:widget.userId,kind:'video')))),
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
      Expanded(child: messages.isEmpty
        ? Center(child:Padding(padding:const EdgeInsets.all(22),
            child:Text(error==null?'No messages yet. Say hello.'
              :'Messages will appear here when connection returns.',
              textAlign:TextAlign.center,
              style:const TextStyle(color:MsColors.muted,fontWeight:FontWeight.w600))))
        : RefreshIndicator(onRefresh:load,child:ListView(
            padding:const EdgeInsets.fromLTRB(12,10,12,6),children:[
            for(final m in messages) Builder(builder:(_){
              final own=m['fromMe']==true;
              final plain=m['plain'] as String?;
              final payloadKind=plain==null?'':parseChatPayload(plain).kind;
              final tight=payloadKind=='image'||payloadKind=='video'||
                payloadKind=='sticker'||payloadKind=='legacy-media';
              final read='${m['status'] ?? ''}'.toLowerCase().contains('read')||
                '${m['status'] ?? ''}'.toLowerCase().contains('seen')||m['read']==true;
              return Align(alignment:own?Alignment.centerRight:Alignment.centerLeft,
                child:GestureDetector(
                  onLongPress:plain==null?null:()=>showActionSheet(c,[
                    (ExpoIcons.copy,'Copy text',()=>copyText(c,payloadPreview(plain))),
                    (ExpoIcons.select_all,'Select text',() async {}),
                  ]),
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
                    child:plain==null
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
            }),
            if(peerTyping) Align(alignment:Alignment.centerLeft,child:Column(
              crossAxisAlignment:CrossAxisAlignment.start,children:[
                Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),
                  decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(14)),
                  child:const Text('...',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:2,color:MsColors.black))),
                const SizedBox(height:4),
                Text('$first is typing...',style:const TextStyle(color:MsColors.muted,fontSize:12)),
              ])),
          ]))),
      chatComposer(c,ctl,'Message $first...',send,sendMedia,sendPicked,sending:sending,onSticker:sendSticker,onChanged:_pingTyping),
    ]));
  }
}

/// Real encrypted group: AES-GCM group key wrapped per member with
/// ECDH. Missing wrap requests recovery; members with key fill wraps.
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
  String get _cacheKey=>'group_${ApiClient.instance.myId}_${widget.groupId}';
  @override void initState(){super.initState();_init();}
  @override void dispose(){_pushSub?.cancel();_syncTimer?.cancel();ctl.dispose();super.dispose();}
  Future<void> _init() async {
    final cached=await LocalCache.get(_cacheKey);
    if(cached is List && mounted) setState(()=>messages=
      cached.map((e)=>Map<String,dynamic>.from(e as Map)).toList());
    _pushSub=PushCalls.events.stream.listen((_)=>load(silent:true));
    _syncTimer=Timer.periodic(const Duration(seconds:4),(_) {
      if(mounted) load(silent:true);
    });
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
    // First member with no key anywhere creates group key and wraps
    // for members with public keys. Existing wraps never overwritten
    // by server rule; recovery wraps are additive.
    if(candidates.isEmpty){
      final members=((g['members'] as List?)??[]);
      final anyWrap=members.any((e)=>(e as Map)['hasWrap']==true);
      if(!anyWrap){
        final raw=randBytes(32); candidates.add(raw);
        await ks.saveGroupKey(widget.groupId,raw);
        for(final e in members){
          final m=Map<String,dynamic>.from(e as Map);
          if(m['publicKey']==null) continue;
          try{
            final shared=await ks.sharedWith('${m['publicKey']}');
            final enc=await ks.encryptBytes(shared,raw);
            await ApiClient.instance.postJson('/api/groups/${widget.groupId}/wrap',
              {'userId':m['id'],'wrappedKey':enc['wrappedKey'],'iv':enc['iv'],
               'wrapperPublicKey':ks.pubJson});
          }catch(_){}
        }
      } else {
        try{ await ApiClient.instance.postJson(
          '/api/groups/${widget.groupId}/wrap/request'); }catch(_){}
        note='Group key restoring. A member opening the group will restore your access in a moment.';
        return null;
      }
    }
    // Every generation stays available for decrypting older
    // messages and media; sending uses the first candidate, as
    // before. Keys are additive, never dropped.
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
      Map<String,dynamic>? g;
      final gr=await ApiClient.instance.getJson('/api/groups') as Map;
      for(final e in ((gr['groups'] as List?)??[])){
        if('${(e as Map)['id']}'==widget.groupId) g=Map<String,dynamic>.from(e);
      }
      if(g!=null) groupKey=await resolveKey(g);
      final r=await ApiClient.instance.getJson('/api/groups/${widget.groupId}/messages') as Map;
      // Paint cache first, decrypt only new messages in
      // Future.wait chunks, trying every group key generation.
      final plainCache=await PlainCache.load();
      final known=<String,String>{for(final m in messages)
        if(m['plain'] is String) '${m['id']}':m['plain'] as String};
      final out=<Map<String,dynamic>>[]; final todo=<Map<String,dynamic>>[];
      for(final e in ((r['messages'] as List?)??[])){
        final m=Map<String,dynamic>.from(e as Map);
        m['plain']=known['${m['id']}']??plainCache['group:${m['id']}'];
        out.add(m);
        if(m['plain']==null&&_groupSecrets.isNotEmpty) todo.add(m);
      }
      messages=out;
      if(mounted) setState(()=>loading=false);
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
        await Future<void>.delayed(Duration.zero);
      }
      await PlainCache.flush();
      final typing=r['typing'];
      typingNames=typing is List?typing.map((e)=>'$e').toList():[];
      await LocalCache.put(_cacheKey,out);
      try{ await ApiClient.instance.postJson('/api/read',{'context':'group:${widget.groupId}'}); }catch(_){}
    }catch(e){ if(messages.isEmpty) error='$e'; }
    _syncing=false;
    if(mounted) setState(()=>loading=false);
  }
  Future<void> sendSticker(String sticker) async {
    if(groupKey==null){ snack(context,note??'Group key restoring in a moment.'); return; }
    try{
      final enc=await KeyService.instance.encryptText(groupKey!,stickerPayload(sticker));
      await ApiClient.instance.postJson('/api/groups/${widget.groupId}/messages',
        {'ciphertext':enc['ciphertext'],'iv':enc['iv']});
      await load(silent:true);
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> send() async {
    final text=ctl.text.trim(); if(text.isEmpty) return;
    if(groupKey==null){ snack(context,note??'Group key restoring in a moment.'); return; }
    try{
      final enc=await KeyService.instance.encryptText(groupKey!,textPayload(text));
      final body={'ciphertext':enc['ciphertext'],'iv':enc['iv']};
      try{ await ApiClient.instance.postJson('/api/groups/${widget.groupId}/messages',body); }
      catch(e){ await Outbox.enqueue('/api/groups/${widget.groupId}/messages',body);
        if(mounted) snack(context,'Offline. Message queued.'); }
      ctl.clear(); await load();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> sendMedia() async {
    final m=await pickChatMedia(context); if(m==null) return;
    await sendPicked(m);
  }
  Future<void> sendPicked(PickedMedia m) async {
    if(groupKey==null){ if(mounted) snack(context,note??'Group key restoring in a moment.'); return; }
    try{
      final payload=await uploadEncryptedChatMedia(groupKey!,m);
      final enc=await KeyService.instance.encryptText(groupKey!,payload);
      await ApiClient.instance.postJson('/api/groups/${widget.groupId}/messages',
        {'ciphertext':enc['ciphertext'],'iv':enc['iv']});
      await load();
    }catch(e){ if(mounted) snack(context,'$e'); }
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
              visualDensity:VisualDensity.compact,
              constraints:const BoxConstraints(minWidth:36,minHeight:36),
              padding:EdgeInsets.zero,
              onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>CallScreen(
                peerName:widget.name,groupId:widget.groupId,kind:'voice')))),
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
        : RefreshIndicator(onRefresh:load,child:ListView(
            padding:const EdgeInsets.fromLTRB(12,10,12,6),children:[
            for(final m in messages) Builder(builder:(_){
              final own=m['fromMe']==true; final plain=m['plain'] as String?;
              return Align(alignment:own?Alignment.centerRight:Alignment.centerLeft,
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
                          'avatar':m['senderAvatar'] ?? m['avatar']}),
                        child:VerifiedName(name:'${m['senderName']}',size:12.5,
                          badge:hasVerifiedBadge({...m,'name':'${m['senderName']}'}),
                          pink:isPinkBadge('${m['senderName']}'))),
                      const SizedBox(height:3)],
                    if(plain==null) Row(mainAxisSize:MainAxisSize.min,children:[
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
                  ])));
            })]))),
      if(typingNames.isNotEmpty) Align(alignment:Alignment.centerLeft,
        child:Padding(padding:const EdgeInsets.fromLTRB(14,2,14,4),
          child:Text('${typingNames.first.split(' ').first} is typing...',
            style:const TextStyle(color:MsColors.muted,fontSize:12,
              fontWeight:FontWeight.w700)))),
      chatComposer(c,ctl,'Message group...',send,sendMedia,sendPicked,onSticker:sendSticker,onChanged:_pingTyping),
    ]));
}
List<int> base64DecodeSafe(String s){ try{ return base64Decode(s); }catch(_){ return []; } }

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});
  @override State<AssistantScreen> createState()=>_AssistantScreenState();
}
class _AssistantScreenState extends State<AssistantScreen> {
  final ctl=TextEditingController();
  final msgs=<Map<String,dynamic>>[];
  bool busy=false; PickedMedia? pending;
  // Persistent on-device Assistant history for this student only.
  // Server still wipes its copy within 24 hours; local cache stays
  // on the phone until the student clears app data. No cross-student
  // memory: cache key is scoped to the signed-in user id.
  String get cacheKey=>'assistant_cache_${ApiClient.instance.myId}';
  @override void initState(){super.initState();restoreCache();}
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
      if(mounted) setState(()=>msgs.addAll(restored));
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
        await saveCache();
        await askAssistant(caption);
      } else {
        final up=await ApiClient.instance.uploadMedia(
          picked.path,'assistant',picked.mime);
        final marker=mediaMarker(up,picked,caption:caption);
        setState(()=>msgs.add({'text':marker,'own':true,
          'at':DateTime.now().millisecondsSinceEpoch}));
        await saveCache();
        final url=ApiClient.instance.mediaUrl(up['url'] ?? up['key']);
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
          : ListView(padding:const EdgeInsets.fromLTRB(14,10,14,6),children:[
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
