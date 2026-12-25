
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override State<NotificationsScreen> createState()=>_NotificationsScreenState();
}
class _NotificationsScreenState extends State<NotificationsScreen> {
  List<dynamic> items=[]; bool loading=true; String? error;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{ final r=await ApiClient.instance.getJson('/api/notifications');
      items=((r as Map)['notifications'] as List?) ?? (r['items'] as List?) ?? [];
      try{ await ApiClient.instance.postJson('/api/notifications/read'); }catch(_){}
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Notifications',style:TextStyle(fontWeight:FontWeight.w800))),
    body: loading||error!=null||items.isEmpty
      ? LoadState(loading:loading,error:error,onRetry:load,empty:items.isEmpty,emptyText:'No notifications yet.')
      : RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
          for(final raw in items) ...[
            Builder(builder:(_){ final n=Map<String,dynamic>.from(raw as Map);
              final actor=n['actor'] is Map ? Map<String,dynamic>.from(n['actor'] as Map) : <String,dynamic>{};
              final name='${actor['name'] ?? n['actor_name'] ?? 'MiddleSchools'}';
              return Card(child:ListTile(
                leading:MsAvatar(name:name,imageUrl:'${actor['avatar'] ?? ''}'),
                title:Text(name,style:const TextStyle(fontWeight:FontWeight.w800)),
                subtitle:SelectableText('${n['text'] ?? n['message'] ?? n['type'] ?? ''}'),
                trailing:Text(timeAgo(n['createdAt'] ?? n['created_at']),style:const TextStyle(color:MsColors.muted,fontSize:12)),
                onLongPress:()=>showActionSheet(c,[
                  (Icons.copy,'Copy text',()=>copyText(c,'${n['text'] ?? n['message'] ?? ''}')),
                ]),
              ));}),
            const SizedBox(height:10)],
        ])));
}
