import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../features/calls/call_screen.dart';
import 'api_client.dart';
import 'theme.dart';

/// Native push + ringing. FCM uses the public Firebase config only;
/// the service account stays in Cloudflare. If Firebase Android app
/// config (google-services.json) is not present yet, init fails
/// soft and in-app premium incoming poll still rings while open.
class PushCalls {
  /// Foreground realtime bus: FCM arrival wakes open chats to sync
  /// silently, no manual refresh and no spinner.
  static final events=StreamController<Map<String,dynamic>>.broadcast();
  static final _local=FlutterLocalNotificationsPlugin();
  static Timer? _poll; static String? _ringingId;
  static Future<void> init() async {
    try{
      await _local.initialize(const InitializationSettings(
        android:AndroidInitializationSettings('@mipmap/ic_launcher')));
      await _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    }catch(_){}
    try{
      await Firebase.initializeApp(); // native google-services.json Android config; web options mismatched the Android app id
      final msg=FirebaseMessaging.instance;
      await msg.requestPermission(alert:true,badge:true,sound:true);
      final token=await msg.getToken();
      if(token!=null && ApiClient.instance.signedIn){
        try{ await ApiClient.instance.postJson('/api/fcm/token',{'token':token}); }catch(_){}
      }
      FirebaseMessaging.onMessage.listen((m){
        final d=m.data;
        events.add(Map<String,dynamic>.from(d));
        showNotification(m.notification?.title??'MiddleSchools',
          m.notification?.body??d['body']??'New message',
          kind:'${d['kind'] ?? 'message'}');
      });
      FirebaseMessaging.onMessageOpenedApp.listen((m)=>
        events.add(Map<String,dynamic>.from(m.data)));
    }catch(_){ /* FCM Android config pending; poll fallback below. */ }
  }
  static Future<void> showNotification(String title,String body,
      {String kind='message'}) async {
    if(!AppSettings.instance.allowsNotification(kind)) return;
    try{ await _local.show(title.hashCode,title,body,const NotificationDetails(
      android:AndroidNotificationDetails('middleschools','MiddleSchools',
        importance:Importance.max,priority:Priority.high,
        fullScreenIntent:true,category:AndroidNotificationCategory.call)));
    }catch(_){}
  }
  /// Premium-only incoming ring poll while app is open (2s, leader
  /// shell only). Non-premium never polls, protecting quota.
  static void startIncomingPoll(BuildContext context){
    _poll?.cancel();
    if(!ApiClient.instance.isPremium) return;
    _poll=Timer.periodic(const Duration(seconds:2),(_) async {
      try{
        final r=await ApiClient.instance.getJson('/api/call/incoming') as Map;
        final call=r['call'];
        if(call is Map && '${call['meetingId']}'!=_ringingId){
          _ringingId='${call['meetingId']}';
          await showNotification('${call['callerName'] ?? 'MiddleSchools'} is calling',
            '${call['text'] ?? 'Incoming premium call'}',kind:'call');
          if(context.mounted){
            await Navigator.push(context,MaterialPageRoute(builder:(_)=>CallScreen(
              peerName:'${call['callerName'] ?? 'Premium call'}',
              kind:'${call['kind'] ?? 'voice'}',meetingId:_ringingId,incoming:true)));
            _ringingId=null;
          }
        }
      }catch(_){}
    });
  }
  static void stop(){ _poll?.cancel(); }
}
