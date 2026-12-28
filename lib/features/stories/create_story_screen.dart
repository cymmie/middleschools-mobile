import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../host/api_client.dart';
import '../../host/lite_media.dart';
import '../../host/expo_icons.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';

/// Correction 8: Create Story is separate from Create Post.
/// Like the PWA, a story is only a picture or video picked
/// directly from the student's media - no post text, no Study
/// Group / Achievement / Ask / Tag Friend, no scope dropdown.
/// Posted exactly like the PWA: upload, then POST /api/posts
/// {type:'Story', scope:'home', text:'', imageKey}.
class CreateStoryScreen extends StatefulWidget {
  const CreateStoryScreen({super.key});
  @override State<CreateStoryScreen> createState()=>_CreateStoryScreenState();
}

class _CreateStoryScreenState extends State<CreateStoryScreen> {
  XFile? media; String? mediaMime; bool busy=false;
  bool get isVideo=>mediaMime?.startsWith('video')==true;

  Future<void> pick(bool video) async {
    final picker=ImagePicker();
    final f=video
      ? await picker.pickVideo(source:ImageSource.gallery)
      : await picker.pickImage(source:ImageSource.gallery,imageQuality:AppSettings.instance.dataSaver?55:72,maxWidth:AppSettings.instance.dataSaver?720:1080,maxHeight:AppSettings.instance.dataSaver?1280:1920);
    if(f!=null && mounted) setState((){ media=f;
      mediaMime=f.mimeType ?? (video?'video/mp4':'image/jpeg'); });
  }

  Future<void> postStory() async {
    if(busy) return;
    if(media==null){ snack(context,'Choose a picture or video for your story.'); return; }
    setState(()=>busy=true);
    try{
      final up=await uploadLiteMedia(
        media!.path,'post',mediaMime??'image/jpeg');
      await ApiClient.instance.postJson('/api/posts',{
        'type':'Story','scope':'home','text':'','imageKey':up.key,
        if(up.posterKey!=null)'posterKey':up.posterKey});
      if(mounted){ snack(context,'Story posted');
        Navigator.pop(context,true); }
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>busy=false);
  }

  Widget pickButton(IconData icon,String label,Color tint,Color fg,
      VoidCallback onTap)=>Expanded(child:InkWell(
    onTap:onTap,borderRadius:BorderRadius.circular(18),
    child:Container(padding:const EdgeInsets.symmetric(vertical:16),
      decoration:msCardDecoration(context,radius:18),
      child:Column(children:[
        Container(width:52,height:52,
          decoration:BoxDecoration(color:tint,borderRadius:BorderRadius.circular(18)),
          child:Icon(icon,size:26,color:fg)),
        const SizedBox(height:9),
        Text(label,style:const TextStyle(fontSize:14.5,fontWeight:FontWeight.w900)),
      ]))));

  @override Widget build(BuildContext c){
    final dark=Theme.of(c).brightness==Brightness.dark;
    return Scaffold(
      bottomNavigationBar:const MsBottomNav(selected:0),
      body:SafeArea(child:ListView(
        padding:const EdgeInsets.fromLTRB(14,8,14,16),children:[
        Row(children:[
          const Expanded(child:Text('Create Story',
            style:TextStyle(fontSize:30,fontWeight:FontWeight.w900,
              letterSpacing:-0.8,height:1.05))),
          InkWell(onTap:()=>Navigator.maybePop(c),
            customBorder:const CircleBorder(),
            child:Container(width:38,height:38,
              decoration:BoxDecoration(
                color:dark?const Color(0xFF1E1E1E):MsColors.grey,
                shape:BoxShape.circle),
              child:const Icon(ExpoIcons.close,size:22))),
        ]),
        const SizedBox(height:6),
        Row(children:[for(final col in [MsColors.yellow,MsColors.red,
            MsColors.green,MsColors.black])
          Container(width:36,height:3.5,margin:const EdgeInsets.only(right:5),
            decoration:BoxDecoration(color:col,
              borderRadius:BorderRadius.circular(2)))]),
        const SizedBox(height:8),
        const Text('Pick a picture or video from your media. '
          'Students from every school can view it for 24 hours.',
          style:TextStyle(color:MsColors.muted,fontSize:13,
            fontWeight:FontWeight.w600,height:1.35)),
        const SizedBox(height:16),
        // Preview: the chosen picture/video fills the story frame.
        ClipRRect(borderRadius:BorderRadius.circular(22),
          child:Container(height:380,width:double.infinity,
            color:dark?const Color(0xFF141414):const Color(0xFFF6F3EC),
            child:media==null
              ? const Column(mainAxisAlignment:MainAxisAlignment.center,
                  children:[
                    Icon(ExpoIcons.photo_outlined,size:54,color:MsColors.muted),
                    SizedBox(height:12),
                    Text('Your story picture or video',
                      style:TextStyle(fontSize:15,fontWeight:FontWeight.w900)),
                    SizedBox(height:4),
                    Text('Choose from your media below',
                      style:TextStyle(color:MsColors.muted,fontSize:12.5,
                        fontWeight:FontWeight.w600)),
                  ])
              : isVideo
                ? const Column(mainAxisAlignment:MainAxisAlignment.center,
                    children:[
                      Icon(ExpoIcons.play_circle_fill_rounded,size:64,
                        color:MsColors.black),
                      SizedBox(height:12),
                      Text('Video story ready',
                        style:TextStyle(fontSize:15,fontWeight:FontWeight.w900)),
                    ])
                : Image.file(File(media!.path),fit:BoxFit.cover,
                    width:double.infinity,height:380,
                    errorBuilder:(_,__,___)=>const Center(child:Icon(
                      ExpoIcons.broken_image_outlined,size:40,
                      color:MsColors.muted))))),
        const SizedBox(height:16),
        Row(children:[
          pickButton(ExpoIcons.photo_outlined,'Picture',
            const Color(0xFFDFF5E6),MsColors.green,()=>pick(false)),
          const SizedBox(width:12),
          pickButton(ExpoIcons.videocam_outlined,'Video',
            const Color(0xFFFFE3E3),MsColors.red,()=>pick(true)),
        ]),
        if(media!=null) ...[
          const SizedBox(height:12),
          TextButton.icon(
            onPressed:busy?null:()=>setState((){media=null;mediaMime=null;}),
            icon:const Icon(ExpoIcons.delete_forever_outlined,size:18),
            label:const Text('Remove and choose another',
              style:TextStyle(fontWeight:FontWeight.w800))),
        ],
        const SizedBox(height:16),
        SizedBox(height:54,child:FilledButton(
          onPressed:busy?null:postStory,
          style:FilledButton.styleFrom(backgroundColor:MsColors.black,
            foregroundColor:Colors.white,
            shape:RoundedRectangleBorder(
              borderRadius:BorderRadius.circular(16))),
          child:Text(busy?'Posting story...':'Post Story',
            style:const TextStyle(fontSize:16,fontWeight:FontWeight.w900)))),
      ])));
  }
}
