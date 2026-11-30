import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/ai_chat_message.dart';

/// Chat transcript kept on this device only, one list per user.
class AiChatHistoryStore {
  static const _prefix = 'ai_chat_history_v1_';
  static const maxMessages = 80;

  Future<List<AiChatMessage>> load(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_prefix$userId');
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded.map(AiChatMessage.fromJson).whereType<AiChatMessage>().toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> save(String userId, List<AiChatMessage> messages) async {
    final prefs = await SharedPreferences.getInstance();
    final kept = messages.length > maxMessages
        ? messages.sublist(messages.length - maxMessages)
        : messages;
    await prefs.setString(
      '$_prefix$userId',
      jsonEncode([for (final m in kept) m.toJson()]),
    );
  }

  Future<void> clear(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_prefix$userId');
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix)).toList()) {
      await prefs.remove(key);
    }
  }
}
