// Build164/v0.3.54 batch: Promote ghost guard, official
// Promote/Premium post buttons, auth diagnostics/session.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:middleschools/features/feed/feed_screen.dart';
import 'package:middleschools/features/post/post_card.dart';
import 'package:middleschools/host/api_client.dart';

Map<String,dynamic> post(String name)=>{'id':'p-$name','type':'Announcement',
 'text':'Happy New Year 2027','likes':1,'comments':2,'shares':0,
 'author':{'id':'a-$name','name':name,'school':'MiddleSchools',
 'class_level':'Admin','avatar':''}};
http.Response jsonRes(Object body,int status,{Map<String,String> headers=const{}})=>
 http.Response(jsonEncode(body),status,headers:{'content-type':'application/json',...headers});
void main(){
 TestWidgetsFlutterBinding.ensureInitialized();
 setUp(()async{SharedPreferences.setMockInitialValues({});
  ApiClient.instance.cookie=null;ApiClient.instance.user=null;});
 tearDown(()=>ApiClient.instance.debugSetClient(http.Client()));

 test('ghost internal promotion normalized away',(){
  expect(msNormalizePromotedEntry({'promo_id':'g','kind':'internal',
   'post_id':'','author_id':'','name':'','text':'','likes':0}),isNull);
  expect(msNormalizePromotedEntry({'promo_id':'ok','kind':'internal',
   'post_id':'p1','author_id':'u1','name':'Nathan','text':'Hello'}),isNotNull);
 });
 testWidgets('Promote and Premium official post buttons',(tester)async{
  ApiClient.instance.user={'id':'basic','name':'Basic Student'};
  ApiClient.instance.debugSetClient(MockClient((req)async=>
   jsonRes({'user':ApiClient.instance.user,'ok':true},200)));
  tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home:Scaffold(body:ListView(children:[
   PostCard(post:post('Promote')),const SizedBox(height:12),
   PostCard(post:post('MiddleSchools Premium'))]))));
  await tester.pump();await tester.pump(const Duration(milliseconds:50));
  expect(find.byKey(const ValueKey('promote-post-button')),findsOneWidget);
  expect(find.text('Promote'),findsWidgets);
  expect(find.text('Get Verified'),findsOneWidget);
  expect(tester.takeException(),isNull);
 });
 test('login success verifies cookie and /api/me',()async{
  final paths=<String>[];
  ApiClient.instance.debugSetClient(MockClient((req)async{
   paths.add(req.url.path);
   if(req.url.path=='/api/auth/login')return jsonRes(
    {'user':{'id':'u1','name':'Student'}},200,
    headers:{'set-cookie':'ms_session=abc; Path=/; HttpOnly; Secure; SameSite=Lax'});
   return jsonRes({'user':{'id':'u1','name':'Student'}},200);
  }));
  final r=await ApiClient.instance.login('a@example.com','secret');
  expect(r['user']['id'],'u1');expect(ApiClient.instance.cookie,'ms_session=abc');
  expect(paths,['/api/auth/login','/api/me']);
 });
 test('missing cookie is diagnostic, old session preserved',()async{
  ApiClient.instance.cookie='ms_session=old';
  ApiClient.instance.user={'id':'old','name':'Old'};
  ApiClient.instance.debugSetClient(MockClient((req)async=>
   jsonRes({'user':{'id':'u1','name':'Student'}},200)));
  try{await ApiClient.instance.login('a@example.com','secret');fail('throw');}
  on ApiException catch(e){expect(e.errorCode,'missing_session_cookie');
   expect(e.diagnostic,contains('path=/api/auth/login'));}
  expect(ApiClient.instance.cookie,'ms_session=old');
 });
 test('HTML 500 diagnostic preserves status ray content type',()async{
  ApiClient.instance.debugSetClient(MockClient((req)async=>
   http.Response('<html>bad</html>',500,headers:{
    'content-type':'text/html','cf-ray':'ray123'})));
  try{await ApiClient.instance.login('a@example.com','secret');fail('throw');}
  on ApiException catch(e){expect(e.status,500);expect(e.malformedBody,isTrue);
   expect(e.rayId,'ray123');expect(e.contentType,'text/html');
   expect(e.diagnostic,contains('malformed-body=true'));}
 });
 test('503 busy message plain',()async{
  ApiClient.instance.debugSetClient(MockClient((req)async=>
   jsonRes({'error':'MiddleSchools is very busy right now. Please wait a few minutes and try again.','busy':true},503)));
  expect(()=>ApiClient.instance.login('a@example.com','secret'),
   throwsA(isA<ApiException>().having((e)=>e.status,'status',503)
    .having((e)=>e.message,'message',contains('very busy'))));
 });
}
