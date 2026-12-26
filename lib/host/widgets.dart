
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api_client.dart';
import 'theme.dart';

class MsAvatar extends StatelessWidget {
  final String name; final String? imageUrl; final double radius; final bool online;
  const MsAvatar({super.key, required this.name, this.imageUrl, this.radius=22, this.online=false});
  @override Widget build(BuildContext c) {
    final url = ApiClient.instance.mediaUrl(imageUrl);
    return Stack(children:[
      CircleAvatar(radius:radius, backgroundColor:MsColors.yellow,
        backgroundImage: url.isEmpty ? null : NetworkImage(url),
        child: url.isEmpty ? Text(name.trim().isEmpty?'M':name.trim()[0].toUpperCase(),
          style:TextStyle(color:MsColors.black,fontWeight:FontWeight.w800,fontSize:radius*0.8)) : null),
      if (online) Positioned(right:0,bottom:0,child:Container(width:12,height:12,
        decoration:BoxDecoration(color:MsColors.green,shape:BoxShape.circle,
          border:Border.all(color:Colors.white,width:2)))),
    ]);
  }
}
/// Verified badges exactly like PWA: pink only Zenas Ayansipe,
/// MiddleSchools, MiddleSchools Premium, Promote, MiddleSchools
/// Assistant. Blue paid premium buyers and Mercy free.
const pinkBadgeNames={'Zenas Ayansipe','MiddleSchools',
  'MiddleSchools Premium','Promote','MiddleSchools Assistant'};
bool isPinkBadge(String name)=>pinkBadgeNames.contains(name.trim());
bool hasVerifiedBadge(Map u){
  final name='${u['name'] ?? ''}'.trim();
  if(isPinkBadge(name)||name=='Ogunyinka Mercy') return true;
  final until=u['verifiedUntil']??u['verified_until'];
  if(until is num&&until>DateTime.now().millisecondsSinceEpoch) return true;
  return u['verified']==true||u['badge']!=null;
}
class VerifiedName extends StatelessWidget {
  final String name; final bool badge; final bool pink; final double size;
  const VerifiedName({super.key, required this.name, this.badge=false, this.pink=false, this.size=16});
  @override Widget build(BuildContext c) => Row(mainAxisSize:MainAxisSize.min,children:[
    Flexible(child:Text(name,overflow:TextOverflow.ellipsis,
      style:TextStyle(fontWeight:FontWeight.w800,fontSize:size))),
    if (badge) ...[const SizedBox(width:4),
      Icon(Icons.verified,size:size,color:pink?MsColors.pink:const Color(0xFF1D9BF0))],
  ]);
}
class SectionTitle extends StatelessWidget {
  final String title;
  const SectionTitle({super.key, required this.title});
  @override Widget build(BuildContext c) => Padding(padding:const EdgeInsets.only(top:18,bottom:10),
    child:Text(title,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800)));
}
class LoadState extends StatelessWidget {
  final bool loading; final String? error; final VoidCallback onRetry; final String emptyText; final bool empty;
  const LoadState({super.key, required this.loading, this.error, required this.onRetry,
    this.empty=false, this.emptyText='Nothing here yet.'});
  @override Widget build(BuildContext c) {
    if (loading) return const Padding(padding:EdgeInsets.all(40),child:Center(child:CircularProgressIndicator(color:MsColors.black)));
    if (error != null) return Padding(padding:const EdgeInsets.all(24),child:Column(children:[
      const Icon(Icons.cloud_off_outlined,size:40,color:MsColors.muted),const SizedBox(height:10),
      Text(error!,textAlign:TextAlign.center),const SizedBox(height:12),
      FilledButton(onPressed:onRetry,child:const Text('Try again'))]));
    if (empty) return Padding(padding:const EdgeInsets.all(32),
      child:Center(child:Text(emptyText,style:const TextStyle(color:MsColors.muted))));
    return const SizedBox.shrink();
  }
}
void snack(BuildContext c, String msg) =>
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content:Text(msg)));

/// Long-press actions. Every action shown is wired to a real handler
/// supplied by the owning feature; unsupported actions are not shown.
Future<void> showActionSheet(BuildContext context, List<(IconData,String,Future<void> Function())> actions) {
  return showModalBottomSheet<void>(context:context,showDragHandle:true,
    builder:(sheet)=>SafeArea(child:ListView(shrinkWrap:true,children:[
      for (final a in actions)
        ListTile(leading:Icon(a.$1),title:Text(a.$2),onTap:() async {
          Navigator.pop(sheet); await a.$3();
        }),
    ])));
}
Future<void> copyText(BuildContext c, String text) async {
  await Clipboard.setData(ClipboardData(text:text));
  if (c.mounted) snack(c,'Copied');
}
String timeAgo(dynamic ms) {
  final t = ms is num ? ms.toInt() : int.tryParse('${ms ?? ''}') ?? 0;
  if (t == 0) return '';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(t));
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  return '${d.inDays}d';
}

/// Bottom navigation shown on pushed approved sections, exact order
/// Home, School, Class, Chats, Profile. Tapping returns to the shell
/// on that tab; Friends lives inside Profile.
class MsBottomNav extends StatelessWidget {
  final int selected;
  const MsBottomNav({super.key, required this.selected});
  @override Widget build(BuildContext c) => NavigationBar(
    selectedIndex: selected,
    onDestinationSelected: (v) {
      shellTab.value = v;
      Navigator.of(c).popUntil((r) => r.isFirst);
    },
    destinations: const [
      NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
      NavigationDestination(icon: Icon(Icons.school_outlined), selectedIcon: Icon(Icons.school), label: 'School'),
      NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Class'),
      NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Chats'),
      NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
    ],
  );
}

/// Approved section header: exact logo, MiddleSchools, optional action.
class MsSectionHeader extends StatelessWidget {
  final Widget? action;
  const MsSectionHeader({super.key, this.action});
  @override Widget build(BuildContext c) => Row(children: [
    const MsLogo(),
    const Spacer(),
    if (action != null) action!,
  ]);
}
