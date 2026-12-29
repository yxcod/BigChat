import 'package:flutter_base/core/network/media_capacity.dart';
import '../../../shared/widgets/app_modal.dart';
import '../../../utils/gloabl.dart';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../star_shop/skin.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../documents/preview.dart';
import '../../documents/document_source.dart';

import '../../../core/cache/app_image_cache.dart';
import '../../../shared/widgets/photo_preview.dart';
import '../../../core/media/chat_file_saver.dart';
import '../../../core/media/chat_file.dart' show maxChatFileBytes, formatFileSize;
import '../../../core/media/chat_media_saver.dart';
import '../../../core/media/video_media.dart';
import '../../../core/media/video_thumbnail_cache.dart';
import '../../../shared/widgets/app_video_player.dart';
import '../../../shared/widgets/fullscreen_image_viewer.dart';
import '../data/group_resource_repository.dart';
import '../domain/group_resource.dart';

enum GroupResourceUploadKind { photo, video, file }

class GroupResourceUploadDraft {
  const GroupResourceUploadDraft({
    required this.path,
    required this.name,
    required this.size,
    required this.kind,
  });

  final String path;
  final String name;
  final int size;
  final GroupResourceUploadKind kind;
}

typedef GroupResourcePicker =
    Future<GroupResourceUploadDraft?> Function(GroupResourceUploadKind kind);

class GroupResourceListPage extends StatefulWidget {
  const GroupResourceListPage({
    super.key,
    required this.groupId,
    required this.groupName,
    required this.type,
    this.repository,
    this.picker,
  });
  final int groupId;
  final String groupName;
  final GroupResourceType type;
  final GroupResourceRepository? repository;
  final GroupResourcePicker? picker;
  @override
  State<GroupResourceListPage> createState() => _GroupResourceListPageState();
}

class _GroupResourceListPageState extends State<GroupResourceListPage> {
  late final GroupResourceRepository _repository =
      widget.repository ?? GroupResourceRepository();
  List<GroupResource> _items = const [];
  final List<_PendingGroupResource> _pending = [];
  bool _loading = true;
  bool _uploading = false;
  double? _progress;

  bool get _isAlbum => widget.type == GroupResourceType.album;

  @override
  void initState() {
    super.initState();
    _items = _repository.loadCached(widget.groupId, widget.type);
    _loading = _items.isEmpty;
    _load();
  }

  Future<void> _load() async {
    if (mounted && _items.isEmpty) setState(() => _loading = true);
    try {
      final items = await _repository.list(widget.groupId, widget.type);
      if (mounted) {
        setState(() {
          _items = items;
        });
      }
    } catch (error) {
      if (mounted) _message('加载失败：$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _chooseAndUpload() async {
    if (!_isAlbum) {
      await _pickAndUpload();
      return;
    }
    final kind = await showAppMenu<GroupResourceUploadKind>(
      context: context,
      title: '上传到群相册',
      items: (context) => [
        ListTile(
          key: const Key('group_album_upload_photo'),
          leading: const Icon(Icons.add_photo_alternate_outlined),
          title: const Text('上传照片'),
          subtitle: const Text('支持 JPEG、PNG、WebP，最大 5MB'),
          onTap: () => Navigator.pop(context, GroupResourceUploadKind.photo),
        ),
        ListTile(
          key: const Key('group_album_upload_video'),
          leading: const Icon(Icons.video_library_outlined),
          title: const Text('上传视频'),
          subtitle: const Text('支持 MP4、MOV、M4V，最大 4GB'),
          onTap: () => Navigator.pop(context, GroupResourceUploadKind.video),
        ),
      ],
    );
    if (kind != null) await _pickAndUpload(albumKind: kind);
  }

  Future<void> _pickAndUpload({GroupResourceUploadKind? albumKind}) async {
    if (_uploading) return;
    final kind = albumKind ?? GroupResourceUploadKind.file;
    final draft = widget.picker == null
        ? await _pickNative(kind)
        : await widget.picker!(kind);
    if (draft == null || !mounted) return;
    final isVideo =
        draft.kind == GroupResourceUploadKind.video || isVideoPath(draft.path);
    final pendingId = DateTime.now().microsecondsSinceEpoch.toString();
    setState(() {
      _uploading = true;
      _pending.insert(
        0,
        _PendingGroupResource(
          id: pendingId,
          path: draft.path,
          name: draft.name,
          size: draft.size,
          kind: draft.kind,
          progress: 0,
        ),
      );
    });
    try {
      // Cover extraction is best-effort. Some iPhone HEVC/HDR assets can keep
      // AVAssetImageGenerator busy for a long time; never let that prevent the
      // actual video from being uploaded and downloaded.
      final coverPath = isVideo
          ? await VideoThumbnailCache.resolve(
              draft.path,
            ).timeout(const Duration(seconds: 4), onTimeout: () => null)
          : null;
      if (coverPath != null) {
        _updatePending(
          pendingId,
          (item) => item.copyWith(coverPath: coverPath),
        );
      }
      final uploaded = await _repository.upload(
        groupId: widget.groupId,
        type: widget.type,
        path: draft.path,
        originalName: draft.name,
        coverPath: coverPath,
        onProgress: (sent, total) {
          if (!mounted || total <= 0) return;
          _updatePending(
            pendingId,
            (item) => item.copyWith(progress: sent / total),
          );
        },
      );
      if (mounted) {
        setState(() {
          _items = [
            uploaded,
            ..._items.where((item) => item.id != uploaded.id),
          ];
          _pending.removeWhere((item) => item.id == pendingId);
        });
      }
      if (mounted) _message('上传成功');
    } catch (error) {
      _updatePending(pendingId, (item) => item.copyWith(failed: true));
      if (mounted) _message(uploadFailure(error, '上传失败：$error'));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<GroupResourceUploadDraft?> _pickNative(
    GroupResourceUploadKind kind,
  ) async {
    String? path;
    String? name;
    int size = 0;
    if (_isAlbum && kind == GroupResourceUploadKind.photo) {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 2560,
        maxHeight: 2560,
      );
      if (image == null) return null;
      path = image.path;
      name = image.name;
      size = await image.length();
      if (size > 5 * 1024 * 1024) {
        _message('照片不能超过5MB');
        return null;
      }
    } else if (_isAlbum && kind == GroupResourceUploadKind.video) {
      final video = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (video == null) return null;
      path = video.path;
      name = video.name;
      try {
        await validateVideoFile(path);
      } catch (error) {
        _message(error.toString().replaceFirst('Exception: ', ''));
        return null;
      }
      size = await video.length();
    } else {
      final result = await FilePicker.pickFiles(
        type: FileType.any,
        allowMultiple: false,
        withData: false,
      );
      final file = result?.files.singleOrNull;
      if (file == null || file.path == null) return null;
      path = file.path;
      name = file.name;
      size = file.size;
      if (size > maxChatFileBytes) {
        _message('单个文件不能超过4GB');
        return null;
      }
    }
    return GroupResourceUploadDraft(
      path: path!,
      name: name,
      size: size,
      kind: kind,
    );
  }

  void _updatePending(
    String id,
    _PendingGroupResource Function(_PendingGroupResource item) update,
  ) {
    if (!mounted) return;
    final index = _pending.indexWhere((item) => item.id == id);
    if (index < 0) return;
    setState(() => _pending[index] = update(_pending[index]));
  }

  Future<void> _delete(GroupResource item) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        title: Text(_isAlbum ? (item.isVideo ? '删除视频' : '删除照片') : '删除文件'),
        content: Text('确定删除“${item.originalName}”吗？此操作会同时删除服务器文件。'),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          AppModalAction(
            destructive: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _repository.delete(item.id);
      await _load();
    } catch (error) {
      if (mounted) _message('删除失败：$error');
    }
  }

  Future<void> _openFile(GroupResource item) async {
    final url = _repository.downloadUrl(item.id);
    final localPath = _validLocalPath(item);
    if (item.isVideo) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AppVideoPlayerPage(
            source: localPath ?? url,
            isLocal: localPath != null,
            fileName: item.originalName,
          ),
        ),
      );
      return;
    }
    await previewDocument(
      context,
      DocumentSource(
        name: item.originalName,
        url: url,
        localPath: localPath,
        size: item.fileSize,
        account: GlobalUtil().userName ?? '',
      ),
    );
  }

  Future<void> _save(GroupResource item) async {
    final url = _repository.downloadUrl(item.id);
    final localPath = _validLocalPath(item);
    setState(() => _progress = 0);
    try {
      if (item.isImage) {
        await const ChatMediaSaver().saveImage(
          source: localPath ?? url,
          fileName: item.originalName,
        );
        if (mounted) _message('照片已保存到系统相册');
      } else if (item.isVideo) {
        await const ChatMediaSaver().saveVideo(
          source: url,
          fileName: item.originalName,
          localPath: localPath,
        );
        if (mounted) _message('视频已保存到系统相册');
      } else {
        final saved = await const ChatFileSaver().save(
          source: url,
          fileName: item.originalName,
          expectedBytes: item.fileSize,
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          beforeChoosingLocation: () async {
            if (mounted) setState(() => _progress = null);
          },
        );
        if (mounted) _message(saved ? '文件保存成功' : '已取消保存');
      }
    } catch (error) {
      if (mounted) _message('保存失败：$error');
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _showResourceActions(GroupResource item) async {
    final action = await showAppMenu<String>(
      context: context,
      title: '资源操作',
      items: (context) => [
        ListTile(
          key: ValueKey('save_group_resource_${item.id}'),
          leading: const Icon(Icons.download_rounded),
          title: Text(item.type == GroupResourceType.file ? '保存文件' : '保存到本地'),
          onTap: () => Navigator.pop(context, 'save'),
        ),
        if (item.canDelete)
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.red),
            title: const Text('删除', style: TextStyle(color: Colors.red)),
            onTap: () => Navigator.pop(context, 'delete'),
          ),
      ],
    );
    if (!mounted) return;
    if (action == 'save') await _save(item);
    if (action == 'delete') await _delete(item);
  }

  void _message(String value) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(value), duration: const Duration(seconds: 2)),
  );
  String _size(int bytes) => formatFileSize(bytes);

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: _isAlbum ? '群相册' : '群文件',
      trailing: Tooltip(
        message: _isAlbum ? '上传照片或视频' : '上传文件',
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: palette.glassCardBg,
            shape: BoxShape.circle,
            border: Border.all(color: palette.glassCardBorder, width: 1),
            boxShadow: [
              BoxShadow(
                color: palette.glassShadow,
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _uploading ? null : _chooseAndUpload,
              child: Icon(
                Icons.add_rounded,
                size: 22,
                color: _uploading ? palette.textSecondary : palette.accentIcon,
              ),
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          Column(
            children: [
              if (_progress != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: _progress,
                      color: palette.accentIcon,
                      backgroundColor: palette.emeraldTileBg,
                    ),
                  ),
                ),
              Expanded(
                child: _loading && _pending.isEmpty
                    ? Center(
                        child: CircularProgressIndicator(
                          color: palette.accentIcon,
                        ),
                      )
                    : _items.isEmpty && _pending.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: JadeGlassCard(
                            radius: 24,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 30,
                              vertical: 30,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: palette.emeraldTileBg,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    _isAlbum
                                        ? Icons.photo_library_outlined
                                        : Icons.folder_open_rounded,
                                    size: 32,
                                    color: palette.accentIcon,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _isAlbum ? '暂无群照片或视频' : '暂无群文件',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        color: palette.accentIcon,
                        onRefresh: _load,
                        child: _isAlbum
                            ? _buildAlbum(palette)
                            : _buildFiles(palette),
                      ),
              ),
            ],
          ),
          Positioned(
            right: 16,
            bottom: MediaQuery.paddingOf(context).bottom + 18,
            child: Builder(
              builder: (context) {
                final skin = ShopSkin.of(context);
                final fabGrad = skin.suite != 0
                    ? [skin.spec.accentLight, skin.spec.accentEndLight]
                    : const [Color(0xFF07C160), Color(0xFF10B981)];
                return DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: _uploading
                        ? null
                        : LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: fabGrad,
                          ),
                    color: _uploading ? palette.slateTileBg : null,
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: _uploading
                        ? null
                        : [
                            BoxShadow(
                              color: fabGrad.first.withValues(alpha: 0.28),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(26),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(26),
                      onTap: _uploading ? null : _chooseAndUpload,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isAlbum
                              ? Icons.add_to_photos_outlined
                              : Icons.upload_file_rounded,
                          size: 20,
                          color: _uploading
                              ? palette.textSecondary
                              : Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isAlbum ? '上传照片或视频' : '上传文件',
                          style: TextStyle(
                            color: _uploading
                                ? palette.textSecondary
                                : Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlbum(JadeGlassPalette palette) => GridView.builder(
    padding: EdgeInsets.fromLTRB(
      12,
      8,
      12,
      MediaQuery.paddingOf(context).bottom + 90,
    ),
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 3,
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
    ),
    itemCount: _pending.length + _items.length,
    itemBuilder: (context, index) {
      if (index < _pending.length) {
        return _buildPendingAlbumItem(_pending[index], palette);
      }
      final item = _items[index - _pending.length];
      final url = _repository.downloadUrl(item.id);
      final localPath = _validLocalPath(item);
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (item.isVideo)
              LayoutBuilder(
                builder: (context, constraints) => AppVideoPreview(
                  key: ValueKey('group_album_video_${item.id}'),
                  source: localPath ?? url,
                  isLocal: localPath != null,
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  fileName: item.originalName,
                  coverSource: _coverSource(item),
                  coverIsLocal: _validCoverPath(item) != null,
                  autoCacheRemote: localPath == null,
                  onLongPress: () => _showResourceActions(item),
                ),
              )
            else
              GestureDetector(
                onTap: () => showFullscreenImage(
                  context,
                  imageProvider: localPath == null
                      ? AppImageCache.provider(url)
                      : FileImage(File(localPath)),
                  previewProvider: localPath == null
                      ? AppImageCache.warmOriginal(url) ??
                            AppImageCache.thumbnailProvider(url, side: 320)
                      : null,
                  onSave: () => _save(item),
                ),
                onLongPress: () => _showResourceActions(item),
                child: PhotoPreview(
                  thumbnailSide: 320,
                  maxDecodeSide: 512,
                  image: localPath == null
                      ? AppImageCache.provider(url)
                      : FileImage(File(localPath)),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ColoredBox(
                    color: palette.glassCardBg,
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
              ),
            if (item.canDelete)
              Positioned(
                top: 4,
                right: 4,
                child: IconButton.filled(
                  onPressed: () => _delete(item),
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0x990B1210),
                    minimumSize: const Size(28, 28),
                    padding: EdgeInsets.zero,
                  ),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );

  Widget _buildPendingAlbumItem(
    _PendingGroupResource item,
    JadeGlassPalette palette,
  ) {
    final progress = item.progress.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (item.isVideo)
            AppVideoPreview(
              key: ValueKey('pending_group_video_${item.id}'),
              source: item.path,
              isLocal: true,
              fileName: item.name,
              coverSource: item.coverPath,
              coverIsLocal: item.coverPath != null,
              uploadProgress: item.failed || progress >= 1 ? null : progress,
              uploadFailed: item.failed,
            )
          else
            Image.file(
              File(item.path),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => ColoredBox(
                color: palette.glassCardBg,
                child: Icon(
                  Icons.image_outlined,
                  color: palette.textSecondary,
                ),
              ),
            ),
          if (!item.isVideo && progress < 1)
            ColoredBox(
              color: const Color(0x55000000),
              child: Center(
                child: item.failed
                    ? const Icon(
                        Icons.error_outline,
                        color: Colors.white,
                        size: 34,
                      )
                    : _UploadProgressBadge(progress: progress),
              ),
            ),
          if (item.failed)
            Positioned(
              right: 4,
              top: 4,
              child: IconButton.filled(
                key: ValueKey('remove_pending_group_resource_${item.id}'),
                onPressed: () => setState(() => _pending.remove(item)),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0x990B1210),
                  minimumSize: const Size(28, 28),
                  padding: EdgeInsets.zero,
                ),
                icon: const Icon(Icons.close, size: 17, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFiles(JadeGlassPalette palette) => ListView.separated(
    padding: EdgeInsets.fromLTRB(
      12,
      8,
      12,
      MediaQuery.paddingOf(context).bottom + 94,
    ),
    itemCount: _pending.length + _items.length,
    separatorBuilder: (_, _) => const SizedBox(height: 9),
    itemBuilder: (context, index) {
      if (index < _pending.length) {
        return _buildPendingFileItem(_pending[index], palette);
      }
      final item = _items[index - _pending.length];
      return JadeGlassCard(
        radius: 18,
        child: Material(
          color: Colors.transparent,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 6,
            ),
            leading: _buildServerFilePreview(item, palette),
            title: Text(
              item.originalName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                '${_size(item.fileSize)} · ${item.uploaderId} · ${DateFormat('MM-dd HH:mm').format(item.createdAt)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: palette.textSecondary, fontSize: 12.5),
              ),
            ),
            trailing: IconButton(
              key: ValueKey('group_resource_actions_${item.id}'),
              onPressed: () => _showResourceActions(item),
              icon: Icon(Icons.more_horiz_rounded, color: palette.textSecondary),
            ),
            onTap: () => _openFile(item),
            onLongPress: () => _showResourceActions(item),
          ),
        ),
      );
    },
  );

  Widget _buildPendingFileItem(
    _PendingGroupResource item,
    JadeGlassPalette palette,
  ) {
    final progress = item.progress.clamp(0.0, 1.0);
    return JadeGlassCard(
      radius: 18,
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          key: ValueKey('pending_group_file_${item.id}'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 6,
          ),
          leading: _buildLocalFilePreview(item, palette),
          title: Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              item.failed
                  ? '上传失败'
                  : '${_size(item.size)} · 上传中 ${(progress * 100).floor()}%',
              style: TextStyle(
                color: item.failed ? palette.dangerFg : palette.accentIcon,
                fontSize: 12.5,
              ),
            ),
          ),
          trailing: item.failed
              ? IconButton(
                  onPressed: () => setState(() => _pending.remove(item)),
                  icon: Icon(Icons.close_rounded, color: palette.textSecondary),
                )
              : _UploadProgressBadge(progress: progress, size: 40),
        ),
      ),
    );
  }

  Widget _buildLocalFilePreview(
    _PendingGroupResource item,
    JadeGlassPalette palette,
  ) {
    if (item.isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Image.file(
          File(item.path),
          width: 48,
          height: 48,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fileIcon(item.isVideo, palette),
        ),
      );
    }
    if (item.isVideo) {
      return AppVideoPreview(
        source: item.path,
        isLocal: true,
        width: 48,
        height: 48,
        fileName: item.name,
        coverSource: item.coverPath,
        coverIsLocal: item.coverPath != null,
        uploadProgress: item.failed || item.progress >= 1
            ? null
            : item.progress,
        uploadFailed: item.failed,
      );
    }
    return _fileIcon(false, palette);
  }

  Widget _buildServerFilePreview(
    GroupResource item,
    JadeGlassPalette palette,
  ) {
    final url = _repository.downloadUrl(item.id);
    final localPath = _validLocalPath(item);
    if (item.isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: PhotoPreview(
          thumbnailSide: 128,
          maxDecodeSide: 192,
          image: localPath == null
              ? AppImageCache.provider(url)
              : FileImage(File(localPath)),
          width: 48,
          height: 48,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fileIcon(false, palette),
        ),
      );
    }
    if (item.isVideo) {
      return AppVideoPreview(
        source: localPath ?? url,
        isLocal: localPath != null,
        width: 48,
        height: 48,
        fileName: item.originalName,
        coverSource: _coverSource(item),
        coverIsLocal: _validCoverPath(item) != null,
        autoCacheRemote: localPath == null,
        onLongPress: () => _showResourceActions(item),
      );
    }
    return _fileIcon(false, palette);
  }

  String? _validLocalPath(GroupResource item) {
    final path = item.localPath;
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    return file.existsSync() && file.lengthSync() > 0 ? path : null;
  }

  String? _validCoverPath(GroupResource item) {
    final path = item.coverLocalPath;
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    return file.existsSync() && file.lengthSync() > 0 ? path : null;
  }

  String? _coverSource(GroupResource item) {
    final localPath = _validCoverPath(item);
    if (localPath != null) return localPath;
    return item.hasCover ? _repository.coverUrl(item.id) : null;
  }

  Widget _fileIcon(bool video, JadeGlassPalette palette) => JadeGlassIconBox(
    icon: video ? Icons.play_circle_outline : Icons.insert_drive_file_outlined,
    background: video
        ? palette.tealTileBg
        : (palette.isDark ? const Color(0x33F59E0B) : const Color(0xFFFFF4DE)),
    color: video
        ? palette.tealIcon
        : (palette.isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706)),
    size: 48,
    iconSize: 24,
    radius: 12,
  );
}

class _UploadProgressBadge extends StatelessWidget {
  const _UploadProgressBadge({required this.progress, this.size = 54});

  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: Color(0x99000000),
      shape: BoxShape.circle,
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        SizedBox.square(
          dimension: size - 10,
          child: CircularProgressIndicator(
            value: progress,
            strokeWidth: 3,
            color: Colors.white,
            backgroundColor: Colors.white24,
          ),
        ),
        Text(
          '${(progress * 100).floor()}%',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _PendingGroupResource {
  const _PendingGroupResource({
    required this.id,
    required this.path,
    required this.name,
    required this.size,
    required this.kind,
    required this.progress,
    this.coverPath,
    this.failed = false,
  });

  final String id;
  final String path;
  final String name;
  final int size;
  final GroupResourceUploadKind kind;
  final double progress;
  final String? coverPath;
  final bool failed;

  bool get isVideo =>
      kind == GroupResourceUploadKind.video || isVideoPath(path);
  bool get isImage {
    if (kind == GroupResourceUploadKind.photo) return true;
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  _PendingGroupResource copyWith({
    double? progress,
    String? coverPath,
    bool? failed,
  }) => _PendingGroupResource(
    id: id,
    path: path,
    name: name,
    size: size,
    kind: kind,
    progress: progress ?? this.progress,
    coverPath: coverPath ?? this.coverPath,
    failed: failed ?? this.failed,
  );
}
