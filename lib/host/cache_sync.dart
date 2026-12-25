
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';
/// Real local cache helpers. Zero background polling.
class LocalCache {
  static Future<void> put(String key, dynamic value) async {
    final p=await SharedPreferences.getInstance();
    await p.setString('cache_$key', jsonEncode(value));
  }
  static Future<dynamic> get(String key) async {
    final p=await SharedPreferences.getInstance();
    final raw=p.getString('cache_$key');
    return raw==null?null:jsonDecode(raw);
  }
  static Future<dynamic> syncOnOpen() async {
    final p=await SharedPreferences.getInstance();
    final sigs=p.getString('sync_sigs') ?? '{}';
    final r=await ApiClient.instance.getJson('/api/sync?sigs=${Uri.encodeQueryComponent(sigs)}');
    await p.setString('sync_last', jsonEncode(r));
    return r;
  }
}
