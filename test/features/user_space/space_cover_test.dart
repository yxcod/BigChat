import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/user_space/presentation/space_cover.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryTestImageProvider extends ImageProvider<_MemoryTestImageProvider> {
  const _MemoryTestImageProvider(this.width, this.height);
  final int width;
  final int height;

  @override
  Future<_MemoryTestImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_MemoryTestImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _MemoryTestImageProvider key,
    ImageDecoderCallback decode,
  ) {
    final completer = Completer<ImageInfo>();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..color = const Color(0xFF10B981),
    );
    recorder.endRecording().toImage(width, height).then((img) {
      completer.complete(ImageInfo(image: img));
    });
    return OneFrameImageStreamCompleter(completer.future);
  }

  @override
  bool operator ==(Object other) =>
      other is _MemoryTestImageProvider &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(width, height);
}

void main() {
  test('SpaceCover aspect-ratio classifier distinguishes portrait vs landscape/square', () {
    expect(SpaceCover.shouldUseLandscapeAdaptive(1920, 1080), isTrue);
    expect(SpaceCover.shouldUseLandscapeAdaptive(1200, 1200), isTrue);
    expect(SpaceCover.shouldUseLandscapeAdaptive(1600, 1200), isTrue);
    expect(SpaceCover.shouldUseLandscapeAdaptive(1512, 2688), isFalse);
    expect(SpaceCover.shouldUseLandscapeAdaptive(1200, 1600), isFalse);
  });

  testWidgets('SpaceCover auto-adapts landscape photo without vertical stretch and keeps portrait full-bleed', (t) async {
    // 1. Landscape 16:9 photo inside full-screen portrait Space -> adaptive top-stage + blurred ambient
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const SizedBox(
          width: 390,
          height: 844,
          child: SpaceCover(
            imageUrl: 'https://example.com/landscape.jpg',
            fullScreenAdaptive: true,
            imageProviderOverride: _MemoryTestImageProvider(160, 90),
          ),
        ),
      ),
    );
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump();
    expect(find.byKey(const ValueKey('space_cover_landscape_adaptive')), findsOneWidget);
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(find.byType(ImageFiltered), findsOneWidget);

    // 2. Portrait 9:16 photo inside full-screen portrait Space -> full-bleed UHD
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const SizedBox(
          width: 390,
          height: 844,
          child: SpaceCover(
            imageUrl: 'https://example.com/portrait.jpg',
            fullScreenAdaptive: true,
            imageProviderOverride: _MemoryTestImageProvider(90, 160),
          ),
        ),
      ),
    );
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump();
    expect(find.byKey(const ValueKey('space_cover_portrait_full')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
