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
/// Correction 14: leaderboard period dropdown. The label
/// the student picks is sent as the period parameter and
/// the board reloads for that period.
const giveawayPeriods=['This week','Last week','All time'];
String giveawayPeriodParam(String label)=>switch(label){
  'Last week'=>'last_week',
  'All time'=>'all_time',
  _=>'this_week',
};
String giveawayPath(String label)=>
  '/api/giveaway?period=${giveawayPeriodParam(label)}';
String giveawayEmptyText(String label)=>switch(label){
  'Last week'=>'No leaderboard points for last week yet.',
  'All time'=>'No leaderboard points yet. Be active from Day 1!',
  _=>'Giveaway starts at launch. Be active from Day 1!',
};

class GiveawayScreen extends StatefulWidget {
  const GiveawayScreen({super.key});
  @override State<GiveawayScreen> createState()=>_GiveawayScreenState();
}
class _GiveawayScreenState extends State<GiveawayScreen> {
  List<dynamic> board=[]; bool loading=true; String? error;
  Map<String,dynamic> data={};
  String period='This week';
  final boardKey=GlobalKey();
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState((){loading=true;error=null;});
    try{
      final r=await ApiClient.instance
        .getJson(giveawayPath(period)) as Map;
      data=Map<String,dynamic>.from(r);
      board=(data['board'] as List?)??[];
    }catch(e){error='$e';}
    if(mounted) setState(()=>loading=false);
  }
  String _pts(dynamic v){final n=v is num?v.toInt():int.tryParse('$v')??0;
    final s='$n';final b=StringBuffer();
    for(var i=0;i<s.length;i++){if(i>0&&(s.length-i)%3==0)b.write(',');b.write(s[i]);}
    return '$b';}
  Color rankColor(int rank)=>rank==1?MsColors.yellow:rank==2?MsColors.red
    :rank==3?MsColors.green:MsColors.black;
  @override Widget build(BuildContext c)=>Scaffold(
    bottomNavigationBar:const MsBottomNav(selected:0),
    body:SafeArea(child:RefreshIndicator(onRefresh:load,
      child:ListView(padding:const EdgeInsets.fromLTRB(14,8,14,12),children:[
      MsSectionHeader(action:MsBellButton(onTap:()=>Navigator.push(c,
        MaterialPageRoute(builder:(_)=>const NotificationsScreen())))),
      const SizedBox(height:9),
      Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Expanded(child:Text('Weekly Giveaway',maxLines:1,softWrap:false,
          style:TextStyle(fontSize:33,fontWeight:FontWeight.w900,letterSpacing:-0.8,height:1.05))),
        Padding(padding:const EdgeInsets.only(top:4),child:Row(
          mainAxisSize:MainAxisSize.min,children:[
          Transform.rotate(angle:-0.6,child:Container(width:18,height:6,
            decoration:BoxDecoration(color:MsColors.red,borderRadius:BorderRadius.circular(4)))),
          const SizedBox(width:6),
          Column(mainAxisSize:MainAxisSize.min,children:[
            Container(width:9,height:9,decoration:const BoxDecoration(
              color:MsColors.yellow,shape:BoxShape.circle)),
            const SizedBox(height:4),
            const Icon(ExpoIcons.trending_up_rounded,color:MsColors.green,size:21),
          ]),
        ])),
      ]),
      const SizedBox(height:4),
      const Text('Win cash every week just by being active\non MiddleSchools.',
        style:TextStyle(fontSize:15,height:1.3,fontWeight:FontWeight.w600)),
      const SizedBox(height:10),
      Container(clipBehavior:Clip.antiAlias,
        decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),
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
          Padding(padding:const EdgeInsets.all(11),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Image.asset('assets/art/giveaway-gift.png',width:54,height:54,fit:BoxFit.cover),
            const SizedBox(width:12),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('Three winners.',maxLines:1,softWrap:false,style:TextStyle(color:Colors.white,
                fontSize:25,fontWeight:FontWeight.w900,height:1.1)),
              RichText(text:const TextSpan(children:[
                TextSpan(text:'\u20a6200 ',style:TextStyle(color:MsColors.yellow,fontFamily:'Nunito',
                  fontSize:25,fontWeight:FontWeight.w900)),
                TextSpan(text:'each.',style:TextStyle(color:Colors.white,fontFamily:'Nunito',
                  fontSize:25,fontWeight:FontWeight.w900)),
              ])),
              const SizedBox(height:5),
              const Text('Picked from the Top 20 every week.',maxLines:1,softWrap:false,
                style:TextStyle(color:Colors.white70,fontSize:12.5)),
            ])),
          ]),
          const SizedBox(height:11),
          Row(children:[
            Expanded(child:_pill(ExpoIcons.emoji_events_outlined,'3 Winners')),
            const SizedBox(width:7),
            Expanded(child:_pill(ExpoIcons.payments_outlined,'\u20a6200 each')),
            const SizedBox(width:7),
            Expanded(child:_pill(ExpoIcons.people_outline,'Top 20 only')),
          ]),
        ])),
        ])),
      const SizedBox(height:9),
      InkWell(onTap:showLaunchInfo,borderRadius:BorderRadius.circular(15),
        child:Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:7),
        decoration:BoxDecoration(color:MsColors.yellow,
          borderRadius:BorderRadius.circular(15),
          boxShadow:const[BoxShadow(color:Color(0x33FFC531),blurRadius:14,offset:Offset(0,6))]),
        child:Row(children:[
          // Approved: black rocket inside a clean white circle,
          // never a white square background behind the rocket.
          Container(width:34,height:34,decoration:const BoxDecoration(
              color:Colors.white,shape:BoxShape.circle),
            child:const Icon(ExpoIcons.rocket_launch_outlined,
              color:MsColors.black,size:19)),
          const SizedBox(width:9),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
            mainAxisSize:MainAxisSize.min,children:[
            const Text('Starts at launch.',maxLines:1,softWrap:false,
              style:TextStyle(fontSize:15,fontWeight:FontWeight.w900,color:MsColors.black,height:1.05)),
            // Approved hand mark under Starts at launch.
            Padding(padding:const EdgeInsets.only(left:2,top:1),
              child:CustomPaint(size:const Size(58,5),
                painter:_LaunchMarkPainter())),
          ])),
          const Text('Be active from Day 1!',maxLines:1,softWrap:false,
            style:TextStyle(fontWeight:FontWeight.w800,color:MsColors.black,fontSize:12)),
          const SizedBox(width:6),
          const CircleAvatar(radius:12,backgroundColor:MsColors.black,
            child:Icon(ExpoIcons.arrow_forward,color:Colors.white,size:14)),
        ]))),
      const SizedBox(height:11),
      Row(key:boardKey,crossAxisAlignment:CrossAxisAlignment.end,children:[
        const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[
            Text('Top 20',style:TextStyle(fontSize:21,fontWeight:FontWeight.w900,height:1.1)),
            SizedBox(width:6),
            Icon(ExpoIcons.emoji_events,color:MsColors.yellow,size:21)]),
          Text('Leaderboard',style:TextStyle(fontSize:13.5,height:1.15)),
        ])),
        PopupMenuButton<String>(
          initialValue:period,
          onSelected:(v){
            if(v==period) return;
            setState(()=>period=v);
            load();
          },
          itemBuilder:(_)=>[for(final label in giveawayPeriods)
            PopupMenuItem(value:label,child:Text(label,
              style:TextStyle(
                fontWeight:label==period
                  ?FontWeight.w900:FontWeight.w600)))],
          child:Container(
            padding:const EdgeInsets.symmetric(horizontal:10,vertical:6),
            decoration:BoxDecoration(borderRadius:BorderRadius.circular(12),
              border:Border.all(color:MsColors.line)),
            child:Row(mainAxisSize:MainAxisSize.min,children:[
              Icon(ExpoIcons.circle,size:9,
                color:period=='This week'
                  ?MsColors.green:MsColors.muted),
              const SizedBox(width:7),
              Text(period,style:const TextStyle(
                fontWeight:FontWeight.w700,fontSize:12.5)),
              const SizedBox(width:3),
              const Icon(ExpoIcons.keyboard_arrow_down,size:16)]))),
      ]),
      const SizedBox(height:8),
      if(loading||error!=null) LoadState(loading:loading,error:error,onRetry:load)
      else if(board.isEmpty) Padding(padding:const EdgeInsets.all(20),
        child:Text(giveawayEmptyText(period),
          textAlign:TextAlign.center,style:const TextStyle(color:MsColors.muted,fontSize:14)))
      else MsCard(padding:EdgeInsets.zero,child:Column(children:[
          for(var i=0;i<board.length;i++) Builder(builder:(_){
            final row=Map<String,dynamic>.from(board[i] as Map);
            final rank=(row['rank'] as num?)?.toInt()??i+1;
            final name='${row['name'] ?? 'Student'}';
            final meta=[row['class_level']??row['classLevel'],row['school']]
              .where((e)=>e!=null && '$e'.isNotEmpty && '$e'!='null').join(' \u2022 ');
            return Column(children:[
              Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:6),
                child:Row(children:[
                  SizedBox(width:36,child:rank<=3
                    ? Image.asset(rank==1?'assets/art/medal-gold.png'
                        :rank==2?'assets/art/medal-red.png':'assets/art/medal-green.png',
                        width:30,height:36,fit:BoxFit.contain)
                    : Text('$rank',textAlign:TextAlign.center,
                        style:const TextStyle(fontSize:16,fontWeight:FontWeight.w900))),
                  const SizedBox(width:6),
                  MsAvatar(name:name,imageUrl:ApiClient.instance.userMedia(row,'avatar'),radius:15.5),
                  const SizedBox(width:9),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    VerifiedName(name:name,size:14.5,
                      badge:hasVerifiedBadge({...row,'name':name}),
                      pink:isPinkBadge(name)),
                    if(meta.isNotEmpty) Text(meta,
                      style:const TextStyle(color:MsColors.muted,fontSize:11,height:1.15),
                      overflow:TextOverflow.ellipsis,maxLines:1,softWrap:false),
                  ])),
                  Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
                    Row(mainAxisSize:MainAxisSize.min,children:[
                      Text(_pts(row['points']),
                        style:const TextStyle(fontSize:16,fontWeight:FontWeight.w900,height:1.15)),
                      const SizedBox(width:4),
                      if(rank<=3) const Icon(ExpoIcons.trending_up,color:MsColors.green,size:16)]),
                    const Text('pts',style:TextStyle(color:MsColors.muted,fontSize:10.5,height:1.1)),
                  ]),
                ])),
            ]);
          }),
        ])),
      const SizedBox(height:9),
      Container(padding:const EdgeInsets.all(10),
        decoration:BoxDecoration(borderRadius:BorderRadius.circular(15),
          gradient:const LinearGradient(colors:[Color(0xFFFFF6DC),Color(0xFFEAF8EE)]),
          border:Border.all(color:const Color(0xFFDCE8C8))),
        child:Row(children:[
          const Icon(ExpoIcons.bolt_rounded,size:23,color:MsColors.black),
          const SizedBox(width:8),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Stay active to enter the Top 20.',maxLines:1,softWrap:false,overflow:TextOverflow.ellipsis,
              style:TextStyle(fontSize:13.5,fontWeight:FontWeight.w900,color:MsColors.black,height:1.15)),
            SizedBox(height:2),
            Text(data['myPoints']!=null?'Your points: ${data['myPoints']}${data['myRank']!=null?' - Rank ${data['myRank']}':''}${data['inDraw']==true?' - In the Top 20 draw':''}':'Post, comment, like & help classmates to earn points.',maxLines:1,softWrap:false,overflow:TextOverflow.ellipsis,
              style:TextStyle(color:MsColors.muted,fontSize:10.5,height:1.2)),
          ])),
          SizedBox(width:57,height:27,child:Stack(children:[
            for(var i=0;i<3;i++) Positioned(left:i*15.0,child:
              Container(width:27,height:27,
                decoration:BoxDecoration(color:[MsColors.yellow,MsColors.red,MsColors.green][i],shape:BoxShape.circle,
                  border:Border.all(color:Colors.white,width:2)),
                child:i==2
                  ? const Icon(ExpoIcons.bar_chart_rounded,color:Colors.white,size:15)
                  : null)),
          ])),
        ])),
    ]))));
  void showLaunchInfo(){
    showModalBottomSheet(context:context,showDragHandle:true,
      builder:(sheet)=>SafeArea(child:Padding(
        padding:const EdgeInsets.fromLTRB(20,2,20,20),
        child:Column(mainAxisSize:MainAxisSize.min,
          crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('Starts at launch.',
            style:TextStyle(fontSize:21,fontWeight:FontWeight.w900)),
          const SizedBox(height:8),
          const Text('Be active from Day 1. Post, comment, like and help '
            'classmates to earn points. Every week three students in the '
            'Top 20 win \u20a6200 each.',
            style:TextStyle(color:MsColors.muted,height:1.4,fontSize:14,
              fontWeight:FontWeight.w600)),
          const SizedBox(height:16),
          SizedBox(width:double.infinity,child:FilledButton(
            style:FilledButton.styleFrom(backgroundColor:MsColors.black,
              foregroundColor:MsColors.yellow,
              padding:const EdgeInsets.symmetric(vertical:15)),
            onPressed:(){
              Navigator.pop(sheet);
              final ctx=boardKey.currentContext;
              if(ctx!=null) Scrollable.ensureVisible(ctx,
                duration:const Duration(milliseconds:450),
                curve:Curves.easeOut);
            },
            child:const Text('View Top 20',
              style:TextStyle(fontWeight:FontWeight.w900)))),
        ]))));
  }
  Widget _pill(IconData icon,String label)=>Container(
    padding:const EdgeInsets.symmetric(horizontal:6,vertical:6),
    decoration:BoxDecoration(borderRadius:BorderRadius.circular(999),
      border:Border.all(color:Colors.white54)),
    child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
      Icon(icon,color:Colors.white,size:15),const SizedBox(width:5),
      Flexible(child:FittedBox(fit:BoxFit.scaleDown,
        child:Text(label,maxLines:1,softWrap:false,
          style:const TextStyle(color:Colors.white,fontSize:12.5,
            fontWeight:FontWeight.w700))))]));
}

class _LaunchMarkPainter extends CustomPainter {
  @override void paint(Canvas canvas,Size size){
    final p=Paint()..color=MsColors.black..style=PaintingStyle.stroke
      ..strokeWidth=2.2..strokeCap=StrokeCap.round;
    canvas.drawPath(Path()..moveTo(1,size.height-1)
      ..quadraticBezierTo(size.width*0.45,0,size.width-1,1.5),p);
  }
  @override bool shouldRepaint(covariant CustomPainter old)=>false;
}
