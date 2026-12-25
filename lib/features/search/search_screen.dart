
import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../post/post_card.dart';
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override State<SearchScreen> createState()=>_SearchScreenState();
}
class _SearchScreenState extends State<SearchScreen> {
  List<dynamic> students=[]; List<dynamic> posts=[]; List<dynamic> schools=[];
  bool loading=false; String? error; bool searched=false;
  Future<void> run(String q) async {
    if(q.trim().length<2){ setState((){students=[];posts=[];schools=[];searched=false;}); return; }
    setState((){loading=true;error=null;searched=true;});
    try{ final r=await ApiClient.instance.getJson('/api/search?q=${Uri.encodeQueryComponent(q.trim())}');
      students=((r as Map)['students'] as List?)??[];
      posts=(r['posts'] as List?)??[]; schools=(r['schools'] as List?)??[];
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Search',style:TextStyle(fontWeight:FontWeight.w800))),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      TextField(onSubmitted:run,textInputAction:TextInputAction.search,
        decoration:const InputDecoration(hintText:'Search people, schools, posts',prefixIcon:Icon(Icons.search))),
      if(loading||error!=null) LoadState(loading:loading,error:error,onRetry:()=>run('')),
      if(searched && !loading && students.isEmpty && posts.isEmpty && schools.isEmpty)
        const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('No results found.',
          style:TextStyle(color:MsColors.muted)))),
      if(students.isNotEmpty) const SectionTitle(title:'People'),
      for(final raw in students) ...[
        Builder(builder:(_){ final u=Map<String,dynamic>.from(raw as Map);
          return Card(child:ListTile(
            leading:MsAvatar(name:'${u['name']}',imageUrl:'${u['avatar'] ?? ''}'),
            title:Text('${u['name']}',style:const TextStyle(fontWeight:FontWeight.w800)),
            subtitle:Text('${u['school'] ?? ''} ${u['class_level'] ?? ''}'),
            trailing: '${u['friendStatus']}'=='none'
              ? FilledButton(onPressed:() async {
                  try{ await ApiClient.instance.postJson('/api/friends/request',{'userId':u['id']});
                    if(c.mounted) snack(c,'Request sent');
                  }catch(e){ if(c.mounted) snack(c,'$e'); }
                },child:const Text('Add'))
              : Text('${u['friendStatus']}',style:const TextStyle(color:MsColors.muted)),
          ));}),
        const SizedBox(height:10)],
      if(schools.isNotEmpty) const SectionTitle(title:'Schools'),
      for(final s in schools) ...[
        Card(child:ListTile(
          leading:const CircleAvatar(backgroundColor:MsColors.black,child:Icon(Icons.school,color:Colors.white)),
          title:Text(s is Map ? '${s['name'] ?? s}' : '$s',style:const TextStyle(fontWeight:FontWeight.w800)))),
        const SizedBox(height:10)],
      if(posts.isNotEmpty) const SectionTitle(title:'Posts'),
      for(final raw in posts) ...[
        PostCard(post:Map<String,dynamic>.from(raw as Map)),const SizedBox(height:14)],
    ]));
}
