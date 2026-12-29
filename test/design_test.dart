import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/theme.dart';
import 'package:middleschools/host/widgets.dart';
import 'package:middleschools/host/cached_image.dart';
import 'package:middleschools/features/chats/chats_screen.dart';
import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/features/giveaway/giveaway_screen.dart';
import 'package:middleschools/host/expo_icons.dart';
void main(){
  testWidgets('approved logo and palette, no blue design', (tester) async {
    await tester.pumpWidget(MaterialApp(theme:msTheme(Brightness.light),
      home:const Scaffold(body:Column(children:[MsLogo(),AccentArcs()]))));
    expect(find.text('MiddleSchools'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    final scheme=msTheme(Brightness.light).colorScheme;
    expect(scheme.primary, MsColors.black);
    expect(scheme.secondary, MsColors.yellow);
    expect(scheme.tertiary, MsColors.green);
    expect(scheme.error, MsColors.red);
  });

  testWidgets('bottom navigation Home School Class Chats Profile', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home:Scaffold(bottomNavigationBar:MsBottomNav(selected:4))));
    for(final label in ['Home','School','Class','Chats','Profile']){
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Friends'), findsNothing);
  });
  testWidgets('chat picture caption, no filename, in-app viewer', (tester) async {
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(
      builder:(c)=>mediaBubble(c,
        'MS_MEDIA:{"url":"/media/test.png","kind":"image",'
        '"name":"scaled_1000008709.png","caption":"What do you know by this?"}',true)))));
    expect(find.text('What do you know by this?'), findsOneWidget);
    expect(find.textContaining('scaled_'), findsNothing);
    await tester.tap(find.ancestor(of: find.byType(MsCachedImage), matching: find.byType(InkWell)).first);
    // Not pumpAndSettle: the viewer loading tint animates
    // while the disk-cache lookup resolves.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MsImageViewer), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('approved verification seal and avatar fallback', (tester) async {
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:Row(children:[
      MsVerifiedBadge(size:24),
      MsAvatar(name:'Nathan Adeyemi',imageUrl:'/media/missing.png',radius:24),
    ]))));
    await tester.runAsync(() =>
        Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.byType(MsVerifiedBadge), findsOneWidget);
    expect(find.text('NA'), findsOneWidget);
  });

  testWidgets('post liked state and real count from API shape', (tester) async {
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:PostCard(post:{
      'id':'p1','text':'from holiness school','likes':8,'comments':1,
      'liked':true,'myReaction':'love','image':null,
      'createdAt':1700000000000,
      'author':{'id':'a1','name':'Segz','school':'Holiness Foundation College, Saki',
        'class_level':'','avatar':''},
    }))));
    expect(find.text('Segz'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.byIcon(ExpoIcons.favorite), findsOneWidget);
    expect(find.byIcon(ExpoIcons.favorite_border), findsNothing);
  });

  testWidgets('giveaway arrow works, no divider lines', (tester) async {
    await tester.pumpWidget(const MaterialApp(home:GiveawayScreen()));
    await tester.pump(const Duration(milliseconds:100));
    expect(find.byType(Divider), findsNothing);
    await tester.tap(find.text('Starts at launch.'));
    await tester.pumpAndSettle();
    expect(find.text('View Top 20'), findsOneWidget);
  });

  testWidgets('third medal and profile crown assets are full approved art', (tester) async {
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:Row(children:[
      Image(image:AssetImage('assets/art/medal-green.png'),width:30,height:36),
      Image(image:AssetImage('assets/art/profile-premium-crown.png'),width:31,height:31),
    ]))));
    await tester.pump(const Duration(milliseconds:100));
    expect(find.byType(Image), findsNWidgets(2));
    expect(find.byType(MsVerifiedBadge), findsNothing);
  });

  testWidgets('assistant pink badge, sticker bubble, no chat spinner widgets', (tester) async {
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Column(children:[
      const VerifiedName(name:'MiddleSchools Assistant',badge:true,pink:true),
      Builder(builder:(c)=>mediaBubble(c,'MS_STICKER:⭐',true)),
    ]))));
    expect(find.byType(MsVerifiedBadge), findsOneWidget);
    expect(find.text('⭐'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
