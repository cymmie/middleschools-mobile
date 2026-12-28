import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';
/// Real local cache helpers. Zero background polling.
///
/// Bounded (Lite): one value is capped and the whole cache_*
/// store is capped, oldest entries pruned first, so feed/chat
/// caches can never grow without limit on a small phone. A list
/// value over the cap keeps its newest tail (chat/feed order is
/// oldest first), never a truncated corrupt string.
class LocalCache {
  static const int maxValueBytes = 768 * 1024;
  static const int maxTotalBytes = 4 * 1024 * 1024;
  static const String _indexKey = 'cache_index';

  static String _encodeBounded(dynamic value) {
    var encoded = jsonEncode(value);
    if (encoded.length <= maxValueBytes) return encoded;
    if (value is List) {
      var tail = value;
      while (tail.length > 1 && encoded.length > maxValueBytes) {
        tail = tail.sublist(tail.length ~/ 2);
        encoded = jsonEncode(tail);
      }
      if (encoded.length <= maxValueBytes) return encoded;
    }
    return '';
  }

  static Future<void> put(String key, dynamic value) async {
    final encoded = _encodeBounded(value);
    if (encoded.isEmpty) return;
    final p = await SharedPreferences.getInstance();
    await p.setString('cache_$key', encoded);
    final index = (p.getStringList(_indexKey) ?? [])
      ..remove(key)
      ..add(key);
    var total = 0;
    for (final k in index) {
      total += (p.getString('cache_$k') ?? '').length;
    }
    while (total > maxTotalBytes && index.length > 1) {
      final oldest = index.removeAt(0);
      total -= (p.getString('cache_$oldest') ?? '').length;
      await p.remove('cache_$oldest');
    }
    await p.setStringList(_indexKey, index);
  }

  static Future<dynamic> get(String key) async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('cache_$key');
    return raw == null ? null : jsonDecode(raw);
  }

  static Future<dynamic> syncOnOpen() async {
    final p = await SharedPreferences.getInstance();
    final sigs = p.getString('sync_sigs') ?? '{}';
    final r = await ApiClient.instance
        .getJson('/api/sync?sigs=${Uri.encodeQueryComponent(sigs)}');
    await p.setString('sync_last', jsonEncode(r));
    return r;
  }
}
