import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/features/nearby/data/baidu_poi_search_client.dart';

void main() {
  testWidgets('百度首次鉴权未完成时等待后重试，成功后不再请求', (tester) async {
    var calls = 0;
    final result = runBaiduSearch(() async {
      if (++calls < 3) throw BaiduSearchPending('尚未发起');
      return 20;
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 749));
    expect(calls, 1);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 750));
    expect(await result, 20);
    expect(calls, 3);
  });
  testWidgets('持续未就绪时最多尝试五次', (tester) async {
    var calls = 0;
    final done = expectLater(
      runBaiduSearch<void>(() async {
        calls++;
        throw BaiduSearchPending('鉴权中');
      }),
      throwsA(isA<BaiduSearchPending>()),
    );
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 750));
    }
    await done;
    expect(calls, 5);
  });
  test('配置、网络等其他错误直接返回，不反复查询', () async {
    var calls = 0;
    await expectLater(
      runBaiduSearch<void>(() async {
        calls++;
        throw StateError('KEY_ERROR');
      }),
      throwsStateError,
    );
    expect(calls, 1);
  });
}
