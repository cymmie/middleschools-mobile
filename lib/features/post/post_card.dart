import 'package:flutter/material.dart';
import '../../host/expo_icons.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../menu/menu_screens.dart';
import 'package:video_player/video_player.dart';

/// Real post card backed by /api/posts data and actions:
/// like, comments, save, share (copy), report, edit and delete own.
///
/// Premium approved layout (ui-approved/home, post, school, class):
/// white card, 20px radius, layered soft shadow, 14px inner gutter,
/// avatar + bold name + badge, muted school/class line, body,
/// image rounded 16, then the action row. Home/Post use icon +
/// count with a bookmark on the right; School/Class use the divided
/// Like / Comment / Share labelled row from their approved screens.
class PostCard extends StatefulWidget {
  final Map<String,dynamic> post;
  final VoidCallback? onChanged;
  /// 'home' (default), 'school' or 'class' - picks the approved
  /// meta line and action row for that surface.
  final String scope;
  const PostCard({super.key, required this.post, this.onChanged,
    this.scope='home'});
  @override State<PostCard> createState()=>_PostCardState();
}
class _PostCardState extends State<PostCard> {
  late Map<String,dynamic> p;
  bool busy=false; bool saved=false;
  @override void initState(){super.initState();p=Map.of(widget.post);}
  @override void didUpdateWidget(covariant PostCard old){
    super.didUpdateWidget(old);
    if('${old.post['id']}'!='${widget.post['id']}') p=Map.of(widget.post);
  }
  String get id=>'${p['id'] ?? ''}';
  Map<String,dynamic> get author {
    final a=p['author'];
    if (a is Map) return Map<String,dynamic>.from(a);
    return {'id':p['uid'],'name':p['name'],'school':p['school'],'class_level':p['class_level'],'avatar':p['avatar']};
  }
  bool get own => '${author['id'] ?? ''}' == ApiClient.instance.myId;
  Future<void> act(Future<dynamic> Function() fn, [String? ok]) async {
    if (busy) return; setState(()=>busy=true);
    try { await fn(); if (ok!=null && mounted) snack(context,ok); widget.onChanged?.call(); }
    catch(e){ if(mounted) snack(context,'$e'); }
    finally { if(mounted) setState(()=>busy=false); }
  }
  Future<void> like() async {
    // Feed counts the reactions table and liked state comes from
    // myReaction. The old /like endpoint counts a separate likes
    // table, so tapping reset the visible count to 1. Use /react
    // exactly like the PWA heart.
    final r=await ApiClient.instance.postJson('/api/posts/$id/react',
      {'reaction':'love'}) as Map;
    setState((){ p['likes']=r['likes']; p['like_count']=r['likes'];
      p['myReaction']=r['myReaction']; p['my_reaction']=r['myReaction'];
      p['liked']=r['myReaction']!=null; });
  }
  Future<void> save() async {
    await ApiClient.instance.postJson('/api/save/$id');
    if(mounted) setState(()=>saved=true);
  }
  void openComments()=>Navigator.push(context,MaterialPageRoute(
    builder:(_)=>CommentsScreen(postId:id,post:p)));
  Future<void> edit() async {
    final ctl=TextEditingController(text:'${p['text'] ?? ''}');
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Edit post'),
      content:TextField(controller:ctl,maxLines:5,decoration:const InputDecoration(hintText:'Write something')),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Save'))]));
    if (ok==true && ctl.text.trim().isNotEmpty) {
      await act(()=>ApiClient.instance.patchJson('/api/posts/$id',{'text':ctl.text.trim()}),'Post updated');
      setState(()=>p['text']=ctl.text.trim());
    }
  }
  void longPress() {
    final text='${p['text'] ?? ''}';
    showActionSheet(context,[
      (ExpoIcons.copy,'Copy text',()=>copyText(context,text)),
      (ExpoIcons.bookmark_outline,'Save',()=>act(save,'Saved')),
      (ExpoIcons.share_outlined,'Copy share link',()=>copyText(context,'${ApiClient.base}/p/$id')),
      (ExpoIcons.workspace_premium_outlined,'MiddleSchools Premium',() async {
        await Navigator.push(context,MaterialPageRoute(
          builder:(_)=>const PremiumScreen()));
      }),
      if (own) (ExpoIcons.campaign_outlined,'Promote post',() async {
        await Navigator.push(context,MaterialPageRoute(
          builder:(_)=>PromoteScreen(postId:id)));
      }),
      if (own) (ExpoIcons.edit,'Edit post',edit),
      if (own) (ExpoIcons.delete_forever_outlined,'Delete post',() async {
        await act(()=>ApiClient.instance.deleteJson('/api/posts/$id'),'Post deleted');
      }),
      if (!own) (ExpoIcons.flag_outlined,'Report',()=>act(()=>ApiClient.instance.postJson('/api/posts/$id/report',{'reason':'Reported from mobile app'}),'Reported. Thank you.')),
    ]);
  }

  /// Approved meta lines: Home "Saki Secondary School - 2h",
  /// School "Event - 2h ago", Class "2h ago - Group Project".
  String metaLine(Map<String,dynamic> a){
    final rawAgo=timeAgo(p['created_at'] ?? p['createdAt']);
    final ago=rawAgo=='now' ? 'now' : rawAgo;
    final agoLong=ago.isEmpty||ago=='now' ? ago : '$ago ago';
    final type='${p['type'] ?? ''}'.trim();
    final school='${a['school'] ?? ''}'.trim();
    final klass='${a['class_level'] ?? a['classLevel'] ?? ''}'.trim();
    List<String> parts;
    if (widget.scope=='school' && type.isNotEmpty) {
      parts=[type, if(agoLong.isNotEmpty) agoLong];
    } else if (widget.scope=='class' && type.isNotEmpty) {
      parts=[if(agoLong.isNotEmpty) agoLong, type];
    } else {
      parts=[if(school.isNotEmpty) school else if(klass.isNotEmpty) klass,
        if(ago.isNotEmpty) ago];
    }
    return parts.where((e)=>e.isNotEmpty && e!='null').join(' \u2022 ');
  }

  /// Body text with #hashtags and @mentions picked out bold,
  /// like the approved post screen.
  Widget bodyText(BuildContext c,String text){
    final dark=Theme.of(c).brightness==Brightness.dark;
    final base=TextStyle(fontSize:13.5,height:1.38,fontWeight:FontWeight.w600,
      color:dark?Colors.white:const Color(0xFF262626));
    final spans=<TextSpan>[];
    final re=RegExp(r'([#@][\w.]+)');
    var last=0;
    for(final m in re.allMatches(text)){
      if(m.start>last) spans.add(TextSpan(text:text.substring(last,m.start)));
      spans.add(TextSpan(text:m.group(0),
        style:const TextStyle(fontWeight:FontWeight.w900)));
      last=m.end;
    }
    if(last<text.length) spans.add(TextSpan(text:text.substring(last)));
    return SelectableText.rich(TextSpan(style:base,children:spans));
  }

  Widget countAction({required Widget icon,required String count,
      required VoidCallback? onTap})=>InkWell(
    onTap:onTap,borderRadius:BorderRadius.circular(10),
    child:Padding(padding:const EdgeInsets.symmetric(horizontal:4,vertical:5),
      child:Row(mainAxisSize:MainAxisSize.min,children:[
        icon,const SizedBox(width:5),
        Text(count,style:const TextStyle(fontSize:12.5,
          fontWeight:FontWeight.w800)),
      ])));

  /// Approved curved share arrow.
  // Approved share glyph: Expo arrow-redo-outline, no flip trick.
  Widget shareIcon(Color color,[double size=20])=>
    Icon(ExpoIcons.share_outlined,size:size,color:color);

  Widget labelledAction({required Widget icon,required String label,
      String? count,required VoidCallback? onTap})=>Expanded(child:InkWell(
    onTap:onTap,
    child:Padding(padding:const EdgeInsets.symmetric(vertical:8),
      child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
        icon,const SizedBox(width:6),
        Text(label,style:const TextStyle(fontSize:12.5,
          fontWeight:FontWeight.w800)),
        if(count!=null) ...[const SizedBox(width:6),
          Text(count,style:const TextStyle(fontSize:12,
            fontWeight:FontWeight.w600,color:MsColors.muted))],
      ]))));

  @override Widget build(BuildContext c){
    final a=author;
    final name='${a['name'] ?? 'Student'}';
    final meta=metaLine(a);
    final image=ApiClient.instance.mediaUrl(p['image'] ?? (p['image_key']!=null?'/media/${p['image_key']}':null));
    final liked=p['liked']==true||p['myReaction']!=null||p['my_reaction']!=null;
    final dark=Theme.of(c).brightness==Brightness.dark;
    final ink=dark?Colors.white:MsColors.black;
    final likes='${p['like_count'] ?? p['likes'] ?? 0}';
    final comments='${p['comment_count'] ?? p['comments'] ?? 0}';
    final shares='${p['share_count'] ?? p['shares'] ?? 0}';
    final scoped=widget.scope=='school' || widget.scope=='class';
    return Container(decoration:msCardDecoration(c),
      child:Material(color:Colors.transparent,
        borderRadius:BorderRadius.circular(20),clipBehavior:Clip.antiAlias,
        child:InkWell(onLongPress:longPress,onTap:openComments,
          child:Padding(padding:EdgeInsets.fromLTRB(14,11,14,scoped?2:4),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[
                MsAvatar(name:name,imageUrl:'${a['avatar'] ?? ''}',radius:18),
                const SizedBox(width:9),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  VerifiedName(name:name,size:14.5,
                    badge:hasVerifiedBadge({...a,'name':name}),
                    pink:isPinkBadge(name)),
                  if(meta.isNotEmpty) Padding(padding:const EdgeInsets.only(top:1),
                    child:Text(meta,maxLines:1,overflow:TextOverflow.ellipsis,
                      style:const TextStyle(color:MsColors.muted,fontSize:11.5,
                        fontWeight:FontWeight.w600))),
                ])),
                IconButton(icon:const Icon(ExpoIcons.more_horiz,size:20,
                    color:MsColors.muted),
                  visualDensity:VisualDensity.compact,
                  constraints:const BoxConstraints(minWidth:30,minHeight:30),
                  padding:EdgeInsets.zero,onPressed:longPress),
              ]),
              if ('${p['text'] ?? ''}'.isNotEmpty) ...[const SizedBox(height:8),
                bodyText(c,'${p['text']}')],
              if ('${p['text'] ?? ''}'.startsWith('POLL:')) PollVote(postId:id,text:'${p['text']}'),
              if (image.isNotEmpty) ...[const SizedBox(height:9),
                ClipRRect(borderRadius:BorderRadius.circular(14),
                  child:Stack(children:[
                    AspectRatio(aspectRatio:1.95,child:
                      RegExp(r'\.(mp4|webm|mov)(\?|$)',caseSensitive:false)
                          .hasMatch(image)
                        ? PostVideo(url:image)
                        : InkWell(
                            onTap:()=>showMsImageViewer(c,image,title:'Post picture'),
                            child:Image.network(image,
                              headers:ApiClient.instance.mediaHeadersFor(image),
                              fit:BoxFit.cover,width:double.infinity,
                              loadingBuilder:(_,child,progress)=>progress==null
                                ?child:const Center(child:CircularProgressIndicator(
                                    color:MsColors.black)),
                              errorBuilder:(_,__,___)=>const Center(child:Icon(
                                ExpoIcons.broken_image_outlined,size:34,
                                color:MsColors.muted))))),
                    Positioned.fill(child:IgnorePointer(child:DecoratedBox(
                      decoration:BoxDecoration(
                      borderRadius:BorderRadius.circular(14),
                      border:Border.all(color:dark
                        ?const Color(0xFF2A2A2A):MsColors.line))))),
                  ]))],
              if(!scoped) Row(children:[
                countAction(
                  icon:Icon(liked?ExpoIcons.favorite:ExpoIcons.favorite_border,
                    size:20,color:liked?MsColors.red:ink),
                  count:likes,onTap:busy?null:()=>act(like)),
                const SizedBox(width:12),
                countAction(
                  icon:Icon(ExpoIcons.mode_comment_outlined,size:20,color:ink),
                  count:comments,onTap:openComments),
                const SizedBox(width:12),
                countAction(icon:shareIcon(ink),count:shares,
                  onTap:()=>copyText(c,'${ApiClient.base}/p/$id')),
                const Spacer(),
                IconButton(
                  icon:Icon(saved?ExpoIcons.bookmark:ExpoIcons.bookmark_outline,
                    size:20,color:ink),
                  visualDensity:VisualDensity.compact,
                  constraints:const BoxConstraints(minWidth:30,minHeight:30),
                  padding:EdgeInsets.zero,
                  onPressed:busy?null:()=>act(save,'Saved')),
              ]) else ...[
                const SizedBox(height:9),
                Divider(height:1,thickness:1,
                  color:dark?const Color(0xFF2A2A2A):MsColors.line),
                Row(children:[
                  labelledAction(
                    icon:Icon(liked?ExpoIcons.favorite:ExpoIcons.favorite_border,
                      size:18,color:liked?MsColors.red:ink),
                    label:'Like',count:likes,
                    onTap:busy?null:()=>act(like)),
                  labelledAction(
                    icon:Icon(ExpoIcons.mode_comment_outlined,size:18,color:ink),
                    label:'Comment',count:comments,onTap:openComments),
                  labelledAction(icon:shareIcon(ink,18),label:'Share',
                    onTap:()=>copyText(c,'${ApiClient.base}/p/$id')),
                ]),
              ],
            ])))));
  }
}

class CommentsScreen extends StatefulWidget {
  final String postId; final Map<String,dynamic>? post;
  const CommentsScreen({super.key,required this.postId,this.post});
  @override State<CommentsScreen> createState()=>_CommentsScreenState();
}
class _CommentsScreenState extends State<CommentsScreen> {
  List<dynamic> comments=[]; bool loading=true; String? error;
  final ctl=TextEditingController();
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{
      final r=await ApiClient.instance.getJson('/api/posts/${widget.postId}/comments');
      comments=((r as Map)['comments'] as List?)??[];
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  Future<void> send() async {
    final text=ctl.text.trim(); if(text.isEmpty) return;
    try{
      await ApiClient.instance.postJson('/api/posts/${widget.postId}/comments',{'text':text});
      ctl.clear(); await load();
    }catch(e){if(mounted) snack(context,'$e');}
  }
  Future<void> sendSticker(String sticker) async {
    try{
      await ApiClient.instance.postJson('/api/posts/${widget.postId}/comments',
        {'text':'MS_STICKER:$sticker'});
      await load();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  void emojiSheet(){
    const emojis=['😀','😂','🥰','😍','🤔','👍','👏','🙏','🔥','⭐','❤️','🎉','📚','✏️','🏆','💡'];
    const stickers=['⭐','🏆','🎓','📚','🔥','❤️','👍','🎉','💯','🌟'];
    showModalBottomSheet(context:context,showDragHandle:true,
      builder:(sheet)=>SafeArea(child:Padding(
        padding:const EdgeInsets.fromLTRB(14,2,14,16),
        child:Column(mainAxisSize:MainAxisSize.min,
          crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('Emoji',style:TextStyle(fontSize:15,fontWeight:FontWeight.w900)),
          const SizedBox(height:8),
          Wrap(spacing:6,runSpacing:6,children:[
            for(final e in emojis) InkWell(
              onTap:(){ setState(()=>ctl.text='${ctl.text}$e'); Navigator.pop(sheet); },
              child:Padding(padding:const EdgeInsets.all(6),
                child:Text(e,style:const TextStyle(fontSize:26)))),
          ]),
          const SizedBox(height:14),
          Row(children:[
            const Text('Premium stickers',
              style:TextStyle(fontSize:15,fontWeight:FontWeight.w900)),
            const SizedBox(width:8),
            Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
              decoration:BoxDecoration(color:MsColors.yellow,borderRadius:BorderRadius.circular(10)),
              child:const Text('PREMIUM',style:TextStyle(fontSize:11,fontWeight:FontWeight.w900))),
          ]),
          const SizedBox(height:10),
          if(ApiClient.instance.isPremium)
            Wrap(spacing:8,runSpacing:8,children:[
              for(final st in stickers) InkWell(
                onTap:(){ Navigator.pop(sheet); sendSticker(st); },
                child:Container(width:54,height:54,alignment:Alignment.center,
                  decoration:BoxDecoration(color:const Color(0xFFFFF6D6),
                    borderRadius:BorderRadius.circular(16),
                    border:Border.all(color:MsColors.line)),
                  child:Text(st,style:const TextStyle(fontSize:32)))),
            ])
          else
            FilledButton(
              style:FilledButton.styleFrom(backgroundColor:MsColors.black,
                foregroundColor:MsColors.yellow),
              onPressed:(){ Navigator.pop(sheet);
                Navigator.push(context,MaterialPageRoute(
                  builder:(_)=>const PremiumScreen())); },
              child:const Text('Get Premium for stickers - ₦1,000 / 30 days')),
        ]))));
  }
  @override Widget build(BuildContext c){
    final p=widget.post??{};
    final dark=Theme.of(c).brightness==Brightness.dark;
    return Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:0),
    appBar:AppBar(automaticallyImplyLeading:false,titleSpacing:16,
      toolbarHeight:56,title:const MsLogo(),actions:[
        MsBellButton(onTap:()=>snack(c,'Notifications')),
        const SizedBox(width:14)]),
    body:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(6,0,14,4),child:Row(children:[
        IconButton(icon:const Icon(ExpoIcons.arrow_back,size:20),
          visualDensity:VisualDensity.compact,
          onPressed:()=>Navigator.maybePop(c)),
        const Text('Post',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900,
          letterSpacing:-0.4)),
        const Spacer(),
        const Icon(ExpoIcons.more_horiz,color:MsColors.muted,size:20),
      ])),
      Expanded(child:loading||error!=null
        ? LoadState(loading:loading,error:error,onRetry:load)
        : ListView(padding:const EdgeInsets.fromLTRB(12,2,12,14),children:[
            if(p.isNotEmpty) PostCard(post:p),
            const SizedBox(height:14),
            Row(children:[
              const Text('Comments',
                style:TextStyle(fontSize:15.5,fontWeight:FontWeight.w900,
                  letterSpacing:-0.3)),
              const SizedBox(width:7),
              Text('${comments.length}',
                style:const TextStyle(fontSize:13,fontWeight:FontWeight.w700,
                  color:MsColors.muted)),
              const Spacer(),
              const Text('Most recent',style:TextStyle(color:MsColors.muted,
                fontSize:11.5,fontWeight:FontWeight.w600)),
              const Icon(ExpoIcons.keyboard_arrow_down,color:MsColors.muted,size:16),
            ]),
            const SizedBox(height:10),
            if(comments.isEmpty) const Padding(padding:EdgeInsets.all(14),
              child:Text('No comments yet. Be first.',
                style:TextStyle(color:MsColors.muted,fontWeight:FontWeight.w600))),
            for(final raw in comments) Builder(builder:(_){
              final m=Map<String,dynamic>.from(raw as Map);
              final author=m['author'] is Map
                ? Map<String,dynamic>.from(m['author'] as Map)
                : const <String,dynamic>{};
              final name='${author['name'] ?? m['name'] ?? m['author_name'] ?? 'Student'}';
              final likes=m['likes'] ?? m['like_count'] ?? 0;
              return Padding(padding:const EdgeInsets.only(bottom:12),child:Row(
                crossAxisAlignment:CrossAxisAlignment.start,children:[
                MsAvatar(name:name,imageUrl:'${author['avatar'] ?? m['avatar'] ?? ''}',radius:17),
                const SizedBox(width:8),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),
                    decoration:BoxDecoration(
                      color:dark?const Color(0xFF1E1E1E):MsColors.grey,
                      borderRadius:BorderRadius.circular(14)),
                    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Row(children:[
                        Flexible(child:Text(name,maxLines:1,
                          overflow:TextOverflow.ellipsis,
                          style:const TextStyle(fontWeight:FontWeight.w900,
                            fontSize:12.5))),
                        const SizedBox(width:7),
                        Text(timeAgo(m['created_at'] ?? m['createdAt']),
                          style:const TextStyle(color:MsColors.muted,fontSize:10.5,
                            fontWeight:FontWeight.w600)),
                      ]),
                      const SizedBox(height:2),
                      if('${m['text'] ?? ''}'.startsWith('MS_STICKER:'))
                        Text('${m['text']}'.substring(11),
                          style:const TextStyle(fontSize:44))
                      else
                        SelectableText('${m['text'] ?? ''}',
                          style:const TextStyle(fontSize:13,height:1.35,
                            fontWeight:FontWeight.w600)),
                    ])),
                  Padding(padding:const EdgeInsets.only(left:6,top:2),
                    child:Row(children:[
                      InkWell(onTap:() async {
                          try{await ApiClient.instance.postJson(
                            '/api/comments/${m['id']}/react',{'reaction':'love'}); load();
                          }catch(e){if(c.mounted) snack(c,'$e');}
                        },
                        child:const Padding(
                          padding:EdgeInsets.symmetric(horizontal:6,vertical:5),
                          child:Text('Like',style:TextStyle(
                            color:MsColors.muted,fontSize:12,
                            fontWeight:FontWeight.w700)))),
                      InkWell(onTap:()=>setState(()=>ctl.text='@$name '),
                        child:const Padding(
                          padding:EdgeInsets.symmetric(horizontal:6,vertical:5),
                          child:Text('Reply',style:TextStyle(
                            color:MsColors.muted,fontSize:12,
                            fontWeight:FontWeight.w700)))),
                      const SizedBox(width:4),
                      Icon((m['liked']==true||m['myReaction']!=null)
                          ?ExpoIcons.favorite:ExpoIcons.favorite_border,
                        color:(m['liked']==true||m['myReaction']!=null)
                          ?MsColors.red:MsColors.muted,size:14),
                      const SizedBox(width:4),
                      Text('$likes',style:const TextStyle(
                        color:MsColors.muted,fontSize:12,
                        fontWeight:FontWeight.w700)),
                    ])),
                ])),
              ]));
            }),
          ])),
      Container(
        decoration:BoxDecoration(
          color:dark?const Color(0xFF111111):Colors.white,
          border:Border(top:BorderSide(
            color:dark?const Color(0xFF2A2A2A):MsColors.line))),
        child:SafeArea(top:false,child:Padding(
          padding:const EdgeInsets.fromLTRB(12,8,12,10),child:Row(children:[
          MsAvatar(name:ApiClient.instance.myName,
            imageUrl:'${ApiClient.instance.user?['avatar'] ?? ''}',radius:16),
          const SizedBox(width:8),
          Expanded(child:Container(
            decoration:BoxDecoration(
              color:dark?const Color(0xFF1E1E1E):MsColors.grey,
              borderRadius:BorderRadius.circular(23)),
            child:Row(children:[
              Expanded(child:TextField(controller:ctl,
                style:const TextStyle(fontSize:13.5,fontWeight:FontWeight.w600),
                decoration:const InputDecoration(hintText:'Write a comment...',
                  filled:false,border:InputBorder.none,
                  enabledBorder:InputBorder.none,
                  focusedBorder:InputBorder.none,
                  contentPadding:EdgeInsets.fromLTRB(14,9,4,9)),
                onSubmitted:(_)=>send())),
              IconButton(icon:const Icon(ExpoIcons.emoji_emotions_outlined,size:20),
                tooltip:'Emoji and premium stickers',onPressed:emojiSheet),
            ]))),
          const SizedBox(width:7),
          Material(color:MsColors.black,shape:const CircleBorder(),
            child:IconButton(icon:const Icon(ExpoIcons.send,color:Colors.white,size:17),
              tooltip:'Send comment',onPressed:send)),
        ])))),
    ]));
  }
}

class PollVote extends StatefulWidget {
  final String postId; final String text;
  const PollVote({super.key,required this.postId,required this.text});
  @override State<PollVote> createState()=>_PollVoteState();
}
class _PollVoteState extends State<PollVote> {
  Map<int,int> counts={}; int? mine; bool loading=true;
  List<String> get options=>widget.text.split('\n').skip(1)
    .map((e)=>e.replaceFirst(RegExp(r'^\d+\.\s*'),'')).where((e)=>e.isNotEmpty).toList();
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    try{ final r=await ApiClient.instance.getJson('/api/posts/${widget.postId}/comments') as Map;
      counts={};
      for(final e in ((r['comments'] as List?)??[])){
        final m=Map<String,dynamic>.from(e as Map);
        final match=RegExp(r'^POLL_VOTE:(\d+)$').firstMatch('${m['text'] ?? ''}'.trim());
        if(match!=null){ final i=int.parse(match.group(1)!);
          counts[i]=(counts[i]??0)+1;
          if('${m['user_id'] ?? (m['author'] is Map ? (m['author'] as Map)['id'] : '')}'==ApiClient.instance.myId) mine=i; }
      }
    }catch(_){}
    if(mounted) setState(()=>loading=false);
  }
  @override Widget build(BuildContext c){
    final total=counts.values.fold<int>(0,(a,b)=>a+b);
    final dark=Theme.of(c).brightness==Brightness.dark;
    return Padding(padding:const EdgeInsets.only(top:9),child:Column(children:[
      for(var i=0;i<options.length;i++) Padding(
        padding:const EdgeInsets.only(bottom:6),
        child:Material(color:Colors.transparent,
          borderRadius:BorderRadius.circular(14),clipBehavior:Clip.antiAlias,
          child:InkWell(
            onTap:mine!=null?null:() async {
              try{ await ApiClient.instance.postJson('/api/posts/${widget.postId}/comments',
                {'text':'POLL_VOTE:$i'}); setState(()=>mine=i); load(); }
              catch(e){ if(c.mounted) snack(c,'$e'); }
            },
            child:Container(
              decoration:BoxDecoration(
                borderRadius:BorderRadius.circular(14),
                border:Border.all(color:mine==i?MsColors.yellow
                  :(dark?const Color(0xFF2A2A2A):MsColors.line),
                  width:mine==i?1.6:1)),
              child:Stack(children:[
                if(!loading && total>0) Positioned.fill(child:
                  FractionallySizedBox(alignment:Alignment.centerLeft,
                    widthFactor:(counts[i]??0)/total,
                    child:Container(color:const Color(0xFFFFF0B8)))),
                Padding(padding:const EdgeInsets.symmetric(
                    horizontal:12,vertical:9),
                  child:Row(children:[
                    Expanded(child:Text(options[i],
                      style:const TextStyle(fontSize:13,
                        fontWeight:FontWeight.w800))),
                    if(!loading) Text(
                      '${counts[i]??0} votes${total>0?' (${((counts[i]??0)*100/total).round()}%)':''}${mine==i?' - your vote':''}',
                      style:const TextStyle(fontSize:11.5,
                        fontWeight:FontWeight.w700,color:MsColors.muted)),
                  ])),
              ]))))),
    ]));
  }
}

/// Post video inline, autoplay muted loop like PWA, tap pause/play.
/// /media needs the session cookie header or it 401s blank.
class PostVideo extends StatefulWidget {
  final String url;
  const PostVideo({super.key, required this.url});
  @override State<PostVideo> createState()=>_PostVideoState();
}
class _PostVideoState extends State<PostVideo> {
  VideoPlayerController? ctl; bool ready=false; bool failed=false;
  @override void initState(){
    super.initState();
    final c=VideoPlayerController.networkUrl(Uri.parse(widget.url),
      httpHeaders:ApiClient.instance.mediaHeadersFor(widget.url)??{});
    ctl=c;
    c.initialize().then((_) async {
      if(!mounted) return;
      await c.setLooping(true);
      await c.setVolume(0);
      await c.play();
      if(mounted) setState(()=>ready=true);
    }).catchError((_){ if(mounted) setState(()=>failed=true); });
  }
  @override void dispose(){ ctl?.dispose(); super.dispose(); }
  @override Widget build(BuildContext c){
    if(failed) return const Center(child:Icon(
      ExpoIcons.videocam_off_rounded,size:34,color:MsColors.muted));
    if(!ready||ctl==null) return const Center(
      child:CircularProgressIndicator(color:MsColors.black));
    return GestureDetector(
      onTap:(){ ctl!.value.isPlaying?ctl!.pause():ctl!.play();
        setState((){}); },
      child:Stack(fit:StackFit.expand,children:[
        FittedBox(fit:BoxFit.cover,child:SizedBox(
          width:ctl!.value.size.width,height:ctl!.value.size.height,
          child:VideoPlayer(ctl!))),
        if(!ctl!.value.isPlaying) const Center(child:CircleAvatar(
          radius:26,backgroundColor:Color(0x99000000),
          child:Icon(ExpoIcons.play_arrow,color:Colors.white,size:30))),
      ]));
  }
}
