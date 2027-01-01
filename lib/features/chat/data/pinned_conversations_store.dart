import 'dart:convert';

import '../../../utils/storageUtil.dart';

typedef PinnedConversationReader = String? Function(String key);
typedef PinnedConversationWriter =
    Future<void> Function(String key, String value);

/// Stores per-account pinned conversations (`conversationKey -> pinnedAtMs`).
class PinnedConversationsStore {
  PinnedConversationsStore({
    PinnedConversationReader? readString,
    PinnedConversationWriter? writeString,
  }) : _readString = readString ?? StorageUtil.getString,
       _writeString =
           writeString ??
           ((key, value) async {
             await StorageUtil.setString(key, value);
           });

  final PinnedConversationReader _readString;
  final PinnedConversationWriter _writeString;

  String storageKey(String ownerId) =>
      'pinned_chat_conversations_v1_${Uri.encodeComponent(ownerId)}';

  Map<String, int> load(String ownerId) {
    if (ownerId.isEmpty) return {};
    try {
      final raw = _readString(storageKey(ownerId));
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map(
        (key, value) =>
            MapEntry(key.toString(), int.tryParse(value.toString()) ?? 0),
      )..removeWhere((_, pinnedAt) => pinnedAt <= 0);
    } catch (_) {
      return {};
    }
  }

  Future<void> save(String ownerId, Map<String, int> pinned) async {
    if (ownerId.isEmpty) return;
    await _writeString(storageKey(ownerId), jsonEncode(pinned));
  }
}
