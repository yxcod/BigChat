import 'dart:async';
import 'dart:io';
import 'package:office_viewer/office_viewer.dart' as ov;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../utils/gloabl.dart';
import 'document_source.dart';
import 'reader.dart';

Future<void> previewDocument(
  BuildContext context,
  DocumentSource source,
) async {
  await Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => DocumentPreview(source)));
}

const _pdf = MethodChannel('com.yxcod.bigchat/pdf');
const _quick = MethodChannel('com.yxcod.bigchat/preview');

class DocumentPreview extends StatefulWidget {
  const DocumentPreview(this.source, {super.key});
  final DocumentSource source;
  @override
  State<DocumentPreview> createState() => _PreviewState();
}

class _PreviewState extends State<DocumentPreview> with WidgetsBindingObserver {
  DocumentSource get doc => widget.source;
  File? file;
  String? error;
  bool quick = false, expired = false;
  int count = 0, page = 0;
  double? progress;
  ov.OfficeDocumentController? office;
  Timer? timer;
  final pages = PageController();
  bool get pdf => doc.type == 'pdf';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (doc.privateMessageId != null) {
      GlobalUtil().privacyMessagesRevision.addListener(check);
    }
    if (doc.expires > 0) {
      timer = Timer(
        Duration(
          milliseconds: doc.expires - DateTime.now().millisecondsSinceEpoch,
        ),
        check,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      check();
      if (!expired) load();
    });
  }

  void check() {
    if ((doc.privateMessageId != null &&
            !GlobalUtil().hasPrivacyMessage(doc.privateMessageId!)) ||
        (doc.expires > 0 &&
            doc.expires <= DateTime.now().millisecondsSinceEpoch)) {
      expire();
    }
  }

  void expire() {
    if (!mounted || expired) return;
    expired = true;
    unawaited(doc.close());
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (doc.sensitive && state == AppLifecycleState.paused) expire();
    if (state == AppLifecycleState.resumed) check();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (doc.privateMessageId != null) {
      GlobalUtil().privacyMessagesRevision.removeListener(check);
    }
    office?.dispose();
    pages.dispose();
    unawaited(doc.close());
    super.dispose();
  }

  Future<void> load({bool useQuickLook = true}) async {
    try {
      final f =
          file ??
          await doc.load((v) {
            if (mounted && !expired) setState(() => progress = v);
          });
      if (!mounted || expired) return;
      setState(() => file = f);
      if (!await f.exists()) throw const FileSystemException();
      if (!mounted || expired) return;
      if (pdf) {
        count = await _pdf.invokeMethod<int>('count', {'path': f.path}) ?? 0;
      } else if (officeTypes.contains(doc.type) &&
          useQuickLook &&
          Platform.isIOS &&
          !doc.sensitive &&
          await _quick.invokeMethod<bool>('canPreview', f.path) == true) {
        quick = true;
      } else if (textTypes.contains(doc.type) ||
          officeTypes.contains(doc.type)) {
        if (await f.length() > ov.OfficeViewerLimits.defaultMaxBytes) {
          throw const FormatException('too large');
        }
        if (!mounted || expired) return;
        final reader = office = ov.OfficeDocumentController(
          viewOptions: ov.OfficeViewOptions(
            selectionEnabled: !doc.sensitive,
            linksEnabled: false,
            keyboardEnabled: !doc.sensitive,
            sheetHeaders: true,
            slidesScrollMode: ov.OfficeScrollMode.pagedHorizontal,
          ),
        );
        await reader.load(
          ov.DocumentSource.file(
            f.path,
            fileName: doc.type == 'md' ? 'document.txt' : doc.name,
          ),
        );
        if (!mounted || expired) return;
        if (reader.status is ov.LoadPasswordNeeded) error = '加密文档暂不支持预览';
        if (reader.status is ov.LoadReady) count = reader.parts.length;
      } else {
        error = '暂不支持此文件格式';
      }
      if (error == null && !quick && count == 0) throw const FormatException();
    } catch (e) {
      error = e is FormatException && e.message == 'too large'
          ? '文档过大，请返回后长按保存到本机查看'
          : e is FileSystemException || file == null
          ? '文件下载失败或已失效'
          : '无法预览，请检查文件格式或是否已加密';
    }
    if (mounted && !expired) setState(() {});
  }

  Future<void> share() async {
    final box = context.findRenderObject() as RenderBox;
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file!.path)],
          fileNameOverrides: [doc.name],
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('无法打开文件')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canShare = file != null && !doc.sensitive;
    return JadeGlassPageScaffold(
      title: doc.name,
      trailing: (quick || canShare)
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (quick)
                  JadeGlassCircleButton(
                    tooltip: '切换到内置阅读器',
                    icon: Icons.chrome_reader_mode_outlined,
                    iconSize: 18,
                    onPressed: () {
                      setState(() => quick = false);
                      load(useQuickLook: false);
                    },
                  ),
                if (quick && canShare) const SizedBox(width: 8),
                if (canShare)
                  JadeGlassCircleButton(
                    tooltip: '用其他应用打开',
                    icon: Icons.ios_share_rounded,
                    iconSize: 18,
                    onPressed: share,
                  ),
              ],
            )
          : null,
      body: SafeArea(top: false, child: body(canShare)),
    );
  }

  Widget body(bool canShare) {
    final palette = JadeGlassPalette.of(context);
    if (error != null || (!quick && count == 0)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: JadeGlassCard(
            radius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (error == null)
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: CircularProgressIndicator(
                      value: file == null ? progress : null,
                      strokeWidth: 3,
                      color: palette.accentIcon,
                      backgroundColor: palette.divider,
                    ),
                  )
                else
                  JadeGlassIconBox(
                    icon: Icons.description_outlined,
                    background: palette.emeraldTileBg,
                    color: palette.accentIcon,
                    size: 56,
                    iconSize: 28,
                    radius: 18,
                  ),
                const SizedBox(height: 16),
                Text(
                  error ??
                      (file != null
                          ? '正在解析文档'
                          : progress == null
                          ? '正在打开文件'
                          : '正在下载 ${(progress! * 100).round()}%'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                ),
                if (error != null && canShare) ...[
                  const SizedBox(height: 18),
                  JadePrimaryButton(
                    height: 44,
                    borderRadius: 14,
                    expand: false,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    onPressed: share,
                    child: const Text(
                      '用其他应用打开',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    if (quick) {
      return UiKitView(
        viewType: 'com.yxcod.bigchat/document',
        creationParams: file!.path,
        creationParamsCodec: const StandardMessageCodec(),
      );
    }
    if (pdf) {
      return Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: pages,
              itemCount: count,
              onPageChanged: (v) => setState(() => page = v),
              itemBuilder: (_, i) => _PdfPage(file!.path, i),
            ),
          ),
          navigation(page, count, (i) => pages.jumpToPage(i)),
        ],
      );
    }
    final reader = office!;
    return Column(
      children: [
        Expanded(
          child: ov.OfficeDocumentView(
            controller: reader,
            strings: const ov.OfficeViewerStrings(
              copy: '复制',
              selectAll: '全选',
              copied: '已复制',
              loading: '正在加载',
              tryAgain: '重试',
              zoomInAction: '放大',
              zoomOutAction: '缩小',
              nextPartAction: '下一页',
              previousPartAction: '上一页',
            ),
          ),
        ),
        ValueListenableBuilder<int>(
          valueListenable: reader.currentPartListenable,
          builder: (_, i, _) =>
              navigation(i, reader.parts.length, reader.goToPart),
        ),
      ],
    );
  }

  Widget navigation(int index, int length, ValueChanged<int> go) {
    final palette = JadeGlassPalette.of(context);
    final grad = jadePrimaryGradientColors(context);
    final reader = office;
    final sheets = reader?.parts.firstOrNull?.kind == ov.PartKind.sheet;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: JadeGlassCard(
        radius: 20,
        padding: EdgeInsets.fromLTRB(10, sheets ? 8 : 4, 10, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (sheets) ...[
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, i) {
                    final active = i == index;
                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => go(i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            gradient: active
                                ? LinearGradient(colors: grad)
                                : null,
                            color: active ? null : palette.softChipBg,
                            borderRadius: BorderRadius.circular(999),
                            border: active
                                ? null
                                : Border.all(
                                    color: palette.softChipBorder,
                                    width: 0.8,
                                  ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            reader!.parts[i].name ?? '工作表 ${i + 1}',
                            style: TextStyle(
                              color: active
                                  ? Colors.white
                                  : palette.textSecondary,
                              fontSize: 12.5,
                              fontWeight: active
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 4),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: '上一页',
                  onPressed: index > 0 ? () => go(index - 1) : null,
                  color: palette.textPrimary,
                  disabledColor: palette.textSecondary.withValues(alpha: 0.38),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: palette.softChipBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${index + 1} / $length',
                      maxLines: 1,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '下一页',
                  onPressed: index + 1 < length ? () => go(index + 1) : null,
                  color: palette.textPrimary,
                  disabledColor: palette.textSecondary.withValues(alpha: 0.38),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
                if (reader != null) ...[
                  Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    color: palette.divider,
                  ),
                  IconButton(
                    tooltip: '缩小',
                    onPressed: reader.zoomOut,
                    color: palette.textPrimary,
                    icon: const Icon(Icons.remove_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: '放大',
                    onPressed: reader.zoomIn,
                    color: palette.textPrimary,
                    icon: const Icon(Icons.add_rounded, size: 20),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PdfPage extends StatefulWidget {
  const _PdfPage(this.path, this.index);
  final String path;
  final int index;
  @override
  State<_PdfPage> createState() => _PdfPageState();
}

class _PdfPageState extends State<_PdfPage> {
  late final data = _pdf.invokeMethod<Uint8List>('page', {
    'path': widget.path,
    'index': widget.index,
  });
  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return FutureBuilder<Uint8List?>(
      future: data,
      builder: (_, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Center(
            child: CircularProgressIndicator(color: palette.accentIcon),
          );
        }
        if (!snap.hasData) {
          return Center(
            child: JadeGlassCard(
              radius: 18,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    size: 20,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '该页无法显示',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return InteractiveViewer(
          maxScale: 5,
          child: Center(child: _Picture(snap.data!)),
        );
      },
    );
  }
}

// Avoid retaining decoded document pages in Flutter's shared image cache.
class _Picture extends StatefulWidget {
  const _Picture(this.data);
  final Uint8List data;
  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> {
  late final provider = ResizeImage.resizeIfNeeded(
    1600,
    null,
    MemoryImage(widget.data),
  );
  @override
  void dispose() {
    unawaited(provider.evict());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Image(
    image: provider,
    fit: BoxFit.contain,
    errorBuilder: (_, _, _) => const Text('图片无法显示'),
  );
}
