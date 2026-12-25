import 'dart:io';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/features/documents/document_source.dart';
import 'package:flutter_base/features/documents/preview.dart';
import 'package:office_viewer/office_viewer.dart' as ov;

const samples = 'test/features/documents/fixtures';

class _LoopbackClient extends HttpOverrides {}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory temp;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('qx_preview');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => temp.path,
    );
  });
  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    temp.deleteSync(recursive: true);
  });
  for (final name in [
    'word.doc',
    'word.docx',
    'sheets.xls',
    'sheets.xlsx',
    'slides.ppt',
    'slides.pptx',
  ]) {
    test('renders $name in the embedded engine', () async {
      final c = ov.OfficeDocumentController();
      addTearDown(c.dispose);
      await c.load(ov.DocumentSource.file('$samples/$name'));
      expect(c.status, isA<ov.LoadReady>());
      expect(c.parts.length, name.startsWith('word') ? 1 : 2);
      if (name.startsWith('sheets')) expect(c.parts.last.name, '二月');
      for (final p in c.parts) {
        final tile = await c.handle!.renderTile(
          ov.TileRequest(
            partIndex: p.index,
            region: const Rect.fromLTWH(0, 0, 240, 240),
            scale: 1,
          ),
        );
        expect(tile.byteSize, greaterThan(0));
        tile.dispose();
      }
    });
  }
  test(
    'local transfer is read directly and never deleted by closing the preview',
    () async {
      final f = File('${temp.path}/example.txt')..writeAsStringSync('hello');
      final source = DocumentSource(
        name: 'example.txt',
        account: 'A',
        localPath: f.path,
        expires: 1,
      );
      expect(
        (await source.load((_) => fail('unexpected download'))).path,
        f.path,
      );
      await source.close();
      expect(f.existsSync(), isTrue);
    },
  );
  test('reuses a completed attachment for the same account only', () async {
    DocumentSource source(String id) => DocumentSource(
      name: '../表格.XLSX',
      url: 'https://example.invalid/file',
      account: id,
      size: 3,
    );
    final a = source('a');
    expect(a.cacheKey, isNot(source('b').cacheKey));
    expect(a.name, '表格.XLSX');
    final f = File('${temp.path}/document_previews/${a.cacheKey}.xlsx')
      ..createSync(recursive: true)
      ..writeAsStringSync('123');
    expect((await a.load((_) => fail('unexpected download'))).path, f.path);
    await a.close();
    final abandoned = File('${temp.path}/private_previews/aborted/secret')
      ..createSync(recursive: true);
    await purgePrivatePreviews();
    expect(abandoned.existsSync(), isFalse);
    expect(f.existsSync(), isTrue);
  });
  testWidgets('expired private file cannot open or be shared', (tester) async {
    final source = DocumentSource(
      name: 'secret.doc',
      account: 'A',
      privateMessageId: 12,
      localPath: '$samples/word.doc',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => previewDocument(context, source),
            child: const Text('打开'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.byType(DocumentPreview), findsNothing);
    expect(find.text('打开'), findsOneWidget);
    expect(source.token.isCancelled, isTrue);
  });
  testWidgets(
    'private LAN file has no export button and closes on background',
    (tester) async {
      final source = DocumentSource(
        name: 'secret.doc',
        account: 'A',
        expires: DateTime.now().millisecondsSinceEpoch + 60000,
        localPath: '$samples/word.doc',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => previewDocument(context, source),
              child: const Text('打开'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byTooltip('用其他应用打开'), findsNothing);
      expect(find.byType(DocumentPreview), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(find.byType(DocumentPreview), findsNothing);
    },
  );
  test('rejects corrupt office data', () async {
    final c = ov.OfficeDocumentController();
    addTearDown(c.dispose);
    await c.load(
      ov.DocumentSource.bytes(Uint8List(200), fileName: 'broken.docx'),
    );
    expect(c.status, isA<ov.LoadFailed>());
  });

  test(
    'download reuses normal files but private downloads are separate and removed',
    () async {
      SharedPreferences.setMockInitialValues({});
      await StorageUtil.init();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requests = <Uri>[];
      server.listen((request) async {
        requests.add(request.uri);
        request.response.write('hello');
        await request.response.close();
      });
      DocumentSource remote({int? privateId, int size = 5}) => DocumentSource(
        name: 'notes.txt',
        account: 'test',
        size: size,
        privateMessageId: privateId,
        url: 'http://127.0.0.1:${server.port}/file?id=1',
      );
      await HttpOverrides.runWithHttpOverrides(() async {
        final a = remote();
        final stored = await a.load((_) {});
        await a.close();
        final b = remote();
        expect((await b.load((_) {})).path, stored.path);
        await b.close();
        expect(requests, hasLength(1));
        final private = remote(privateId: 17);
        final scratch = await private.load((_) {});
        expect(scratch.path, isNot(stored.path));
        expect(requests.last.queryParameters, {'id': '1', 'privacy': '1'});
        expect(scratch.readAsStringSync(), 'hello');
        await private.close();
        expect(scratch.existsSync(), isFalse);
        expect(stored.existsSync(), isTrue);
        final partial = remote(size: 6);
        await expectLater(partial.load((_) {}), throwsFormatException);
        await partial.close();
        expect(stored.parent.listSync(), hasLength(1));
      }, _LoopbackClient());
    },
  );
  test('Chinese UTF-8 text loads as a page', () async {
    final f = File('${temp.path}/示例.txt')..writeAsStringSync('全信文档测试');
    final c = ov.OfficeDocumentController();
    addTearDown(c.dispose);
    await c.load(ov.DocumentSource.file(f.path));
    expect(c.status, isA<ov.LoadReady>());
    expect(c.parts.first.kind, ov.PartKind.page);
  });
}
