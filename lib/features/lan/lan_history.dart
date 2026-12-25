import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import '../../model/messageModel.dart';
import '../chat/domain/chat_time_formatter.dart';
import 'lan_transfer.dart';

// Kept separate from both chat sync and message serialization. Only the UI
// merges these rows. Paths are reconstructed after iOS container relocation.
class LanRecord extends Message {
  final File file;
  final int size;
  final int expires;
  LanRecord(
    this.file,
    this.size,
    this.expires,
    String name,
    int stamp,
    bool sent,
    String peer,
  ) : super(
        msgId: -stamp,
        content: name,
        time: ChatTimeFormatter.format(stamp),
        timestamp: stamp,
        isMe: sent,
        isRead: true,
        conversationId: peer,
        messageType: MessageType.file,
      );
  Future<void> remove() async {
    if (await file.parent.parent.exists()) {
      await file.parent.parent.delete(recursive: true);
    }
  }
}

class LanHistory {
  static int _historyGeneration = 0;
  static void invalidatePendingRecords() => _historyGeneration++;

  LanHistory(this.owner, this.peer, {this.root});
  final String owner, peer;
  final Directory? root;
  Future<Directory> folder() async {
    final base = root ?? await getApplicationSupportDirectory();
    return Directory(
      '${base.path}/direct/${sha256.convert(utf8.encode(jsonEncode([owner, peer])))}',
    );
  }

  static Future<Directory> staging() async {
    final d = Directory(
      '${(await getTemporaryDirectory()).path}/qx-direct-ephemeral',
    );
    return d.create(recursive: true);
  }

  static Future<void> cleanInterrupted() async {
    try {
      final d = await staging();
      await d.delete(recursive: true);
    } on FileSystemException {
      /* Retry on next launch. */
    }
  }

  Future<void> clear() async {
    final d = await folder();
    if (await d.exists()) await d.delete(recursive: true);
  }

  Future<LanRecord> save(File source, Offer offer, bool sent) async {
    final generation = _historyGeneration;
    offer.validate();
    final parent = offer.seconds > 0 ? await staging() : await folder();
    await parent.create(recursive: true);
    final dir = await parent.createTemp('item-');
    try {
      final target = '${dir.path}/data';
      await Directory(target).create();
      final dest = '$target/${offer.name}';
      final f = sent ? await source.copy(dest) : await source.rename(dest);
      if (await f.length() != offer.size) throw const FormatException();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final expiry = offer.seconds == 0 ? 0 : stamp + 1000 * offer.seconds;
      final record = LanRecord(
        f,
        offer.size,
        expiry,
        offer.name,
        stamp,
        sent,
        peer,
      );
      if (expiry > 0) {
        // No index entry or restart recovery for disappearing attachments.
        Future.delayed(Duration(seconds: offer.seconds), () async {
          try {
            await record.remove();
          } on FileSystemException {
            /* Already cleared. */
          }
        });
      } else {
        final index = File('${dir.path}/record.json');
        await index.writeAsString(jsonEncode([stamp, offer.name, offer.size, sent]));
        if (generation != _historyGeneration && await index.exists()) {
          try {
            await index.delete();
          } on FileSystemException {
            if (await index.exists()) rethrow;
          }
        }
      }
      return record;
    } catch (_) {
      if (await dir.exists()) await dir.delete(recursive: true);
      rethrow;
    }
  }

  Future<List<LanRecord>> load() async {
    final parent = await folder();
    final records = <LanRecord>[];
    if (!await parent.exists()) return records;
    await for (final d in parent.list(followLinks: false)) {
      if (d is! Directory) continue;
      try {
        final data =
            jsonDecode(await File('${d.path}/record.json').readAsString())
                as List;
        final offer = Offer(data[1] as String, data[2] as int, 0)..validate();
        final f = File('${d.path}/data/${offer.name}');
        if (await f.exists()) {
          records.add(
            LanRecord(
              f,
              offer.size,
              0,
              offer.name,
              data[0] as int,
              data[3] as bool,
              peer,
            ),
          );
        }
      } catch (_) {
        continue;
      }
    }
    return records..sort((a, b) => a.timestamp.compareTo(b.timestamp));
  }
}
