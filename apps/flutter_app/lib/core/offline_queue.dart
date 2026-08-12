import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class OfflineQueue {
  static const _key = 'medguardian_offline_confirmations';

  Future<void> enqueueConfirmation(Map<String, dynamic> operation) async {
    final prefs = await SharedPreferences.getInstance();
    final items = await pendingConfirmations();
    items.add(operation);
    await prefs.setString(_key, jsonEncode(items));
  }

  Future<List<Map<String, dynamic>>> pendingConfirmations() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded.cast<Map<String, dynamic>>();
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
