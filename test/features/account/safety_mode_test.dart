import 'dart:io';

import 'package:flutter_base/features/account/application/safety_mode.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('仅清理各账号的聊天记录，保留附件和非聊天数据', () async {
    SharedPreferences.setMockInitialValues({
      'conversation_snapshot_v1_a': 'old preview',
      'hidden_chat_messages_v1_a_b': 'ids',
      'hidden_chat_conversations_v1_b': 'ids',
      'chat_records_v2_b_c': 'legacy',
      'chat_background_path': 'background',
      'game_history_v1_user': 'game',
      'group_info_snapshot_v1_a': 'group',
      'global_userName': 'fixture',
    });
    final prefs = await SharedPreferences.getInstance();
    final root = await Directory.systemTemp.createTemp('chat-cleanup-test');
    addTearDown(() => root.delete(recursive: true));
    Future<File> fixture(String name) async {
      final file = File('${root.path}/$name');
      await file.create(recursive: true);
      await file.writeAsString('data');
      return file;
    }

    final remove = [
      await fixture('chat_cache/chat_records_v2_a_b.json'),
      await fixture('chat_cache/chat_records_v2_b_group%3A123.json'),
      await fixture('direct/a/item-01/record.json'),
    ];
    final retain = [
      await fixture('direct/a/item-01/data/record.json'),
      await fixture('chat_cache/other.json'),
      await fixture('moments/record.json'),
      await fixture('group_resource_image_cache/a.jpg'),
      await fixture('user_images/avatar.png'),
    ];
    await Link('${root.path}/direct/link').create(root.path);
    for (var i = 0; i < 2; i++) {
      await SafetyMode.clearHistory(root, root, prefs);
      for (final file in remove) {
        expect(await file.exists(), isFalse);
      }
      for (final file in retain) {
        expect(await file.readAsString(), 'data');
      }
      expect(prefs.getKeys(), {
        'chat_background_path',
        'game_history_v1_user',
        'group_info_snapshot_v1_a',
        'global_userName',
      });
    }
  });

  test('没有有效签名时不清理，已处理的批次不重复执行', () async {
    SharedPreferences.setMockInitialValues({
      SafetyMode.marker: 20,
      'conversation_snapshot_v1_a': 'new',
    });
    await StorageUtil.init();
    expect(await SafetyMode.apply({'generation': 20}), isFalse);
    expect(await SafetyMode.apply({'generation': 19}), isFalse);
    await expectLater(
      SafetyMode.apply({'generation': 21, 'proof': 'f' * 512}),
      throwsFormatException,
    );
    expect(StorageUtil.getString('conversation_snapshot_v1_a'), 'new');
    expect(StorageUtil.getInt(SafetyMode.marker), 20);
  });
}
