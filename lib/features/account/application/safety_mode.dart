import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pointycastle/export.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../../../utils/gloabl.dart';
import '../../../utils/storageUtil.dart';
import '../../../utils/WebSocketManager.dart';
import '../../calls/application/call_coordinator.dart';
import '../../lan/lan_history.dart';

// Only a newer server-signed generation can invalidate chat history.
// Notifications and the transport's "blocked" flag alone never authorize deletion.
class SafetyMode {
  static const _modulus =
      'CC15EDA0DA50B32A1D9C261A21B72C69C9B58A4B9762CB41B35302734BE83819039D94D1E2CF9F3043A5F5E36C167A3541A3675A829CAE7A1ED5DACBBDFAAEFEFB2FAFC6D0B3A6E5CC0F84EA4D5D4E48B1F4F04CDC689AB3E6B8DE744B578D9FD3C8DF4C20E983D22A28476BA7E19344A829082B07BB36C85BBCD8B86BB298F093E03490EE61D8F1F67935B6D153D5B93029CDCE63B87B85240E25231E240B09184D1A867243525EC753A9B35E61AEE3F09B1C396CB114BA4F66D48AA2E75DD71CD38F753A14D407AFA8923967AA2AC9DFD7483FC7B15BDB533071B8C7CB9CE3DBE03AA7DB393ECBE5383517ACB112126F7A3831B8B4369044173D201B867B8F';
  static const marker = 'applied_chat_generation_v1';
  static const _pending = 'pending_chat_generation_v1';
  static Future<void>? _writing;
  static bool enabled = false;

  static bool verified(int generation, String proof) {
    if (generation <= 0 || !RegExp(r'^[0-9a-f]{512}$').hasMatch(proof)) {
      return false;
    }
    try {
      final key = RSAPublicKey(
        BigInt.parse(_modulus, radix: 16),
        BigInt.from(65537),
      );
      final verifier = Signer('SHA-256/RSA')
        ..init(false, PublicKeyParameter<RSAPublicKey>(key));
      final bytes = Uint8List.fromList(
        List.generate(
          256,
          (i) => int.parse(proof.substring(2 * i, 2 * i + 2), radix: 16),
        ),
      );
      return verifier.verifySignature(
        Uint8List.fromList(
          utf8.encode('bigchat/chat-generation/v1/$generation'),
        ),
        RSASignature(bytes),
      );
    } catch (_) {
      return false;
    }
  }

  static Future<Map?> fetch() async {
    const timeout = Duration(seconds: 3);
    final dio = Dio(
      BaseOptions(
        connectTimeout: timeout,
        receiveTimeout: timeout,
        followRedirects: false,
      ),
    );
    try {
      final response = await dio.post(
        AppConfig.requestUrl('${AppConfig.apiBaseUrl}/api/safety/status'),
      );
      return response.data as Map?;
    } catch (_) {
      return null;
    } finally {
      dio.close(force: true);
    }
  }

  static Future<bool> apply(Map? state) async {
    while (_writing != null) {
      await _writing;
    }
    final pending = StorageUtil.getString(_pending);
    if (pending != null) {
      final saved = jsonDecode(pending) as Map;
      if (state == null ||
          state['generation'] is! int ||
          (state['generation'] as int) <= saved['generation']) {
        state = saved;
      }
    }
    final generation = state?['generation'];
    if (generation is! int || generation <= (StorageUtil.getInt(marker) ?? 0)) {
      return false;
    }
    final proof = state?['proof'];
    if (proof is! String || !verified(generation, proof)) {
      throw const FormatException('安全模式签名无效');
    }
    final work = _clear(generation, proof);
    _writing = work;
    try {
      await work;
      return true;
    } finally {
      _writing = null;
    }
  }

  static Future<void> _clear(int generation, String proof) async {
    WebSocketManager().disconnect();
    CallCoordinator.instance.resetForSafety();
    LanHistory.invalidatePendingRecords();
    if (!await StorageUtil.setString(
      _pending,
      jsonEncode({'generation': generation, 'proof': proof}),
    )) {
      throw StateError('无法保存清理进度');
    }
    await StorageUtil.clearAuthenticatedSession();
    await GlobalUtil().discardChatState();
    await clearHistory(
      await getApplicationDocumentsDirectory(),
      await getApplicationSupportDirectory(),
      await SharedPreferences.getInstance(),
    );
    if (!await StorageUtil.setInt(marker, generation)) {
      throw StateError('无法记录清理进度');
    }
    await StorageUtil.remove(_pending);
  }

  // Fixed app-owned record paths only. Never consume file names from the wire.
  static Future<void> clearHistory(
    Directory documents,
    Directory support,
    SharedPreferences prefs,
  ) async {
    const prefixes = [
      'chat_records_v2_',
      'conversation_snapshot_v1_',
      'system_notice_summary_v1_',
      'hidden_chat_messages_v1_',
      'hidden_chat_conversations_v1_',
    ];
    for (final key
        in prefs
            .getKeys()
            .where((key) => prefixes.any(key.startsWith))
            .toList()) {
      if (!await prefs.remove(key)) throw StateError('清理会话快照失败');
    }
    final cache = Directory('${documents.path}/chat_cache');
    if (await FileSystemEntity.type(cache.path, followLinks: false) ==
        FileSystemEntityType.directory) {
      await for (final file in cache.list(followLinks: false)) {
        if (file is File &&
            file.uri.pathSegments.last.startsWith('chat_records_v2_') &&
            file.path.endsWith('.json')) {
          await file.delete();
        }
      }
    }
    // LAN transfer metadata is shown in private conversations. Leave the actual files intact.
    final direct = Directory('${support.path}/direct');
    if (await FileSystemEntity.type(direct.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return;
    }
    await for (final owner in direct.list(followLinks: false)) {
      if (owner is! Directory) continue;
      await for (final item in owner.list(followLinks: false)) {
        if (item is! Directory ||
            !item.path.split(Platform.pathSeparator).last.startsWith('item-')) {
          continue;
        }
        final record = File('${item.path}/record.json');
        if (await record.exists()) await record.delete();
      }
    }
  }
}
