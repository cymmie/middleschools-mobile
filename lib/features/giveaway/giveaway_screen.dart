import 'package:flutter/material.dart';
import '../../host/expo_icons.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../notifications/notifications_screen.dart';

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
      MsSectionHeader(action:MsBellButton(onTap:()=>Navigator.push(c,
        MaterialPageRoute(builder:(_)=>const NotificationsScreen())))),
      const SizedBox(height:18),
      Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Expanded(child:Text('Weekly Giveaway',
          style:TextStyle(fontSize:37,fontWeight:FontWeight.w900,letterSpacing:-1,height:1.05))),
        Padding(padding:const EdgeInsets.only(top:6),child:Row(
          mainAxisSize:MainAxisSize.min,children:[
          Transform.rotate(angle:-0.6,child:Container(width:22,height:8,
            decoration:BoxDecoration(color:MsColors.red,borderRadius:BorderRadius.circular(4)))),
          const SizedBox(width:6),
          Column(mainAxisSize:MainAxisSize.min,children:[
            Container(width:11,height:11,decoration:const BoxDecoration(
              color:MsColors.yellow,shape:BoxShape.circle)),
            const SizedBox(height:5),
            const Icon(ExpoIcons.trending_up_rounded,color:MsColors.green,size:26),
          ]),
        ])),
      ]),
      const SizedBox(height:8),
      const Text('Win cash every week just by being active\non MiddleSchools.',
        style:TextStyle(fontSize:17,height:1.4,fontWeight:FontWeight.w600)),
      const SizedBox(height:18),
      Container(clipBehavior:Clip.antiAlias,
        decoration:BoxDecoration(borderRadius:BorderRadius.circular(26),
          gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,
            colors:[Color(0xFF1B1B1B),MsColors.black,Color(0xFF101A12)]),
          boxShadow:const[BoxShadow(color:Color(0x40000000),blurRadius:28,offset:Offset(0,14))]),
        child:Stack(children:[
          for(final d in [(26.0,18.0,MsColors.yellow,9.0),(300.0,26.0,MsColors.red,11.0),
              (262.0,64.0,MsColors.green,8.0),(44.0,132.0,MsColors.red,8.0),
              (318.0,118.0,MsColors.yellow,7.0)])
            Positioned(left:d.$1,top:d.$2,child:Container(width:d.$4,height:d.$4,
              decoration:BoxDecoration(color:d.$3,shape:BoxShape.circle))),
          Positioned(left:-46,bottom:-64,child:Container(width:170,height:170,
            decoration:BoxDecoration(shape:BoxShape.circle,
              border:Border.all(color:MsColors.yellow.withValues(alpha:0.6),width:7)))),
          Positioned(right:-52,bottom:-76,child:Container(width:190,height:190,
            decoration:BoxDecoration(shape:BoxShape.circle,
              border:Border.all(color:MsColors.green.withValues(alpha:0.75),width:9)))),
          Padding(padding:const EdgeInsets.all(20),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Container(width:84,height:84,alignment:Alignment.center,
              decoration:BoxDecoration(color:Colors.white.withValues(alpha:0.08),
                borderRadius:BorderRadius.circular(22),
                border:Border.all(color:Colors.white24)),
              child:const Icon(ExpoIcons.card_giftcard_rounded,size:58,color:Colors.white)),
            const SizedBox(width:16),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('Three winners.',style:TextStyle(color:Colors.white,
                fontSize:31,fontWeight:FontWeight.w900,height:1.1)),
              RichText(text:const TextSpan(children:[
                TextSpan(text:'\u20a6200 ',style:TextStyle(color:MsColors.yellow,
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
            _pill(ExpoIcons.emoji_events_outlined,'3 Winners'),
            _pill(ExpoIcons.payments_outlined,'\u20a6200 each'),
            _pill(ExpoIcons.people_outline,'Top 20 only'),
          ]),
        ])),
        ])),
      const SizedBox(height:14),
      Container(padding:const EdgeInsets.symmetric(horizontal:16,vertical:14),
        decoration:BoxDecoration(color:MsColors.yellow,
          borderRadius:BorderRadius.circular(18),
          boxShadow:const[BoxShadow(color:Color(0x33FFC531),blurRadius:18,offset:Offset(0,8))]),
        child:Row(children:[
          Container(width:42,height:42,
            decoration:const BoxDecoration(color:Colors.white,shape:BoxShape.circle),
            child:const Icon(ExpoIcons.rocket_launch_outlined,size:23)),
          const SizedBox(width:12),
          const Expanded(child:Text('Starts at launch.',
            style:TextStyle(fontSize:19,fontWeight:FontWeight.w900,color:MsColors.black))),
          const Text('Be active from Day 1!',
            style:TextStyle(fontWeight:FontWeight.w800,color:MsColors.black,fontSize:13.5)),
          const SizedBox(width:8),
          const CircleAvatar(radius:15,backgroundColor:MsColors.black,
            child:Icon(ExpoIcons.arrow_forward,color:Colors.white,size:17)),
        ])),
      const SizedBox(height:20),
      Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
        const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[
            Text('Top 20',style:TextStyle(fontSize:26,fontWeight:FontWeight.w900)),
            SizedBox(width:8),
            Icon(ExpoIcons.emoji_events,color:MsColors.yellow,size:26)]),
          Text('Leaderboard',style:TextStyle(fontSize:17)),
        ])),
        Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),
          decoration:BoxDecoration(borderRadius:BorderRadius.circular(14),
            border:Border.all(color:MsColors.line)),
          child:const Row(mainAxisSize:MainAxisSize.min,children:[
            Icon(ExpoIcons.circle,size:9,color:MsColors.green),SizedBox(width:7),
            Text('This week',style:TextStyle(fontWeight:FontWeight.w700)),
            SizedBox(width:4),Icon(ExpoIcons.keyboard_arrow_down,size:18)])),
      ]),
      const SizedBox(height:14),
      if(loading||error!=null) LoadState(loading:loading,error:error,onRetry:load)
      else if(board.isEmpty) const Padding(padding:EdgeInsets.all(28),
        child:Text('Giveaway starts at launch. Be active from Day 1!',
          textAlign:TextAlign.center,style:TextStyle(color:MsColors.muted,fontSize:16)))
      else MsCard(padding:EdgeInsets.zero,child:Column(children:[
          for(var i=0;i<board.length;i++) Builder(builder:(_){
            final row=Map<String,dynamic>.from(board[i] as Map);
            final rank=(row['rank'] as num?)?.toInt()??i+1;
            final name='${row['name'] ?? 'Student'}';
            final meta=[row['class_level']??row['classLevel'],row['school']]
              .where((e)=>e!=null && '$e'.isNotEmpty && '$e'!='null').join(' - ');
            return Column(children:[
              Padding(padding:const EdgeInsets.symmetric(horizontal:14,vertical:12),
                child:Row(children:[
                  SizedBox(width:38,child:rank<=3
                    ? Column(mainAxisSize:MainAxisSize.min,children:[
                        Container(width:34,height:34,alignment:Alignment.center,
                          decoration:BoxDecoration(color:rankColor(rank),shape:BoxShape.circle,
                            boxShadow:const[BoxShadow(color:Color(0x26000000),
                              blurRadius:8,offset:Offset(0,3))]),
                          child:const Icon(ExpoIcons.star_rounded,color:Colors.white,size:20)),
                        Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                          Container(width:7,height:11,color:rankColor(rank)),
                          const SizedBox(width:3),
                          Container(width:7,height:11,color:rankColor(rank)),
                        ]),
                      ])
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
                      if(rank<=3) const Icon(ExpoIcons.trending_up,color:MsColors.green,size:19)]),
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
        decoration:BoxDecoration(borderRadius:BorderRadius.circular(18),
          gradient:const LinearGradient(colors:[Color(0xFFFFF6DC),Color(0xFFEAF8EE)]),
          border:Border.all(color:const Color(0xFFDCE8C8))),
        child:Row(children:[
          const Icon(ExpoIcons.bolt_rounded,size:32,color:MsColors.black),
          const SizedBox(width:12),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Stay active to enter the Top 20.',
              style:TextStyle(fontSize:17,fontWeight:FontWeight.w900,color:MsColors.black)),
            SizedBox(height:3),
            Text('Post, comment, like & help classmates to earn points.',
              style:TextStyle(color:MsColors.muted)),
          ])),
          Row(mainAxisSize:MainAxisSize.min,children:[
            for(final col in [MsColors.yellow,MsColors.red,MsColors.green])
              Container(width:34,height:34,margin:const EdgeInsets.only(left:2),
                decoration:BoxDecoration(color:col,shape:BoxShape.circle,
                  border:Border.all(color:Colors.white,width:2.5)),
                child:col==MsColors.green
                  ? const Icon(ExpoIcons.bar_chart_rounded,color:Colors.white,size:19)
                  : null),
          ]),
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
