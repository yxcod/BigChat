import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'app_modal.dart';
import '../../core/cache/app_image_cache.dart';

Future<void> showFullscreenPhoto(
  BuildContext context,
  String originalUrl, {
  int? thumbnailSide,
  Future<void> Function()? onSave,
}) => showFullscreenImage(
  context,
  imageProvider: AppImageCache.provider(originalUrl),
  previewProvider:
      AppImageCache.warmOriginal(originalUrl) ??
      AppImageCache.thumbnailProvider(originalUrl, side: thumbnailSide),
  onSave: onSave,
);

Future<void> showFullscreenImage(
  BuildContext context, {
  required ImageProvider imageProvider,
  ImageProvider? previewProvider,
  Object? heroTag,
  Future<void> Function()? onSave,
}) {
  final release =
      previewProvider is CachedNetworkImageProvider &&
          previewProvider.cacheManager == AppImageCache.manager
      ? AppImageCache.downloads.retain(
          AppImageCache.cacheKey(previewProvider.url),
        )
      : null;
  return Navigator.of(context)
      .push<void>(
        PageRouteBuilder<void>(
          opaque: true,
          barrierColor: Colors.black,
          transitionDuration: const Duration(milliseconds: 180),
          reverseTransitionDuration: const Duration(milliseconds: 140),
          pageBuilder: (_, _, _) => FullscreenImageViewer(
            imageProvider: imageProvider,
            previewProvider: previewProvider,
            heroTag: heroTag,
            onSave: onSave,
          ),
          transitionsBuilder: (_, animation, _, child) => FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
            child: child,
          ),
        ),
      )
      .whenComplete(() => release?.call());
}

class FullscreenImageViewer extends StatelessWidget {
  const FullscreenImageViewer({
    super.key,
    required this.imageProvider,
    this.previewProvider,
    this.heroTag,
    this.onSave,
  });

  final ImageProvider imageProvider;
  final ImageProvider? previewProvider;
  final Object? heroTag;
  final Future<void> Function()? onSave;

  Future<void> _showActions(BuildContext context) async {
    if (onSave == null) return;
    final action = await showAppMenu<bool>(
      context: context,
      title: '图片操作',
      items: (context) => [
        ListTile(
          key: const Key('save_fullscreen_image'),
          leading: const Icon(Icons.download_rounded),
          title: const Text('保存到本地'),
          onTap: () => Navigator.pop(context, true),
        ),
      ],
    );
    if (action == true && context.mounted) await onSave?.call();
  }

  Widget _placeholder({bool failed = false}) {
    final preview = previewProvider;
    final hasPreview = preview != null && preview != imageProvider;
    if (!hasPreview) {
      return Center(
        child: failed
            ? const Icon(
                Icons.broken_image_outlined,
                color: Colors.white70,
                size: 52,
              )
            : const CircularProgressIndicator(color: Colors.white),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Image(
          image: preview,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
        Align(
          alignment: const Alignment(0, .9),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(
                failed ? '原图加载失败，点按关闭后可重试' : '正在加载原图…',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final image = Image(
      image: imageProvider,
      fit: BoxFit.contain,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || frame != null) return child;
        return _placeholder();
      },
      errorBuilder: (_, _, _) => _placeholder(failed: true),
    );

    return ColoredBox(
      key: const ValueKey('fullscreen_image_viewer'),
      color: Colors.black,
      child: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).maybePop(),
                onLongPress: () => _showActions(context),
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 5,
                  boundaryMargin: const EdgeInsets.all(80),
                  clipBehavior: Clip.none,
                  child: SizedBox.expand(
                    child: Center(
                      child: heroTag == null
                          ? image
                          : Hero(tag: heroTag!, child: image),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 12,
              left: 16,
              child: Material(
                color: Colors.black.withValues(alpha: 0.45),
                shape: CircleBorder(
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.24),
                    width: 1,
                  ),
                ),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.of(context).maybePop(),
                  child: const SizedBox(
                    width: 38,
                    height: 38,
                    child: Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
            if (onSave != null)
              Positioned(
                right: 16,
                bottom: 18,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.52),
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.24),
                      width: 1,
                    ),
                  ),
                  child: InkWell(
                    key: const Key('fullscreen_image_save_button'),
                    customBorder: const StadiumBorder(),
                    onTap: () => onSave?.call(),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.download_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          SizedBox(width: 6),
                          Text(
                            '保存图片',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
