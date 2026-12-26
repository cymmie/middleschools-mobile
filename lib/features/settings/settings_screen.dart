
import 'dart:convert';
import '../../host/expo_icons.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../menu/menu_screens.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback onSignedOut;
  const SettingsScreen({super.key, required this.onSignedOut});
  @override State<SettingsScreen> createState()=>_SettingsScreenState();
}
class _SettingsScreenState extends State<SettingsScreen> {
  final settings=AppSettings.instance;
  int cacheBytes=0; bool loadingCache=true;
  @override void initState(){super.initState();measureCache();}
  Future<Directory> cacheDir() async {
    final d=await getTemporaryDirectory();
    return Directory('${d.path}/ms_cache');
  }
  Future<void> measureCache() async {
    var total=0;
    try{
      final p=await SharedPreferences.getInstance();
      for(final k in p.getKeys()){ total += '${p.get(k)}'.length; }
      final dir=await cacheDir();
      if(await dir.exists()){
        await for(final f in dir.list(recursive:true)){
          if(f is File) total += await f.length();
        }
      }
    }catch(_){}
    if(mounted) setState((){cacheBytes=total;loadingCache=false;});
  }
  String fmt(int b)=> b<1024?'$b B':b<1024*1024?'${(b/1024).toStringAsFixed(1)} KB':'${(b/1024/1024).toStringAsFixed(2)} MB';
  Future<void> freeStorage() async {
    final dir=await cacheDir();
    if(await dir.exists()) await dir.delete(recursive:true);
    final p=await SharedPreferences.getInstance();
    for(final k in p.getKeys().toList()){
      if(k.startsWith('cache_')||k=='sync_last') await p.remove(k);
    }
    await measureCache();
    if(mounted) snack(context,'Cache cleared. Your account and chats are safe.');
  }
  Future<void> exportBackup() async {
    try{
      final chats=await ApiClient.instance.getJson('/api/chats/list');
      final dir=await getApplicationDocumentsDirectory();
      final file=File('${dir.path}/middleschools-chats-backup.json');
      await file.writeAsString(jsonEncode({'exportedAt':DateTime.now().toIso8601String(),
        'user':ApiClient.instance.user,'chats':chats,
        'note':'Encrypted message bodies stay encrypted. This backup lists your chats and groups.'}));
      if(mounted) snack(context,'Backup saved on this phone: ${file.path}');
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> changePassword() async {
    final cur=TextEditingController(); final next=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Change password'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:cur,obscureText:true,decoration:const InputDecoration(labelText:'Current password')),
        const SizedBox(height:10),
        TextField(controller:next,obscureText:true,decoration:const InputDecoration(labelText:'New password, at least 6 characters')),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Change'))]));
    if(ok!=true) return;
    try{
      await ApiClient.instance.postJson('/api/settings/password',
        {'currentPassword':cur.text,'newPassword':next.text});
      if(mounted) snack(context,'Password changed');
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Future<void> deleteAccount() async {
    final pw=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Delete account'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('This deletes your account, posts, messages and friendships. This cannot be undone.'),
        const SizedBox(height:10),
        TextField(controller:pw,obscureText:true,decoration:const InputDecoration(labelText:'Your password')),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(style:FilledButton.styleFrom(backgroundColor:MsColors.red),
          onPressed:()=>Navigator.pop(c,true),child:const Text('Delete'))]));
    if(ok!=true) return;
    try{
      await ApiClient.instance.postJson('/api/settings/delete-account',{'password':pw.text});
      await ApiClient.instance.logout();
      widget.onSignedOut();
    }catch(e){ if(mounted) snack(context,'$e'); }
  }
  Widget row(IconData icon,String title,String sub,VoidCallback? onTap,
      {Color? color,Widget? trailing,bool danger=false})=>InkWell(
    onTap:onTap,
    child:Padding(padding:const EdgeInsets.symmetric(horizontal:15,vertical:13),
      child:Row(children:[
        Container(width:44,height:44,decoration:BoxDecoration(
          color:(color??MsColors.yellow).withValues(alpha:0.24),
          borderRadius:BorderRadius.circular(13)),
          child:Icon(icon,color:danger?MsColors.red:MsColors.black,size:22)),
        const SizedBox(width:14),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(title,style:TextStyle(fontWeight:FontWeight.w900,fontSize:15.5,
            color:danger?MsColors.red:null)),
          const SizedBox(height:2),
          Text(sub,style:const TextStyle(color:MsColors.muted,fontSize:12.5)),
        ])),
        const SizedBox(width:8),
        trailing??const Icon(ExpoIcons.chevron_right_rounded,color:MsColors.muted),
      ])));
  Widget divider()=>const Divider(height:1,indent:73,endIndent:15,color:MsColors.line);
  Widget gap()=>const SizedBox(height:12);
  @override Widget build(BuildContext c){
    final me=ApiClient.instance.user??{};
    final premium=me['premium']==true||me['verified']==true;
    return Scaffold(
    appBar:AppBar(
      leading:IconButton(icon:const Icon(ExpoIcons.arrow_back_ios_new,size:20),
        onPressed:()=>Navigator.maybePop(c)),
      title:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Settings',style:TextStyle(fontWeight:FontWeight.w900,fontSize:26)),
        Container(width:42,height:3,color:MsColors.yellow),
      ]),
      actions:[Padding(padding:const EdgeInsets.only(right:14),
        child:MsIconButton(icon:ExpoIcons.settings_outlined,
          onTap:()=>snack(c,'Settings')))]),
    body:ListView(padding:const EdgeInsets.fromLTRB(16,10,16,24),children:[
      MsCard(padding:EdgeInsets.zero,child:ListTile(
        contentPadding:const EdgeInsets.symmetric(horizontal:15,vertical:8),
        leading:MsAvatar(name:ApiClient.instance.myName,
          imageUrl:'${me['avatar'] ?? ''}',radius:27),
        title:Row(children:[Flexible(child:Text(ApiClient.instance.myName,
          style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17),
          overflow:TextOverflow.ellipsis)),
          if(hasVerifiedBadge(me)) ...[const SizedBox(width:5),
            Icon(ExpoIcons.verified,size:17,
              color:isPinkBadge(ApiClient.instance.myName)
                ?MsColors.pink:const Color(0xFF1D9BF0))]]),
        subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('${me['school'] ?? 'Student'} - ${me['class_level'] ?? me['classLevel'] ?? ''}',
            style:const TextStyle(color:MsColors.muted,fontSize:12)),
          const SizedBox(height:4),
          Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
            decoration:BoxDecoration(color:const Color(0xFFFFF3C4),
              borderRadius:BorderRadius.circular(8)),
            child:Row(mainAxisSize:MainAxisSize.min,children:[
              const Icon(ExpoIcons.workspace_premium_rounded,size:14,color:MsColors.black),
              const SizedBox(width:4),
              Text(premium?'Premium Plan':'Free Plan',
                style:const TextStyle(fontSize:11,fontWeight:FontWeight.w900,
                  color:MsColors.black))])),
        ]),
        trailing:const CircleAvatar(backgroundColor:MsColors.black,radius:17,
          child:Icon(ExpoIcons.chevron_right,color:Colors.white,size:19)),
        onTap:()=>Navigator.maybePop(c))),
      gap(),
      MsCard(padding:EdgeInsets.zero,child:Column(children:[
      row(settings.themeChoice=='dark'?ExpoIcons.dark_mode_outlined
          :settings.themeChoice=='light'?ExpoIcons.light_mode_outlined
          :ExpoIcons.brightness_auto_outlined,
        'Theme','Appearance for the app',() async {
        await settings.cycleTheme(); if(mounted) setState((){});
      },trailing:const Icon(ExpoIcons.swap_horiz_rounded,color:MsColors.muted)),
      divider(),
      row(ExpoIcons.workspace_premium_outlined,'MiddleSchools Premium',
        premium?'Premium active - blue badge, calls & stickers'
          :'Blue badge, calls & stickers - ₦1,000 / 30 days',(){
        Navigator.push(c,MaterialPageRoute(builder:(_)=>const PremiumScreen()));
      },color:MsColors.yellow),
      divider(),
      row(ExpoIcons.lock_outline,'Change Password','Update your account password',
        changePassword,color:MsColors.green),
      divider(),
      row(ExpoIcons.shield_outlined,'Privacy','Control who can see you',(){
        Navigator.push(c,MaterialPageRoute(builder:(_)=>const SafetyScreen()));
      }),
      divider(),
      row(ExpoIcons.notifications_none,'Notifications','Messages, updates & reminders',null,
        color:MsColors.green,
        trailing:Switch(value:settings.notifications,activeThumbColor:Colors.white,
          activeTrackColor:MsColors.green,inactiveTrackColor:const Color(0xFFE3E3E0),
          inactiveThumbColor:Colors.white,onChanged:(v) async {settings.notifications=v;await settings.save();setState((){});})),
      divider(),
      row(ExpoIcons.storage_outlined,'Storage and Data',
        '${loadingCache?'Measuring':fmt(cacheBytes)} used - Manage cache',(){
        Navigator.push(c,MaterialPageRoute(builder:(_)=>StorageDataScreen(
          cacheBytes:cacheBytes,fmt:fmt,onClear:freeStorage,onBackup:exportBackup)));
      },color:MsColors.green),
      divider(),
      row(ExpoIcons.cloud_upload_outlined,'Chats Backup','Export backup to this phone',
        exportBackup),
      divider(),
      row(ExpoIcons.download_outlined,'Media Auto Download','Photos, videos & documents',null,
        color:MsColors.green,
        trailing:Switch(value:settings.autoDownload!='never',
          activeThumbColor:Colors.white,activeTrackColor:MsColors.green,inactiveTrackColor:const Color(0xFFE3E3E0),
          inactiveThumbColor:Colors.white,onChanged:(v) async {settings.autoDownload=v?'wifi':'never';
            await settings.save();setState((){});})),
      divider(),
      row(ExpoIcons.shield_outlined,'Safety Centre','Report, block & safety tools',(){
        Navigator.push(c,MaterialPageRoute(builder:(_)=>const SafetyScreen()));
      },color:MsColors.green),
      divider(),
      row(ExpoIcons.groups_outlined,'Community Standards','Rules for a safe community',(){
        Navigator.push(c,MaterialPageRoute(builder:(_)=>const CommunityStandardsScreen()));
      }),
      divider(),
      row(ExpoIcons.headset_mic_outlined,'Customer Support','Help centre & FAQs',() async {
        final uri=Uri.parse('tel:+2348022686075');
        if(await canLaunchUrl(uri)) { await launchUrl(uri); }
        else if(c.mounted) snack(c,'Call +2348022686075');
      },trailing:Row(mainAxisSize:MainAxisSize.min,children:[
        const Icon(ExpoIcons.chevron_right,color:MsColors.muted),const SizedBox(width:6),
        Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:4),
          decoration:BoxDecoration(color:MsColors.yellow,borderRadius:BorderRadius.circular(12)),
          child:const Text('24/7',style:TextStyle(fontWeight:FontWeight.w900,fontSize:11))),
      ])),
      ])),
      gap(),
      Container(decoration:msCardDecoration(c,radius:20,
          color:const Color(0xFFFFF1F1)).copyWith(
          border:Border.all(color:const Color(0xFFFFC9C9))),
        child:row(ExpoIcons.delete_outline,'Delete Account','Permanently remove your account',
        deleteAccount,color:MsColors.red,danger:true)),
      const SizedBox(height:16),
      SizedBox(height:56,child:FilledButton(onPressed:() async {
          await ApiClient.instance.logout(); widget.onSignedOut();
        },style:FilledButton.styleFrom(backgroundColor:MsColors.black,
          foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(horizontal:18),
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(15))),
        child:const Row(children:[
          Icon(ExpoIcons.logout_rounded,size:21),Spacer(),
          Text('Logout',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
          Spacer(),Icon(ExpoIcons.arrow_forward_rounded,size:21)]))),
      const SizedBox(height:18),
      const Center(child:Text('MiddleSchools\nVersion 0.3.14',textAlign:TextAlign.center,
        style:TextStyle(color:MsColors.muted,fontSize:12))),
    ]));
  }
}
class StorageDataScreen extends StatefulWidget {
  final int cacheBytes; final String Function(int) fmt;
  final Future<void> Function() onClear; final Future<void> Function() onBackup;
  const StorageDataScreen({super.key,required this.cacheBytes,required this.fmt,
    required this.onClear,required this.onBackup});
  @override State<StorageDataScreen> createState()=>_StorageDataScreenState();
}
class _StorageDataScreenState extends State<StorageDataScreen> {
  final settings=AppSettings.instance;
  Map<String,int> cats={'Media':0,'Chats':0,'Documents':0,'Voice Notes':0,'Other':0};
  @override void initState(){super.initState();scan();}
  Future<void> scan() async {
    final next={'Media':0,'Chats':0,'Documents':0,'Voice Notes':0,'Other':widget.cacheBytes};
    try{
      for(final dir in [await getApplicationDocumentsDirectory(),await getTemporaryDirectory()]){
        if(!await dir.exists()) continue;
        await for(final f in dir.list(recursive:true)){
          if(f is! File) continue;
          final n=f.path.toLowerCase(); final len=await f.length();
          if(RegExp(r'\.(jpg|jpeg|png|webp|mp4|mov)$').hasMatch(n)) next['Media']=next['Media']!+len;
          else if(n.contains('backup')||n.endsWith('.json')) next['Chats']=next['Chats']!+len;
          else if(RegExp(r'\.(pdf|doc|docx|txt)$').hasMatch(n)) next['Documents']=next['Documents']!+len;
          else if(RegExp(r'\.(mp3|m4a|ogg|wav)$').hasMatch(n)) next['Voice Notes']=next['Voice Notes']!+len;
        }
      }
    }catch(_){}
    if(mounted) setState(()=>cats=next);
  }
  int get total=>cats.values.fold(0,(a,b)=>a+b);
  Widget toggle(IconData icon,String title,String sub,bool value,
      ValueChanged<bool> onChanged,{Color? color})=>Padding(
    padding:const EdgeInsets.symmetric(horizontal:15,vertical:12),
    child:Row(children:[
      Container(width:44,height:44,decoration:BoxDecoration(
        color:(color??MsColors.yellow).withValues(alpha:0.24),
        borderRadius:BorderRadius.circular(13)),
        child:Icon(icon,color:MsColors.black,size:22)),
      const SizedBox(width:14),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(title,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:15)),
        const SizedBox(height:2),
        Text(sub,style:const TextStyle(color:MsColors.muted,fontSize:12.5)),
      ])),
      Switch(value:value,activeThumbColor:Colors.white,
        activeTrackColor:MsColors.green,
        inactiveTrackColor:const Color(0xFFE3E3E0),
        inactiveThumbColor:Colors.white,onChanged:onChanged),
    ]));
  Widget divider()=>const Divider(height:1,indent:73,endIndent:15,color:MsColors.line);
  @override Widget build(BuildContext c){
    final colors=[MsColors.yellow,MsColors.red,MsColors.green,MsColors.black,Colors.grey];
    return Scaffold(
      appBar:AppBar(toolbarHeight:76,
        leading:IconButton(icon:const Icon(ExpoIcons.arrow_back_rounded),
          onPressed:()=>Navigator.maybePop(c)),
        title:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const MsLogo(),
          const SizedBox(height:5),
          const Text('Storage and Data',
            style:TextStyle(fontWeight:FontWeight.w900,fontSize:23,letterSpacing:-0.5)),
          const Text('Manage storage, downloads & data usage',
            style:TextStyle(color:MsColors.muted,fontSize:12)),
        ]),
        actions:[PopupMenuButton<String>(itemBuilder:(_)=>[
          const PopupMenuItem(value:'clear',child:Text('Clear cache'))],
          onSelected:(_) async {await widget.onClear();await scan();})]),
      body:ListView(padding:const EdgeInsets.fromLTRB(16,8,16,24),children:[
        MsCard(padding:const EdgeInsets.all(18),child:Column(children:[
          Row(children:[
            SizedBox(width:142,height:142,child:Stack(alignment:Alignment.center,children:[
              CustomPaint(size:const Size(142,142),
                painter:_DonutPainter(cats.values.toList(),colors)),
              Column(mainAxisSize:MainAxisSize.min,children:[
                Text(widget.fmt(total),style:const TextStyle(
                  fontSize:24,fontWeight:FontWeight.w900)),
                const Text('used by MiddleSchools',
                  style:TextStyle(color:MsColors.muted,fontSize:11)),
              ]),
            ])),
            const SizedBox(width:18),
            Expanded(child:Column(children:[
              for(var i=0;i<cats.length;i++) Padding(
                padding:const EdgeInsets.symmetric(vertical:5),
                child:Row(children:[
                  Container(width:9,height:9,decoration:BoxDecoration(
                    color:colors[i],shape:BoxShape.circle)),
                  const SizedBox(width:8),
                  Expanded(child:Text(cats.keys.elementAt(i))),
                  Text(widget.fmt(cats.values.elementAt(i)),
                    style:const TextStyle(fontWeight:FontWeight.w700)),
                ])),
            ])),
          ]),
          const SizedBox(height:16),
          ClipRRect(borderRadius:BorderRadius.circular(6),
            child:Row(children:[for(var i=0;i<cats.length;i++)
              Expanded(flex:total==0?1:(cats.values.elementAt(i)*100~/total)+1,
                child:Container(height:9,color:colors[i]))])),
        ])),
        const SizedBox(height:12),
        MsCard(padding:EdgeInsets.zero,child:Column(children:[
        ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:15,vertical:5),
          leading:Container(width:44,height:44,decoration:BoxDecoration(
            color:const Color(0xFFFFE1E1),borderRadius:BorderRadius.circular(13)),
            child:const Icon(ExpoIcons.cleaning_services_outlined,color:MsColors.red)),
          title:const Text('Free Up Storage',style:TextStyle(fontWeight:FontWeight.w800)),
          subtitle:const Text('Review large files and chats to free space',
            style:TextStyle(color:MsColors.muted,fontSize:12)),
          trailing:Row(mainAxisSize:MainAxisSize.min,children:[
            Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:4),
              decoration:BoxDecoration(color:const Color(0xFFFFF3C4),
                borderRadius:BorderRadius.circular(8)),
              child:Text(widget.fmt(widget.cacheBytes),
                style:const TextStyle(fontWeight:FontWeight.w800,fontSize:11))),
            const Icon(ExpoIcons.chevron_right,color:MsColors.muted)]),
          onTap:() async {await widget.onClear();await scan();}),
        divider(),
        ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:15,vertical:5),
          leading:Container(width:44,height:44,decoration:BoxDecoration(
            color:MsColors.black,borderRadius:BorderRadius.circular(13)),
            child:const Icon(ExpoIcons.cloud_upload_outlined,color:Colors.white)),
          title:const Text('Chats Backup',style:TextStyle(fontWeight:FontWeight.w800)),
          subtitle:const Text('Export chat backup to this phone',
            style:TextStyle(color:MsColors.muted,fontSize:12)),
          trailing:const Icon(ExpoIcons.chevron_right,color:MsColors.muted),
          onTap:widget.onBackup),
        ])),
        const SizedBox(height:18),
        Row(children:[const Expanded(child:Text('Media Auto Download',
          style:TextStyle(fontWeight:FontWeight.w900,fontSize:16))),
          Container(padding:const EdgeInsets.symmetric(horizontal:9,vertical:4),
            decoration:BoxDecoration(color:MsColors.grey,borderRadius:BorderRadius.circular(9)),
            child:Text(settings.autoDownload=='wifi'?'When on Wi-Fi'
              :settings.autoDownload=='mobile'?'Wi-Fi & data':'Never',
              style:const TextStyle(fontSize:11,color:MsColors.muted)))]),
        const SizedBox(height:10),
        MsCard(padding:EdgeInsets.zero,child:Column(children:[
        toggle(ExpoIcons.wifi,'On Wi-Fi','Auto-download on Wi-Fi',
          settings.autoDownload=='wifi'||settings.autoDownload=='mobile',
          (v) async {settings.autoDownload=v?'wifi':'never';await settings.save();setState((){});}),
        divider(),
        toggle(ExpoIcons.signal_cellular_alt,'On Mobile Data','Auto-download on mobile data',
          settings.autoDownload=='mobile',
          (v) async {settings.autoDownload=v?'mobile':'wifi';await settings.save();setState((){});},
          color:MsColors.green),
        divider(),
        toggle(ExpoIcons.block_outlined,'Never',"Don't auto-download media",
          settings.autoDownload=='never',
          (v) async {settings.autoDownload=v?'never':'wifi';await settings.save();setState((){});},
          color:Colors.grey),
        ])),
        const SizedBox(height:14),
        MsCard(padding:EdgeInsets.zero,child:Column(children:[
        toggle(ExpoIcons.photo_outlined,'Save to Gallery','Save received media to device gallery',
          settings.saveToGallery,
          (v) async {settings.saveToGallery=v;await settings.save();setState((){});}),
        divider(),
        toggle(ExpoIcons.data_saver_on_outlined,'Data Saver','Reduce data usage for calls & media',
          settings.dataSaver,
          (v) async {settings.dataSaver=v;await settings.save();setState((){});},
          color:Colors.grey),
        divider(),
        toggle(ExpoIcons.play_circle_outline,'Video Autoplay on Mobile Data',
          'Autoplay videos when using mobile data',settings.videoAutoplayMobileData,
          (v) async {settings.videoAutoplayMobileData=v;await settings.save();setState((){});},
          color:MsColors.red),
        ])),
        const SizedBox(height:14),
        MsCard(padding:EdgeInsets.zero,child:Column(children:[
          ListTile(leading:const Icon(ExpoIcons.layers_outlined),
            title:const Text('Cache Size',style:TextStyle(fontWeight:FontWeight.w800)),
            subtitle:const Text('Temporary files from MiddleSchools',
              style:TextStyle(color:MsColors.muted,fontSize:12)),
            trailing:Text(widget.fmt(widget.cacheBytes),
              style:const TextStyle(fontWeight:FontWeight.w800))),
          Padding(padding:const EdgeInsets.fromLTRB(14,0,14,14),
            child:FilledButton.icon(onPressed:() async {
                await widget.onClear();await scan();},
              icon:const Icon(ExpoIcons.delete_outline),label:const Text('Clear Cache'),
              style:FilledButton.styleFrom(backgroundColor:const Color(0xFFFFE1E1),
                foregroundColor:MsColors.red,minimumSize:const Size.fromHeight(48),
                shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))))),
        ])),
        const SizedBox(height:16),
        const Center(child:Text('MiddleSchools v0.3.14 - Storage & Data',
          style:TextStyle(color:MsColors.muted,fontSize:12))),
      ]));
  }
}
class _DonutPainter extends CustomPainter {
  final List<int> values; final List<Color> colors;
  _DonutPainter(this.values,this.colors);
  @override void paint(Canvas canvas,Size size){
    final total=values.fold<int>(0,(a,b)=>a+b);
    var start=-1.57;
    final rect=Offset.zero&size;
    if(total==0){
      canvas.drawArc(rect.deflate(13),0,6.283,false,Paint()
        ..color=Colors.grey.shade300..style=PaintingStyle.stroke..strokeWidth=24);
      return;
    }
    for(var i=0;i<values.length;i++){
      final sweep=values[i]/total*6.283;
      if(sweep>0) canvas.drawArc(rect.deflate(13),start,sweep,false,Paint()
        ..color=colors[i]..style=PaintingStyle.stroke..strokeWidth=24);
      start+=sweep;
    }
  }
  @override bool shouldRepaint(covariant _DonutPainter old)=>old.values!=values;
}
class SafetyScreen extends StatelessWidget {
  const SafetyScreen({super.key});
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Safety Centre',style:TextStyle(fontWeight:FontWeight.w800))),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      MsCard(padding:const EdgeInsets.all(18),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
        Container(width:52,height:52,decoration:BoxDecoration(
          color:MsColors.green.withValues(alpha:0.20),
          borderRadius:BorderRadius.circular(15)),
          child:const Icon(ExpoIcons.shield_outlined,size:28,color:MsColors.black)),
        const SizedBox(height:14),
        const Text(
        'MiddleSchools is for secondary school students. No nudity anywhere. No bullying, harassment, exam malpractice or unsafe content.\n\n'
        'Use long press on a post, comment or chat to report or block. Reports go to the admins, Zenas and the official MiddleSchools account.\n\n'
        'Never share your password. Admins will never ask for it. If anything makes you unsafe, tell a teacher or parent and call MiddleSchools customer support on +2348022686075.',
        style:TextStyle(height:1.5,fontSize:15)),
      ])),
    ]));
}
class CommunityStandardsScreen extends StatelessWidget {
  const CommunityStandardsScreen({super.key});
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Community Standards',style:TextStyle(fontWeight:FontWeight.w800))),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      MsCard(padding:const EdgeInsets.all(18),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
        Container(width:52,height:52,decoration:BoxDecoration(
          color:MsColors.yellow.withValues(alpha:0.28),
          borderRadius:BorderRadius.circular(15)),
          child:const Icon(ExpoIcons.groups_outlined,size:28,color:MsColors.black)),
        const SizedBox(height:14),
        const Text(
        'Be kind and respectful. No nudity, sexual content, bullying, hate, violence, gambling, drugs, scams or exam malpractice expo.\n\n'
        'Posts, stories, comments and messages that break these standards can be removed. Accounts can be banned.\n\n'
        'Advertisements appear inside the Sponsored card in the feed, never as a popup. School-safe advertising only.',
        style:TextStyle(height:1.5,fontSize:15)),
      ])),
    ]));
}
