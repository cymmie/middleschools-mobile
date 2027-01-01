import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/host/theme.dart';

String read(String path) => File(path).readAsStringSync();

void main() {
  testWidgets('recreated feed item never collapses below measured height',
      (tester) async {
    Widget app(double childHeight) => MaterialApp(
          home: Scaffold(
            body: ListView(children: [
              MsStableFeedItem(
                stableId: 'test-collapse-post',
                child: SizedBox(height: childHeight, width: 300),
              ),
              const SizedBox(height: 50),
            ]),
          ),
        );
    // Real tall card measured first (media loaded).
    await tester.pumpWidget(app(600));
    await tester.pump();
    expect(
      MsStableFeedItem.rememberedHeight('test-collapse-post', 800),
      greaterThanOrEqualTo(600),
    );
    // Recreated card in loading state wants to collapse to
    // 200: reserved height must hold it at 600, so offsets
    // below cannot cycle on scroll-back.
    await tester.pumpWidget(app(200));
    await tester.pump();
    final size = tester.getSize(find.byType(MsStableFeedItem));
    expect(size.height, greaterThanOrEqualTo(600));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('scroll down past tall items then back up reaches top',
      (tester) async {
    final controller = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(
          controller: controller,
          cacheExtent: 1600,
          children: [
            for (var i = 0; i < 12; i++)
              MsStableFeedItem(
                stableId: 'test-scroll-$i',
                child: SizedBox(
                  height: i.isEven ? 520 : 180,
                  child: Text('post $i'),
                ),
              ),
          ],
        ),
      ),
    ));
    await tester.pump();
    // Down to the middle, then repeatedly back up: the loop
    // trapped scrolling around the same posts.
    controller.jumpTo(controller.position.maxScrollExtent / 2);
    await tester.pump();
    for (var attempt = 0; attempt < 6; attempt++) {
      await tester.drag(find.byType(ListView), const Offset(0, 900));
      await tester.pumpAndSettle();
      if (controller.offset <= 0.5) break;
    }
    expect(controller.offset, lessThanOrEqualTo(0.5));
    expect(find.text('post 0'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  test('second tap reselect signal fires for the same tab', () {
    final before = shellTabReselect.value.seq;
    msReselectShellTab(0);
    expect(shellTabReselect.value.tab, 0);
    expect(shellTabReselect.value.seq, before + 1);
    msReselectShellTab(0);
    expect(shellTabReselect.value.seq, before + 2);
  });

  test('wiring: reselect scrolls top and pull-refreshes, stable items',
      () {
    final feed = read('lib/features/feed/feed_screen.dart');
    final app = read('lib/host/app.dart');
    final widgets = read('lib/host/widgets.dart');
    final cached = read('lib/host/cached_image.dart');
    expect(app, contains('if(v==index){msReselectShellTab(v);return;}'));
    expect(widgets, contains('if(selected==i) msReselectShellTab(i);'));
    expect(feed, contains('shellTabReselect.addListener(_onReselect)'));
    expect(feed, contains('load(pullRefresh:true,refreshPromoted:true)'));
    expect(feed, contains('_scroll.animateTo(0'));
    expect(feed, contains('cacheExtent:1600'));
    expect(feed, contains('MsStableFeedItem('));
    expect(feed, contains("LocalCache.put('feed_item_heights'"));
    // Aspect learned even when scrolled past before load, and
    // persisted across app restart.
    expect(cached, contains('if (file != null && widget.reserveAspect)'));
    expect(cached, contains("LocalCache.put('image_aspects'"));
  });

  test('version prepared v0.3.56+59 everywhere', () {
    expect(read('pubspec.yaml'), contains('version: 0.3.56+59'));
    expect(read('lib/host/app.dart'), contains('v0.3.56'));
    expect(read('lib/features/settings/settings_screen.dart'),
        contains('Version 0.3.56'));
    final wf = read('.github/workflows/build.yml');
    expect(wf, contains('v0.3.56'));
    expect(wf, contains('test/home_loop_reselect_test.dart'));
    expect(wf, contains('--no-tree-shake-icons'));
  });
}
