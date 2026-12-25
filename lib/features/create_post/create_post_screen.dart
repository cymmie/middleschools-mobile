
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({super.key});
  @override State<CreatePostScreen> createState()=>_CreatePostScreenState();
}
class _CreatePostScreenState extends State<CreatePostScreen> {
  final ctl=TextEditingController(); String scope='home'; bool busy=false;
  Future<void> post() async {
    final text=ctl.text.trim(); if(text.isEmpty||busy) return;
    setState(()=>busy=true);
    try{
      await ApiClient.instance.postJson('/api/posts',{'text':text,'scope':scope,'type':'School Life'});
      if(mounted){ snack(context,'Posted'); Navigator.pop(context,true); }
    }catch(e){ if(mounted) snack(context,'$e'); }
    if(mounted) setState(()=>busy=false);
  }
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Create post',style:TextStyle(fontWeight:FontWeight.w800)),
      actions:[TextButton(onPressed:busy?null:post,
        child:Text(busy?'Posting...':'Post',style:const TextStyle(fontWeight:FontWeight.w800)))]),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      Row(children:[MsAvatar(name:ApiClient.instance.myName),const SizedBox(width:10),
        Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(ApiClient.instance.myName,style:const TextStyle(fontWeight:FontWeight.w800)),
          DropdownButton<String>(value:scope,underline:const SizedBox(),
            items:const [DropdownMenuItem(value:'home',child:Text('Home')),
              DropdownMenuItem(value:'school',child:Text('School')),
              DropdownMenuItem(value:'class',child:Text('Class'))],
            onChanged:(v)=>setState(()=>scope=v??'home')),
        ])]),
      const SizedBox(height:14),
      TextField(controller:ctl,maxLines:8,decoration:const InputDecoration(hintText:'What is happening at school?')),
      const SizedBox(height:14),
      const Card(child:ListTile(leading:Icon(Icons.photo_outlined,color:MsColors.green),
        title:Text('Photo and video posts',style:TextStyle(fontWeight:FontWeight.w700)),
        subtitle:Text('Media upload from mobile is coming in the next phase. Text posts work now.'))),
    ]));
}
