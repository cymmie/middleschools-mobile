import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';

/// Approved Weekly Giveaway UI: black Three winners card, yellow
/// Starts at launch bar, Top 20 Leaderboard with medal ranks,
/// stay-active footer, bottom Home School Class Chats Profile.
/// Real board from /api/giveaway; backend eligibility excludes
/// Zenas, Mercy, Promote, Premium and official accounts.
class GiveawayScreen extends StatefulWidget {
  const GiveawayScreen({super.key});
  @override State<GiveawayScreen> createState()=>_GiveawayScreenState();
}
class _GiveawayScreenState extends State<GiveawayScreen> {
  List<dynamic> board=[]; bool loading=true; String? error;
  Map<String,dynamic> data={};
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{
      final r=await ApiClient.instance.getJson('/api/giveaway') as Map;
      data=Map<String,dynamic>.from(r);
      board=(data['board'] as List?)??[];
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  Color rankColor(int rank)=>rank==1?MsColors.yellow:rank==2?MsColors.red
    :rank==3?MsColors.green:MsColors.black;
  @override Widget build(BuildContext c)=>Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:0),
    body:SafeArea(child:RefreshIndicator(onRefresh:load,
      child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,20),children:[
      MsSectionHeader(action:IconButton(
        icon:const Icon(Icons.notifications_none,size:28),
        onPressed:()=>Navigator.pop(c))),
      const SizedBox(height:16),
      const Text('Weekly Giveaway',
        style:TextStyle(fontSize:36,fontWeight:FontWeight.w900)),
      const SizedBox(height:6),
      const Text('Win cash every week just by being active\non MiddleSchools.',
        style:TextStyle(fontSize:17,height:1.35)),
      const SizedBox(height:18),
      Container(padding:const EdgeInsets.all(20),
        decoration:BoxDecoration(color:MsColors.black,
          borderRadius:BorderRadius.circular(24)),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Icon(Icons.card_giftcard,size:74,color:Colors.white),
            const SizedBox(width:16),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('Three winners.',style:TextStyle(color:Colors.white,
                fontSize:31,fontWeight:FontWeight.w900,height:1.1)),
              RichText(text:const TextSpan(children:[
                TextSpan(text:'₦200 ',style:TextStyle(color:MsColors.yellow,
                  fontSize:31,fontWeight:FontWeight.w900)),
                TextSpan(text:'each.',style:TextStyle(color:Colors.white,
                  fontSize:31,fontWeight:FontWeight.w900)),
              ])),
              const SizedBox(height:8),
              const Text('Picked from the Top 20 every week.',
                style:TextStyle(color:Colors.white70,fontSize:15)),
            ])),
          ]),
          const SizedBox(height:18),
          Wrap(spacing:10,runSpacing:8,children:[
            _pill(Icons.emoji_events_outlined,'3 Winners'),
            _pill(Icons.payments_outlined,'₦200 each'),
            _pill(Icons.people_outline,'Top 20 only'),
          ]),
        ])),
      const SizedBox(height:14),
      Container(padding:const EdgeInsets.symmetric(horizontal:16,vertical:14),
        decoration:BoxDecoration(color:MsColors.yellow,
          borderRadius:BorderRadius.circular(18)),
        child:Row(children:[
          Container(width:42,height:42,
            decoration:const BoxDecoration(color:Colors.white,shape:BoxShape.circle),
            child:const Icon(Icons.rocket_launch_outlined,size:23)),
          const SizedBox(width:12),
          const Expanded(child:Text('Starts at launch.',
            style:TextStyle(fontSize:19,fontWeight:FontWeight.w900))),
          const Text('Be active from Day 1!',
            style:TextStyle(fontWeight:FontWeight.w700)),
          const SizedBox(width:8),
          const CircleAvatar(radius:15,backgroundColor:MsColors.black,
            child:Icon(Icons.arrow_forward,color:Colors.white,size:17)),
        ])),
      const SizedBox(height:20),
      Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
        const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[
            Text('Top 20',style:TextStyle(fontSize:26,fontWeight:FontWeight.w900)),
            SizedBox(width:8),
            Icon(Icons.emoji_events,color:MsColors.yellow,size:26)]),
          Text('Leaderboard',style:TextStyle(fontSize:17)),
        ])),
        Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),
          decoration:BoxDecoration(borderRadius:BorderRadius.circular(14),
            border:Border.all(color:MsColors.line)),
          child:const Row(mainAxisSize:MainAxisSize.min,children:[
            Icon(Icons.circle,size:9,color:MsColors.green),SizedBox(width:7),
            Text('This week',style:TextStyle(fontWeight:FontWeight.w700)),
            SizedBox(width:4),Icon(Icons.keyboard_arrow_down,size:18)])),
      ]),
      const SizedBox(height:14),
      if(loading||error!=null) LoadState(loading:loading,error:error,onRetry:load)
      else if(board.isEmpty) const Padding(padding:EdgeInsets.all(28),
        child:Text('Giveaway starts at launch. Be active from Day 1!',
          textAlign:TextAlign.center,style:TextStyle(color:MsColors.muted,fontSize:16)))
      else Container(
        decoration:BoxDecoration(color:Colors.white,
          borderRadius:BorderRadius.circular(20),
          border:Border.all(color:MsColors.line)),
        child:Column(children:[
          for(var i=0;i<board.length;i++) Builder(builder:(_){
            final row=Map<String,dynamic>.from(board[i] as Map);
            final rank=(row['rank'] as num?)?.toInt()??i+1;
            final name='${row['name'] ?? 'Student'}';
            final meta=[row['class_level']??row['classLevel'],row['school']]
              .where((e)=>e!=null && '$e'.isNotEmpty && '$e'!='null').join(' - ');
            return Column(children:[
              Padding(padding:const EdgeInsets.symmetric(horizontal:14,vertical:12),
                child:Row(children:[
                  SizedBox(width:34,child:rank<=3
                    ? Icon(Icons.workspace_premium,color:rankColor(rank),size:30)
                    : Text('$rank',textAlign:TextAlign.center,
                        style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900))),
                  const SizedBox(width:8),
                  MsAvatar(name:name,imageUrl:'${row['avatar'] ?? ''}',radius:24),
                  const SizedBox(width:12),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text(name,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900),
                      overflow:TextOverflow.ellipsis),
                    if(meta.isNotEmpty) Text(meta,
                      style:const TextStyle(color:MsColors.muted,fontSize:13),
                      overflow:TextOverflow.ellipsis),
                  ])),
                  Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
                    Row(mainAxisSize:MainAxisSize.min,children:[
                      Text('${row['points'] ?? 0}',
                        style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
                      const SizedBox(width:5),
                      if(rank<=3) const Icon(Icons.trending_up,color:MsColors.green,size:19)]),
                    const Text('pts',style:TextStyle(color:MsColors.muted,fontSize:12)),
                  ]),
                ])),
              if(i<board.length-1) const Divider(height:1,indent:14,endIndent:14),
            ]);
          }),
        ])),
      if(data['myPoints']!=null) Padding(padding:const EdgeInsets.only(top:14),
        child:Text('Your points: ${data['myPoints']}'
          '${data['myRank']!=null?' - Rank ${data['myRank']}':''}'
          '${data['inDraw']==true?' - You are in the Top 20 draw.':''}',
          style:const TextStyle(fontWeight:FontWeight.w800))),
      const SizedBox(height:16),
      Container(padding:const EdgeInsets.all(16),
        decoration:BoxDecoration(color:const Color(0xFFF3F8E9),
          borderRadius:BorderRadius.circular(18),
          border:Border.all(color:const Color(0xFFDCE8C8))),
        child:const Row(children:[
          Icon(Icons.bolt,size:30),SizedBox(width:12),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Stay active to enter the Top 20.',
              style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
            SizedBox(height:3),
            Text('Post, comment, like & help classmates to earn points.',
              style:TextStyle(color:MsColors.muted)),
          ])),
          Icon(Icons.bar_chart,color:MsColors.green,size:30),
        ])),
    ]))));
  Widget _pill(IconData icon,String label)=>Container(
    padding:const EdgeInsets.symmetric(horizontal:13,vertical:8),
    decoration:BoxDecoration(borderRadius:BorderRadius.circular(24),
      border:Border.all(color:Colors.white54)),
    child:Row(mainAxisSize:MainAxisSize.min,children:[
      Icon(icon,color:Colors.white,size:18),const SizedBox(width:7),
      Text(label,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w700))]));
}
