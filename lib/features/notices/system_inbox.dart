import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../../utils/gloabl.dart';
import '../../utils/http.dart';
import '../../utils/storageUtil.dart';

typedef NoticeRequest =
    Future<Map<String, dynamic>> Function(Map<String, dynamic> body);

Future<Map<String, dynamic>> requestNotices(Map<String, dynamic> body) async {
  final response = await HttpUtil().post('/api/system/notices', data: body);
  return Map<String, dynamic>.from(response.data);
}

class SystemNotice {
  SystemNotice.fromJson(Map data)
    : seq = data['seq'] as int,
      at = data['at'] as int,
      kind = data['kind'] as String,
      reference = data['ref'] as String,
      label = data['label'] as String,
      amount = data['amount'] as int;
  final int seq, at, amount;
  final String kind, reference, label;
  bool get isGroup => kind == 'group_removed';
  bool get isOfficial => kind == 'official_grant' || kind == 'official_deduct';
  bool get isGift => const {
    'gift_expired',
    'gift_missed',
    'gift_returned',
    'gift_claimed',
    'bag_expired',
    'bag_completed',
  }.contains(kind);
  String get title => switch (kind) {
    'plan_due' => '节点已到期',
    'plan_soon' => '节点即将到期',
    'plan_invite' => '共同计划邀请',
    'group_removed' => '群聊移除通知',
    'gift_expired' => '星贝赠礼已过期',
    'bag_expired' => '星贝福袋已过期',
    'gift_missed' => '赠礼领取已到期',
    'gift_returned' => '星贝赠礼已退回',
    'gift_claimed' => '星贝赠礼已领取',
    'bag_completed' => '星贝福袋已领完',
    'official_grant' => '官网分发',
    'official_deduct' => '官网扣除',
    _ => '系统消息',
  };
  String get body {
    final value = NumberFormat.decimalPattern('en_US').format(amount);
    return switch (kind) {
      'plan_invite' => '你收到了「$label」的协作邀请，查看后可选择是否加入。',
      'plan_due' => '「$label」完成了吗？点击查看并记录结果。',
      'plan_soon' => '「$label」即将到期，记得及时打卡。',
      'group_removed' =>
        '你已被移出群聊「${label.isEmpty ? reference : label}」，无法再接收该群的新消息。',
      'gift_expired' => '你发出的星贝赠礼已超过 24 小时无人领取，$value 枚星贝已退回可用余额。',
      'bag_expired' => '你发出的星贝福袋已到期，剩余 $value 枚星贝已退回可用余额。',
      'gift_missed' => '你收到的 $value 枚星贝赠礼未在 24 小时内领取，已退回赠送人。',
      'gift_returned' => '对方已退回你的赠礼，$value 枚星贝已退回可用余额。',
      'gift_claimed' => '对方已领取你赠送的 $value 枚星贝。',
      'bag_completed' => '你发出的 $value 枚星贝福袋已全部领完。',
      'official_grant' => '官网分发的 $value 枚星贝已到账。',
      'official_deduct' => '官网已从你的可用余额中扣除 $value 枚星贝。',
      _ => '请更新全信后查看此通知。',
    };
  }

  String get preview =>
      isGroup ? '你已被移出群聊「${label.isEmpty ? reference : label}」' : title;
  Map<String, dynamic> toJson() => {
    'seq': seq,
    'kind': kind,
    'ref': reference,
    'label': label,
    'amount': amount,
    'at': at,
  };
}

// Scoped to one signed-in chat page. WebSocket frames only invalidate this
// read model. They cannot create official messages or change the read cursor.
class SystemInbox extends ChangeNotifier {
  SystemInbox(this.owner, {this.request = requestNotices}) {
    if (owner.isEmpty) return;
    try {
      final raw = StorageUtil.getString(_key);
      if (raw == null) return;
      final cached = jsonDecode(raw);
      final last = SystemNotice.fromJson(cached['last']);
      final read = cached['read'] as int;
      if (last.seq > 0 && read >= 0 && read <= last.seq) {
        _rows.add(last);
        _read = read;
      }
    } catch (_) {
      /* A damaged snapshot is replaced on the next sync. */
    }
  }
  final String owner;
  final NoticeRequest request;
  final _rows = <SystemNotice>[];
  List<SystemNotice> get rows => active ? List.unmodifiable(_rows) : const [];
  void closeConversation() {
    opened = false;
    _trimHistory();
  }

  void _trimHistory() {
    if (!opened && _rows.length > 1) _rows.removeRange(1, _rows.length);
  }

  int _read = 0;
  SystemNotice? get latest => _rows.firstOrNull;
  int get unread => math.max(0, (latest?.seq ?? 0) - _read);
  bool get more => _rows.isNotEmpty && _rows.last.seq > 1;
  bool _closed = false,
      _pending = false,
      opened = false,
      loadingOlder = false,
      loading = false,
      failed = false,
      readFailed = false;
  int _reading = 0;
  Timer? _debounce;
  bool get active =>
      !_closed && owner.isNotEmpty && GlobalUtil().userName == owner;
  String get _key => 'system_notice_summary_v1_${Uri.encodeComponent(owner)}';

  Future<Map<String, dynamic>> _call(Map<String, dynamic> data) async {
    final result = await request(data);
    if (result['code'] != 100) throw StateError('系统通知暂时不可用');
    return result;
  }

  void invalidate() {
    if (!active) return;
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 120),
      () => unawaited(refresh()),
    );
  }

  Future<void> refresh() async {
    if (!active) return;
    _debounce?.cancel();
    if (loading) {
      _pending = true;
      return;
    }
    loading = true;
    failed = false;
    final full = opened;
    if (full) notifyListeners();
    try {
      final result = await _call({'op': full ? 'list' : 'summary'});
      if (!active) return;
      _merge(result);
    } catch (_) {
      if (active) failed = true;
    } finally {
      loading = false;
      if (active) {
        notifyListeners();
        if (_pending) {
          _pending = false;
          unawaited(refresh());
        }
      }
    }
  }

  void _merge(Map<String, dynamic> result) {
    final page = (result['rows'] as List)
        .map((e) => SystemNotice.fromJson(e))
        .toList();
    final old = latest?.seq ?? 0;
    final lastRead = _read;
    // Keep a contiguous suffix only. A reconnect can skip more than one page.
    if (page.isNotEmpty) {
      if (_rows.isNotEmpty && page.first.seq < _rows.last.seq - 1) {
        return;
      }
      if (page.last.seq > old + 1) _rows.clear();
      if (_rows.isEmpty) {
        _rows.addAll(page);
      } else {
        final oldest = _rows.last.seq;
        _rows.insertAll(0, page.takeWhile((row) => row.seq > old));
        _rows.addAll(page.where((row) => row.seq < oldest));
      }
      _trimHistory();
    }
    _read = math.max(_read, result['read'] as int);
    if (unread == 0) readFailed = false;
    if (old != (latest?.seq ?? 0) || lastRead != _read) unawaited(_save());
  }

  Future<void> _save() async {
    if (!active || latest == null) return;
    try {
      await StorageUtil.setString(
        _key,
        jsonEncode({'last': latest!.toJson(), 'read': _read}),
      );
    } catch (_) {}
  }

  Future<void> older() async {
    if (!active || !more || loadingOlder || loading) return;
    loadingOlder = true;
    failed = false;
    notifyListeners();
    try {
      final result = await _call({'op': 'list', 'before': _rows.last.seq});
      if (active && opened) {
        _merge(result);
        if ((result['latest'] as int) > (latest?.seq ?? 0)) invalidate();
      }
    } catch (_) {
      if (active) failed = true;
    } finally {
      loadingOlder = false;
      if (active) notifyListeners();
    }
  }

  Future<bool> markRead() async {
    final through = latest?.seq ?? 0;
    if (!active || unread == 0) return true;
    if (_reading >= through) return false;
    _reading = through;
    try {
      final result = await _call({'op': 'read', 'through': through});
      if (!active) return false;
      _read = math.max(_read, result['read'] as int);
      if (_read < through) throw StateError('未更新已读状态');
      readFailed = false;
      unawaited(_save());
      if ((result['latest'] as int) > (latest?.seq ?? 0)) invalidate();
      return true;
    } catch (_) {
      if (active && through > _read) readFailed = true;
      return false;
    } finally {
      if (_reading == through) _reading = 0;
      if (active) notifyListeners();
    }
  }

  @override
  void dispose() {
    _closed = true;
    _debounce?.cancel();
    super.dispose();
  }
}
