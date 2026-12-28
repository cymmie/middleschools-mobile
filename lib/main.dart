import 'package:flutter/material.dart';
import 'host/app.dart';
import 'host/push_calls.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes=32<<20;
  PaintingBinding.instance.imageCache.maximumSize=220;
  // FCM background/killed-app handler must be registered before
  // runApp so incoming Premium calls ring with the app closed.
  // Failure (missing Firebase config) must never block startup;
  // PushCalls.init retries and the in-app poll still rings.
  try { await initFirebaseForPush(); } catch (_) {}
  runApp(const MiddleSchoolsApp());
}
