import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';
/// Offline outbox: queued posts/messages flush on open and on demand.
/// No background polling.
class Outbox {
  static Future<List<Map<String,dynamic>>> _read() async {
    final p=await SharedPreferences.getInstance();
    try{ return ((jsonDecode(p.getString('ms_outbox')??'[]') as List))
      .map((e)=>Map<String,dynamic>.from(e as Map)).toList(); }catch(_){return [];}
  }
  static Future<void> _write(List<Map<String,dynamic>> q) async {
    final p=await SharedPreferences.getInstance();
    await p.setString('ms_outbox',jsonEncode(q));
  }
  static Future<void> enqueue(String path,Map<String,dynamic> body) async {
    final q=await _read(); q.add({'path':path,'body':body,'at':DateTime.now().millisecondsSinceEpoch});
    await _write(q);
  }
  static Future<int> flush() async {
    var q=await _read(); var sent=0; final keep=<Map<String,dynamic>>[];
    for(final item in q){
      try{ await ApiClient.instance.postJson('${item['path']}',
        Map<String,dynamic>.from(item['body'] as Map)); sent++; }
      catch(_){ keep.add(item); }
    }
    await _write(keep); return sent;
  }
  static Future<int> pending() async =>(await _read()).length;
}
