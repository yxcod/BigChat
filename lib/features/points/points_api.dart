import 'dart:math';
import 'package:intl/intl.dart';
import '../../utils/http.dart';

typedef PointData = Map<String, dynamic>;
typedef PointRequest = Future<PointData> Function(PointData body);

String pointsText(int amount) =>
    NumberFormat.decimalPattern('en_US').format(amount);
String pointsTime(int ms) => DateFormat(
  'yyyy-MM-dd HH:mm',
).format(DateTime.fromMillisecondsSinceEpoch(ms));

String entryTime(int ms) {
  final date = DateTime.fromMillisecondsSinceEpoch(ms);
  final today = DateTime.now();
  final age = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(date.year, date.month, date.day)).inDays;
  if (age == 0 || age == 1) {
    return "${age == 0 ? '今天' : '昨天'} ${DateFormat('HH:mm').format(date)}";
  }
  return DateFormat(
    date.year == today.year ? 'MM-dd HH:mm' : 'yyyy-MM-dd HH:mm',
  ).format(date);
}

String requestKey() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class PointsError implements Exception {
  const PointsError(this.message);
  final String message;
  @override
  String toString() => message;
}

Future<PointData> requestPoints(PointData body) async {
  final data = (await HttpUtil().post('/api/points', data: body)).data;
  if (data is Map<String, dynamic> && data['code'] == 100) return data;
  if (const {'buyStyle','wearStyle','shop','peerStyles'}.contains(body['op'])) {
    throw PointsError(switch (data is Map ? data['code'] : null) {
      400 => '商城版本或账号已变化，请重新打开',
      403 => '账号不可用或尚未拥有所选装扮',
      409 => '价格、权益或搭配已变化，请刷新后确认',
      422 => '可用星贝不足',
      _ => '暂时无法确认结果，请刷新购买记录',
    });
  }
  throw PointsError(switch (data is Map ? data['code'] : null) {
    400 => '请检查星贝数量和份数',
    403 => '无法操作，请检查好友关系或群成员状态',
    404 => '找不到该笔星贝',
    409 => '本次请求已处理，请刷新明细',
    412 => '份数超过可领取的群成员人数',
    422 => '可用星贝不足',
    _ => '服务暂不可用，请稍后重试',
  });
}

String entryTitle(PointData e) {
  final direct = e['mode'] == 'direct';
  final name = e['peer'] == '' ? '好友' : e['peer'];
  return switch (e['kind']) {
    'shop' => '商城购买',
    'grant' => '官网分发',
    'deduct' => '官网扣除',
    'send' => direct ? '赠予$name' : '发出星贝福袋',
    'claim' => direct ? '领取$name的赠礼' : '领取星贝福袋',
    'pending' => '来自$name',
    _ => direct ? '赠礼退回' : '福袋余量退回',
  };
}

String entryState(PointData e) => switch (e['kind']) {
  'send' => switch (e['state']) {
    'open' => e['mode'] == 'direct' ? '待领取' : '领取中',
    'done' => '已领完',
    'expired' => '已到期，余量已退回',
    _ => '已退回',
  },
  'shop' => '已购买',
  'deduct' => '已扣除',
  'pending' => '待领取',
  _ => '已到账',
};
