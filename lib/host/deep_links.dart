import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';
import '../features/post/post_card.dart';
import '../features/profile/profile_screen.dart';

/// Android App Links (Zenas approved 2027-01-02): a
/// middleschools.pages.dev link opens this app when installed,
/// else the PWA. Existing link formats only, audited in code:
/// /invite/@username, /p/<share-code>, /u/@username, ?clubpost=<id>.
class MsDeepLink {
  final String kind; final String value;
  const MsDeepLink(this.kind,this.value);
}
MsDeepLink? msParseDeepLink(String? raw){
  if(raw==null||raw.isEmpty) return null;
  final uri=Uri.tryParse(raw); if(uri==null) return null;
  if(uri.scheme!='https'||uri.host!='middleschools.pages.dev') return null;
  final club=uri.queryParameters['clubpost'];
  if(club!=null&&club.isNotEmpty) return MsDeepLink('post',club);
  final seg=uri.pathSegments;
  if(seg.length==2&&seg[0]=='invite'){
    final u=seg[1].replaceFirst('@','').toLowerCase();
    if(RegExp(r'^[a-z0-9.]+$').hasMatch(u)) return MsDeepLink('invite',u);
  }
  if(seg.length==2&&seg[0]=='u'){
    final u=seg[1].replaceFirst('@','').toLowerCase();
    if(RegExp(r'^[a-z0-9.]+$').hasMatch(u)) return MsDeepLink('profile',u);
  }
  if(seg.length==2&&seg[0]=='p'&&RegExp(r'^[a-z0-9-]+$').hasMatch(seg[1]))
    return MsDeepLink('post',seg[1]);
  return const MsDeepLink('home','');
}
class MsDeepLinks {
  static const _ch=MethodChannel('middleschools/deep_links');
  static bool _started=false;
  static Future<void> start(void Function() onLink) async {
    if(_started) return; _started=true;
    _ch.setMethodCallHandler((call) async {
      if(call.method=='onLink'){ await save('${call.arguments??''}'); onLink(); }
    });
    try{ final initial=await _ch.invokeMethod<String>('getInitialLink');
      if(initial!=null) await save(initial); }catch(_){}
  }
  static Future<void> save(String raw) async {
    final link=msParseDeepLink(raw); if(link==null) return;
    final p=await SharedPreferences.getInstance();
    await p.setString('ms_deep_link',raw);
    if(link.kind=='invite') await p.setString('ms_ref',link.value);
  }
  static Future<String?> inviteRef() async =>
    (await SharedPreferences.getInstance()).getString('ms_ref');
  static Future<void> clearInviteRef() async =>
    (await SharedPreferences.getInstance()).remove('ms_ref');
  /// Call only when signed in and navigator ready. Logged-out
  /// links stay pending and open after login/signup.
  static Future<void> openPending(GlobalKey<NavigatorState> nav) async {
    if(!ApiClient.instance.signedIn) return;
    final p=await SharedPreferences.getInstance();
    final raw=p.getString('ms_deep_link'); if(raw==null) return;
    await p.remove('ms_deep_link');
    final link=msParseDeepLink(raw); if(link==null||link.kind=='home') return;
    final ctx=nav.currentContext; if(ctx==null) return;
    try{
      if(link.kind=='profile'||link.kind=='invite'){
        final r=await ApiClient.instance.getJson('/api/users/by-username/${link.value}') as Map;
        if(ctx.mounted) Navigator.push(ctx,MaterialPageRoute(builder:(_)=>
          UserProfileScreen(userId:'${r['id']}',name:'${r['name']??''}')));
      } else if(link.kind=='post'){
        var id=link.value;
        if(!id.contains('-')){
          final r=await ApiClient.instance.getJson('/api/posts/by-code/$id') as Map;
          id='${r['id']}';
        }
        if(ctx.mounted) Navigator.push(ctx,MaterialPageRoute(builder:(_)=>
          CommentsScreen(postId:id)));
      }
    }catch(_){ /* unknown/deleted target: safe Home, no crash */ }
  }
}
