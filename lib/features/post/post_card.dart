
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../menu/menu_screens.dart';

/// Real post card backed by /api/posts data and actions:
/// like, comments, save, share (copy), report, edit and delete own.
class PostCard extends StatefulWidget {
  final Map<String,dynamic> post;
  final VoidCallback? onChanged;
  const PostCard({super.key, required this.post, this.onChanged});
  @override State<PostCard> createState()=>_PostCardState();
}
class _PostCardState extends State<PostCard> {
  late Map<String,dynamic> p;
  bool busy=false;
  @override void initState(){super.initState();p=Map.of(widget.post);}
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
    final r=await ApiClient.instance.postJson('/api/posts/$id/like');
    setState((){ p['like_count']=(r as Map)['likes']; p['my_reaction']=(r['liked']==true)?'like':null; });
  }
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
      (Icons.copy,'Copy text',()=>copyText(context,text)),
      (Icons.bookmark_outline,'Save',()=>act(()=>ApiClient.instance.postJson('/api/save/$id'),'Saved')),
      (Icons.share_outlined,'Copy share link',()=>copyText(context,'${ApiClient.base}/p/$id')),
      if (own) (Icons.campaign_outlined,'Promote post',() async {
        await Navigator.push(context,MaterialPageRoute(
          builder:(_)=>PromoteScreen(postId:id)));
      }),
      if (own) (Icons.edit,'Edit post',edit),
      if (own) (Icons.delete_forever_outlined,'Delete post',() async {
        await act(()=>ApiClient.instance.deleteJson('/api/posts/$id'),'Post deleted');
      }),
      if (!own) (Icons.flag_outlined,'Report',()=>act(()=>ApiClient.instance.postJson('/api/posts/$id/report',{'reason':'Reported from mobile app'}),'Reported. Thank you.')),
    ]);
  }
  @override Widget build(BuildContext c){
    final a=author;
    final name='${a['name'] ?? 'Student'}';
    final meta=[a['school'],a['class_level'],timeAgo(p['created_at'] ?? p['createdAt'])]
      .where((e)=>e!=null && '$e'.isNotEmpty && '$e'!='null').join(' - ');
    final image=ApiClient.instance.mediaUrl(p['image'] ?? (p['image_key']!=null?'/media/${p['image_key']}':null));
    final liked=p['my_reaction']!=null;
    return Card(child:InkWell(onLongPress:longPress,borderRadius:BorderRadius.circular(18),
      child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[MsAvatar(name:name,imageUrl:'${a['avatar'] ?? ''}'),const SizedBox(width:10),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            VerifiedName(name:name,badge:a['verified']==true||a['badge']!=null,pink:['Zenas Ayansipe','MiddleSchools','MiddleSchools Premium'].contains(name)),
            Text(meta,style:const TextStyle(color:MsColors.muted,fontSize:12)),
          ])),
          IconButton(icon:const Icon(Icons.more_horiz),onPressed:longPress),
        ]),
        if ('${p['text'] ?? ''}'.isNotEmpty) ...[const SizedBox(height:10),
          SelectableText('${p['text']}',style:const TextStyle(fontSize:16,height:1.35))],
        if ('${p['text'] ?? ''}'.startsWith('POLL:')) PollVote(postId:id,text:'${p['text']}'),
        if (image.isNotEmpty) ...[const SizedBox(height:12),
          ClipRRect(borderRadius:BorderRadius.circular(14),
            child:Image.network(image,fit:BoxFit.cover,width:double.infinity,
              errorBuilder:(_,__,___)=>const SizedBox.shrink()))],
        const SizedBox(height:8),const Divider(height:1),
        Row(children:[
          TextButton.icon(onPressed:busy?null:()=>act(like),
            icon:Icon(liked?Icons.favorite:Icons.favorite_border,color:liked?MsColors.red:null,size:20),
            label:Text('${p['like_count'] ?? p['likes'] ?? 0}')),
          TextButton.icon(onPressed:()=>Navigator.push(c,MaterialPageRoute(
              builder:(_)=>CommentsScreen(postId:id))),
            icon:const Icon(Icons.mode_comment_outlined,size:20),
            label:Text('${p['comment_count'] ?? p['comments'] ?? 0}')),
          TextButton.icon(onPressed:()=>copyText(c,'${ApiClient.base}/p/$id'),
            icon:const Icon(Icons.share_outlined,size:20),label:const Text('Share')),
          const Spacer(),
          IconButton(onPressed:()=>act(()=>ApiClient.instance.postJson('/api/save/$id'),'Saved'),
            icon:const Icon(Icons.bookmark_outline)),
        ]),
      ]))));
  }
}

class CommentsScreen extends StatefulWidget {
  final String postId;
  const CommentsScreen({super.key,required this.postId});
  @override State<CommentsScreen> createState()=>_CommentsScreenState();
}
class _CommentsScreenState extends State<CommentsScreen> {
  List<dynamic> comments=[]; bool loading=true; String? error;
  final ctl=TextEditingController();
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try {
      final r=await ApiClient.instance.getJson('/api/posts/${widget.postId}/comments');
      comments=((r as Map)['comments'] as List?) ?? [];
    } catch(e){ error='$e'; }
    if(mounted) setState(()=>loading=false);
  }
  Future<void> send() async {
    final text=ctl.text.trim(); if(text.isEmpty) return;
    try {
      await ApiClient.instance.postJson('/api/posts/${widget.postId}/comments',{'text':text});
      ctl.clear(); await load();
    } catch(e){ if(mounted) snack(context,'$e'); }
  }
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Comments',style:TextStyle(fontWeight:FontWeight.w800))),
    body:Column(children:[
      Expanded(child: loading||error!=null||comments.isEmpty
        ? LoadState(loading:loading,error:error,onRetry:load,empty:comments.isEmpty,emptyText:'No comments yet. Be first.')
        : ListView(padding:const EdgeInsets.all(16),children:[
            for(final raw in comments) ...[
              Builder(builder:(_){
                final m=Map<String,dynamic>.from(raw as Map);
                final name='${m['name'] ?? m['author_name'] ?? 'Student'}';
                return Card(child:ListTile(
                  leading:MsAvatar(name:name,imageUrl:'${m['avatar'] ?? ''}'),
                  title:Text(name,style:const TextStyle(fontWeight:FontWeight.w800)),
                  subtitle:SelectableText('${m['text'] ?? ''}'),
                  trailing:Text(timeAgo(m['created_at']),style:const TextStyle(color:MsColors.muted,fontSize:12)),
                  onLongPress:()=>showActionSheet(c,[
                    (Icons.copy,'Copy text',()=>copyText(c,'${m['text'] ?? ''}')),
                  ]),
                ));
              }),
              const SizedBox(height:10),
            ]])),
      SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[
        Expanded(child:TextField(controller:ctl,decoration:const InputDecoration(hintText:'Write a comment'))),
        const SizedBox(width:8),
        FilledButton(onPressed:send,child:const Text('Send')),
      ]))),
    ]));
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
          if('${m['user_id'] ?? m['author']?['id']}'==ApiClient.instance.myId) mine=i; }
      }
    }catch(_){}
    if(mounted) setState(()=>loading=false);
  }
  @override Widget build(BuildContext c){
    final total=counts.values.fold<int>(0,(a,b)=>a+b);
    return Padding(padding:const EdgeInsets.only(top:10),child:Column(children:[
      for(var i=0;i<options.length;i++) Padding(padding:const EdgeInsets.only(bottom:8),
        child:OutlinedButton(
          onPressed:mine!=null?null:() async {
            try{ await ApiClient.instance.postJson('/api/posts/${widget.postId}/comments',
              {'text':'POLL_VOTE:$i'}); setState(()=>mine=i); load(); }
            catch(e){ if(c.mounted) snack(c,'$e'); }
          },
          child:Align(alignment:Alignment.centerLeft,child:Text(
            '${options[i]}${loading?'':' - ${counts[i]??0} votes${total>0?' (${((counts[i]??0)*100/total).round()}%)':''}'}${mine==i?' - your vote':''}')))),
    ]));
  }
}
