
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';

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
  Widget tile(IconData icon,String title,String sub,VoidCallback onTap,{Color? color}) =>
    Card(child:ListTile(leading:Icon(icon,color:color),title:Text(title,style:const TextStyle(fontWeight:FontWeight.w700)),
      subtitle:Text(sub),trailing:const Icon(Icons.chevron_right),onTap:onTap));
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Settings',style:TextStyle(fontWeight:FontWeight.w800))),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      const SectionTitle(title:'Theme'),
      Card(child:Padding(padding:const EdgeInsets.all(12),child:Wrap(spacing:8,children:[
        for(final t in ['dark','light','auto','system'])
          ChoiceChip(label:Text(t[0].toUpperCase()+t.substring(1)),
            selected:settings.themeChoice==t,
            onSelected:(_) async { settings.themeChoice=t; await settings.save(); setState((){}); }),
      ]))),
      const SectionTitle(title:'Account'),
      tile(Icons.lock_outline,'Change password','Update your MiddleSchools password',changePassword),
      const SizedBox(height:10),
      tile(Icons.shield_outlined,'Safety Centre','Block, report and community safety',(){
        Navigator.push(c,MaterialPageRoute(builder:(_)=>const SafetyScreen()));
      }),
      const SizedBox(height:10),
      tile(Icons.support_agent_outlined,'MiddleSchools customer support','Tap to call +2348022686075',() async {
        final uri=Uri.parse('tel:+2348022686075');
        if(await canLaunchUrl(uri)) { await launchUrl(uri); }
        else if(c.mounted) snack(c,'Call +2348022686075');
      }),
      const SectionTitle(title:'Storage and data'),
      Card(child:Column(children:[
        ListTile(leading:const Icon(Icons.storage_outlined),
          title:const Text('Storage used by app cache',style:TextStyle(fontWeight:FontWeight.w700)),
          subtitle:Text(loadingCache?'Measuring...':fmt(cacheBytes))),
        ListTile(leading:const Icon(Icons.cleaning_services_outlined,color:MsColors.green),
          title:const Text('Free up storage',style:TextStyle(fontWeight:FontWeight.w700)),
          subtitle:const Text('Clear cache only. Account and chats stay safe.'),
          onTap:freeStorage),
        ListTile(leading:const Icon(Icons.backup_outlined),
          title:const Text('Chats backup',style:TextStyle(fontWeight:FontWeight.w700)),
          subtitle:const Text('Export chat list backup to this phone'),
          onTap:exportBackup),
      ])),
      const SizedBox(height:10),
      Card(child:Column(children:[
        SwitchListTile(title:const Text('Data Saver',style:TextStyle(fontWeight:FontWeight.w700)),
          subtitle:const Text('Small images first, delta sync, pagination'),
          value:settings.dataSaver,
          onChanged:(v) async { settings.dataSaver=v; await settings.save(); setState((){}); }),
        SwitchListTile(title:const Text('Video autoplay on mobile data',style:TextStyle(fontWeight:FontWeight.w700)),
          subtitle:const Text('Autoplay stays on, compressed low quality start'),
          value:settings.videoAutoplayMobileData,
          onChanged:(v) async { settings.videoAutoplayMobileData=v; await settings.save(); setState((){}); }),
        SwitchListTile(title:const Text('Save media to gallery',style:TextStyle(fontWeight:FontWeight.w700)),
          subtitle:const Text('Off keeps media in app cache only'),
          value:settings.saveToGallery,
          onChanged:(v) async { settings.saveToGallery=v; await settings.save(); setState((){}); }),
        Padding(padding:const EdgeInsets.fromLTRB(16,4,16,14),child:Column(
          crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Text('Media auto-download',style:TextStyle(fontWeight:FontWeight.w700)),
            const SizedBox(height:8),
            Wrap(spacing:8,children:[
              for(final t in ['wifi','mobile','never'])
                ChoiceChip(label:Text(t=='wifi'?'Wi-Fi only':t=='mobile'?'Mobile data':'Never'),
                  selected:settings.autoDownload==t,
                  onSelected:(_) async { settings.autoDownload=t; await settings.save(); setState((){}); }),
            ]),
          ])),
      ])),
      const SectionTitle(title:'Danger zone'),
      tile(Icons.delete_forever_outlined,'Delete account','Permanently delete your account',deleteAccount,color:MsColors.red),
      const SizedBox(height:18),
      FilledButton(onPressed:() async {
        await ApiClient.instance.logout();
        widget.onSignedOut();
      },child:const Text('Logout')),
    ]));
}
class SafetyScreen extends StatelessWidget {
  const SafetyScreen({super.key});
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Safety Centre',style:TextStyle(fontWeight:FontWeight.w800))),
    body:ListView(padding:const EdgeInsets.all(16),children:const [
      Card(child:Padding(padding:EdgeInsets.all(16),child:Text(
        'MiddleSchools is for secondary school students. No nudity anywhere. No bullying, harassment, exam malpractice or unsafe content.\n\n'
        'Use long press on a post, comment or chat to report or block. Reports go to the admins, Zenas and the official MiddleSchools account.\n\n'
        'Never share your password. Admins will never ask for it. If anything makes you unsafe, tell a teacher or parent and call MiddleSchools customer support on +2348022686075.',
        style:TextStyle(height:1.45)))),
    ]));
}
class CommunityStandardsScreen extends StatelessWidget {
  const CommunityStandardsScreen({super.key});
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Community Standards',style:TextStyle(fontWeight:FontWeight.w800))),
    body:ListView(padding:const EdgeInsets.all(16),children:const [
      Card(child:Padding(padding:EdgeInsets.all(16),child:Text(
        'Be kind and respectful. No nudity, sexual content, bullying, hate, violence, gambling, drugs, scams or exam malpractice expo.\n\n'
        'Posts, stories, comments and messages that break these standards can be removed. Accounts can be banned.\n\n'
        'Advertisements appear inside the Sponsored card in the feed, never as a popup. School-safe advertising only.',
        style:TextStyle(height:1.45)))),
    ]));
}
