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

import '../../../api/getGroupMemberAPI.dart';
import '../../../core/cache/app_image_cache.dart';
import '../../../shared/widgets/photo_preview.dart';
import '../../../shared/widgets/user_avatar.dart';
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

enum _AlbumFilter { all, photo, video }

enum _FileCategory { all, document, spreadsheet, media, archiveOther }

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
  final TextEditingController _searchCtrl = TextEditingController();
  List<GroupResource> _items = const [];
  final List<_PendingGroupResource> _pending = [];
  bool _loading = true;
  bool _uploading = false;
  bool _membersFetched = false;
  double? _progress;

  _AlbumFilter _albumFilter = _AlbumFilter.all;
  _FileCategory _fileCategory = _FileCategory.all;
  String? _selectedUploaderId;
  String _query = '';

  bool get _isAlbum => widget.type == GroupResourceType.album;

  @override
  void initState() {
    super.initState();
    _items = _repository.loadCached(widget.groupId, widget.type);
    _loading = _items.isEmpty;
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _ensureGroupMembers() async {
    if (_membersFetched ||
        widget.groupId <= 0 ||
        (GlobalUtil().token ?? '').trim().isEmpty) {
      return;
    }
    final cached = GlobalUtil().getGroupMembers(widget.groupId);
    final hasAllUploaders =
        cached.isNotEmpty &&
        _items.every(
          (item) =>
              item.uploaderId.trim().isEmpty ||
              cached.any((m) => m.userId == item.uploaderId.trim()),
        );
    if (hasAllUploaders) {
      _membersFetched = true;
      return;
    }
    _membersFetched = true;
    try {
      final members = await getGroupMembers(widget.groupId);
      if (members.isNotEmpty) {
        GlobalUtil().addGroupMembers(widget.groupId, members);
        if (mounted) setState(() {});
      }
    } catch (_) {
      // Offline or test environment: fall back to cached profiles gracefully.
    }
  }

  Future<void> _load() async {
    if (mounted && _items.isEmpty) setState(() => _loading = true);
    try {
      final items = await _repository.list(widget.groupId, widget.type);
      if (mounted) {
        setState(() {
          _items = items;
          if (_selectedUploaderId != null &&
              !_items.any((e) => e.uploaderId == _selectedUploaderId)) {
            _selectedUploaderId = null;
          }
        });
      }
      _ensureGroupMembers();
    } catch (error) {
      if (mounted) _message('加载失败：$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // -------------------- Classification & Metadata Helpers --------------------

  String _extOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) return '';
    return fileName.substring(dot + 1).trim().toLowerCase();
  }

  _FileCategory _classifyFile(GroupResource item) {
    final ext = _extOf(item.originalName);
    if (const {'xls', 'xlsx', 'csv', 'numbers', 'ods'}.contains(ext)) {
      return _FileCategory.spreadsheet;
    }
    if (const {
          'pdf',
          'doc',
          'docx',
          'ppt',
          'pptx',
          'txt',
          'md',
          'rtf',
          'pages',
          'key',
        }.contains(ext) ||
        item.mimeType.contains('pdf') ||
        item.mimeType.contains('word') ||
        item.mimeType.contains('text/')) {
      return _FileCategory.document;
    }
    if (item.isVideo ||
        item.isImage ||
        item.mimeType.startsWith('audio/') ||
        const {
          'mp4',
          'mov',
          'm4v',
          'avi',
          'mkv',
          'mp3',
          'wav',
          'm4a',
          'aac',
          'flac',
          'ogg',
        }.contains(ext)) {
      return _FileCategory.media;
    }
    return _FileCategory.archiveOther;
  }

  String _uploaderDisplayName(String uploaderId) {
    final trimmed = uploaderId.trim();
    if (trimmed.isEmpty) return '群成员';
    final me = GlobalUtil().userName;
    if (me != null && me.isNotEmpty && trimmed == me) {
      final myNick = GlobalUtil().userInfoModel.nickName?.trim() ?? '';
      return myNick.isNotEmpty ? myNick : '我';
    }
    for (final m in GlobalUtil().getGroupMembers(widget.groupId)) {
      if (m.userId.trim() == trimmed && m.groupNickName.trim().isNotEmpty) {
        return m.groupNickName.trim();
      }
    }
    final friends = GlobalUtil().userInfoModel.friendListData;
    if (friends != null) {
      for (final f in friends) {
        if (f.userName == trimmed) {
          final remark = f.remarks?.trim() ?? '';
          if (remark.isNotEmpty) return remark;
          final nick = f.nickName?.trim() ?? '';
          if (nick.isNotEmpty) return nick;
          break;
        }
      }
    }
    return trimmed;
  }

  Widget _buildUploaderAvatar(
    String uploaderId, {
    required double radius,
    required double fontSize,
  }) {
    final name = _uploaderDisplayName(uploaderId);
    final url = UserAvatar.resolveUserAvatarUrl(
      uploaderId,
      groupId: widget.groupId,
    );
    final letterFallback = ColoredBox(
      color: _uploaderAvatarColor(uploaderId),
      child: Center(
        child: Text(
          name.characters.first,
          style: TextStyle(
            color: Colors.white,
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
    return UserAvatar(
      imageUrl: url,
      radius: radius,
      fallback: letterFallback,
    );
  }

  Color _uploaderAvatarColor(String uploaderId) {
    const palette = <Color>[
      Color(0xFFEC4899),
      Color(0xFF3B82F6),
      Color(0xFF8B5CF6),
      Color(0xFF10B981),
      Color(0xFFF59E0B),
      Color(0xFF06B6D4),
      Color(0xFFE11D48),
      Color(0xFF6366F1),
    ];
    final hash = uploaderId.codeUnits.fold<int>(0, (a, b) => a * 31 + b);
    return palette[hash.abs() % palette.length];
  }

  String _dateHeaderLabel(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(local.year, local.month, local.day);
    final diff = today.difference(target).inDays;
    final md = DateFormat('MM月dd日').format(local);
    if (diff == 0) return '今天 · $md';
    if (diff == 1) return '昨天 · $md';
    if (local.year == now.year) return md;
    return DateFormat('yyyy年MM月dd日').format(local);
  }

  String _dateGroupKey(DateTime dt) {
    final local = dt.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  List<_ResourceDateGroup> _groupByDate(List<GroupResource> items) {
    final sorted = List<GroupResource>.from(items)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final groups = <_ResourceDateGroup>[];
    final indexMap = <String, int>{};
    for (final item in sorted) {
      final key = _dateGroupKey(item.createdAt);
      final idx = indexMap[key];
      if (idx == null) {
        indexMap[key] = groups.length;
        groups.add(
          _ResourceDateGroup(
            key: key,
            label: _dateHeaderLabel(item.createdAt),
            items: [item],
          ),
        );
      } else {
        groups[idx].items.add(item);
      }
    }
    return groups;
  }

  List<GroupResource> get _filteredItems {
    final q = _query.trim().toLowerCase();
    return [
      for (final item in _items)
        if (_matchesFilters(item, q)) item,
    ];
  }

  bool _matchesFilters(GroupResource item, String q) {
    if (_selectedUploaderId != null && item.uploaderId != _selectedUploaderId) {
      return false;
    }
    if (_isAlbum) {
      if (_albumFilter == _AlbumFilter.photo && !item.isImage) return false;
      if (_albumFilter == _AlbumFilter.video && !item.isVideo) return false;
    } else {
      if (_fileCategory != _FileCategory.all &&
          _classifyFile(item) != _fileCategory) {
        return false;
      }
      if (q.isNotEmpty) {
        final nameMatch = item.originalName.toLowerCase().contains(q);
        final uploaderMatch =
            item.uploaderId.toLowerCase().contains(q) ||
            _uploaderDisplayName(item.uploaderId).toLowerCase().contains(q);
        if (!nameMatch && !uploaderMatch) return false;
      }
    }
    return true;
  }

  Future<void> _pickUploaderFilter() async {
    final counts = <String, int>{};
    for (final item in _items) {
      counts[item.uploaderId] = (counts[item.uploaderId] ?? 0) + 1;
    }
    final uploaders = counts.keys.toList()
      ..sort((a, b) => (counts[b] ?? 0).compareTo(counts[a] ?? 0));

    final picked = await showAppMenu<String>(
      context: context,
      title: '按上传人筛选',
      items: (ctx) => [
        ListTile(
          key: const ValueKey('uploader_filter_all'),
          leading: const Icon(Icons.groups_rounded),
          title: Text('全部成员（${_items.length}）'),
          trailing: _selectedUploaderId == null
              ? const Icon(Icons.check_rounded)
              : null,
          onTap: () => Navigator.pop(ctx, '__all__'),
        ),
        for (final uid in uploaders)
          ListTile(
            key: ValueKey('uploader_filter_$uid'),
            leading: _buildUploaderAvatar(uid, radius: 15, fontSize: 12),
            title: Text(_uploaderDisplayName(uid)),
            subtitle: Text('共上传 ${counts[uid]} 项'),
            trailing: _selectedUploaderId == uid
                ? const Icon(Icons.check_rounded)
                : null,
            onTap: () => Navigator.pop(ctx, uid),
          ),
      ],
    );
    if (!mounted || picked == null) return;
    setState(() {
      _selectedUploaderId = picked == '__all__' ? null : picked;
    });
  }

  // -------------------- Upload & Resource Actions --------------------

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
    final uploader = _uploaderDisplayName(item.uploaderId);
    final uploadedAt = DateFormat('yyyy-MM-dd HH:mm').format(
      item.createdAt.toLocal(),
    );
    final action = await showAppMenu<String>(
      context: context,
      title: item.originalName.isNotEmpty ? item.originalName : '资源操作',
      items: (context) => [
        ListTile(
          dense: true,
          leading: _buildUploaderAvatar(
            item.uploaderId,
            radius: 15,
            fontSize: 12,
          ),
          title: Text('上传人：$uploader'),
          subtitle: Text('$uploadedAt · ${_size(item.fileSize)}'),
        ),
        ListTile(
          key: ValueKey('save_group_resource_${item.id}'),
          leading: const Icon(Icons.download_rounded),
          title: Text(item.type == GroupResourceType.file ? '保存文件' : '保存到本地'),
          onTap: () => Navigator.pop(context, 'save'),
        ),
        if (item.canDelete)
          ListTile(
            key: ValueKey('delete_group_resource_${item.id}'),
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

  // -------------------- Scheme A UI Build --------------------

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final accent = skin.suite != 0
        ? skin.spec.accent(palette.isDark)
        : palette.accentIcon;
    final accentEnd = skin.suite != 0
        ? (palette.isDark ? skin.spec.accentEndDark : skin.spec.accentEndLight)
        : const Color(0xFF10B981);
    final filtered = _filteredItems;
    final hasAnyData = _items.isNotEmpty || _pending.isNotEmpty;

    return JadeGlassPageScaffold(
      title: _isAlbum ? '群相册' : '群文件',
      trailing: _items.isNotEmpty
          ? Material(
              color: palette.glassCardBg,
              shape: StadiumBorder(
                side: BorderSide(
                  color: _selectedUploaderId != null
                      ? accent
                      : palette.glassCardBorder,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('group_resource_uploader_filter'),
                onTap: _pickUploaderFilter,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.person_outline_rounded,
                        size: 14.5,
                        color: accent,
                      ),
                      const SizedBox(width: 4),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 72),
                        child: Text(
                          _selectedUploaderId == null
                              ? '上传人'
                              : _uploaderDisplayName(_selectedUploaderId!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: accent,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.arrow_drop_down_rounded,
                        size: 16,
                        color: accent,
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null,
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (_progress != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _progress,
                    color: accent,
                    backgroundColor: palette.softChipBg,
                  ),
                ),
              ),

            if (hasAnyData) ...[
              if (!_isAlbum)
                _buildFileSearchBar(palette, accent),
              _buildCategoryBar(palette, accent, accentEnd),
            ],

            Expanded(
              child: _loading && _pending.isEmpty
                  ? Center(child: CircularProgressIndicator(color: accent))
                  : !hasAnyData
                  ? _buildEmptyState(
                      palette,
                      accent,
                      _isAlbum ? '暂无群照片或视频' : '暂无群文件',
                      _isAlbum
                          ? '上传照片或视频后，会自动按时间轴与类型整理'
                          : '上传文档、表格或压缩包后，会自动归类并记录上传人',
                    )
                  : filtered.isEmpty && _pending.isEmpty
                  ? _buildEmptyState(
                      palette,
                      accent,
                      '当前筛选条件下暂无内容',
                      '可切换分类或重置上传人筛选查看全部',
                      showReset: true,
                    )
                  : RefreshIndicator(
                      color: accent,
                      onRefresh: _load,
                      child: _isAlbum
                          ? _buildAlbumTimeline(
                              palette,
                              accent,
                              accentEnd,
                              filtered,
                            )
                          : _buildFilesTimeline(
                              palette,
                              accent,
                              accentEnd,
                              filtered,
                            ),
                    ),
            ),

            // Single unified frosted bottom upload CTA dock
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: palette.glassCardBg.withValues(
                  alpha: palette.isDark ? 0.90 : 0.86,
                ),
                border: Border(top: BorderSide(color: palette.glassCardBorder)),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const ValueKey('group_resource_upload_cta'),
                  borderRadius: BorderRadius.circular(16),
                  onTap: _uploading ? null : _chooseAndUpload,
                  child: Ink(
                    height: 46,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: _uploading
                          ? null
                          : LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [accent, accentEnd],
                            ),
                      color: _uploading ? palette.softChipBg : null,
                      boxShadow: _uploading
                          ? null
                          : [
                              BoxShadow(
                                color: accent.withValues(alpha: 0.28),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ],
                    ),
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isAlbum
                                ? Icons.add_to_photos_outlined
                                : Icons.upload_file_rounded,
                            size: 19,
                            color: _uploading
                                ? palette.textSecondary
                                : Colors.white,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            _uploading
                                ? '正在上传…'
                                : (_isAlbum ? '上传照片或视频' : '上传文件'),
                            style: TextStyle(
                              color: _uploading
                                  ? palette.textSecondary
                                  : Colors.white,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildFileSearchBar(JadeGlassPalette palette, Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      child: Container(
        decoration: BoxDecoration(
          color: palette.glassCardBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: palette.glassCardBorder),
        ),
        child: TextField(
          key: const ValueKey('group_file_search'),
          controller: _searchCtrl,
          style: TextStyle(color: palette.textPrimary, fontSize: 13.5),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: Icon(Icons.search_rounded, size: 19, color: accent),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    tooltip: '清空搜索',
                    icon: Icon(
                      Icons.close_rounded,
                      size: 17,
                      color: palette.textSecondary,
                    ),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                  )
                : null,
            hintText: '搜索文件名或上传人',
            hintStyle: TextStyle(color: palette.textSecondary, fontSize: 13),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 11,
            ),
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
    );
  }

  Widget _buildCategoryBar(
    JadeGlassPalette palette,
    Color accent,
    Color accentEnd,
  ) {
    final baseItems = _selectedUploaderId == null
        ? _items
        : _items.where((e) => e.uploaderId == _selectedUploaderId).toList();

    Widget pill({
      required Key key,
      required String label,
      required bool active,
      required VoidCallback onTap,
    }) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: active
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [accent, accentEnd],
                    )
                  : null,
              color: active ? null : palette.glassCardBg,
              border: Border.all(
                color: active ? Colors.transparent : palette.glassCardBorder,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.24),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : palette.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
    }

    if (_isAlbum) {
      final photoCount = baseItems.where((e) => e.isImage).length;
      final videoCount = baseItems.where((e) => e.isVideo).length;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
        child: Row(
          children: [
            pill(
              key: const ValueKey('album_filter_all'),
              label: '全部 ${baseItems.length}',
              active: _albumFilter == _AlbumFilter.all,
              onTap: () => setState(() => _albumFilter = _AlbumFilter.all),
            ),
            const SizedBox(width: 8),
            pill(
              key: const ValueKey('album_filter_photo'),
              label: '照片 $photoCount',
              active: _albumFilter == _AlbumFilter.photo,
              onTap: () => setState(() => _albumFilter = _AlbumFilter.photo),
            ),
            const SizedBox(width: 8),
            pill(
              key: const ValueKey('album_filter_video'),
              label: '视频 $videoCount',
              active: _albumFilter == _AlbumFilter.video,
              onTap: () => setState(() => _albumFilter = _AlbumFilter.video),
            ),
          ],
        ),
      );
    }

    int countCat(_FileCategory cat) =>
        baseItems.where((e) => _classifyFile(e) == cat).length;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Row(
        children: [
          pill(
            key: const ValueKey('file_cat_all'),
            label: '全部 ${baseItems.length}',
            active: _fileCategory == _FileCategory.all,
            onTap: () => setState(() => _fileCategory = _FileCategory.all),
          ),
          const SizedBox(width: 8),
          pill(
            key: const ValueKey('file_cat_document'),
            label: '文档 ${countCat(_FileCategory.document)}',
            active: _fileCategory == _FileCategory.document,
            onTap: () => setState(() => _fileCategory = _FileCategory.document),
          ),
          const SizedBox(width: 8),
          pill(
            key: const ValueKey('file_cat_spreadsheet'),
            label: '表格 ${countCat(_FileCategory.spreadsheet)}',
            active: _fileCategory == _FileCategory.spreadsheet,
            onTap: () =>
                setState(() => _fileCategory = _FileCategory.spreadsheet),
          ),
          const SizedBox(width: 8),
          pill(
            key: const ValueKey('file_cat_media'),
            label: '音视频 ${countCat(_FileCategory.media)}',
            active: _fileCategory == _FileCategory.media,
            onTap: () => setState(() => _fileCategory = _FileCategory.media),
          ),
          const SizedBox(width: 8),
          pill(
            key: const ValueKey('file_cat_other'),
            label: '压缩/其他 ${countCat(_FileCategory.archiveOther)}',
            active: _fileCategory == _FileCategory.archiveOther,
            onTap: () =>
                setState(() => _fileCategory = _FileCategory.archiveOther),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    JadeGlassPalette palette,
    Color accent,
    String title,
    String subtitle, {
    bool showReset = false,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: JadeGlassCard(
          radius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: palette.isDark ? 0.22 : 0.12),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  _isAlbum
                      ? Icons.photo_library_outlined
                      : Icons.folder_open_rounded,
                  size: 30,
                  color: accent,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12.5,
                  height: 1.45,
                ),
              ),
              if (showReset) ...[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() {
                      _query = '';
                      _albumFilter = _AlbumFilter.all;
                      _fileCategory = _FileCategory.all;
                      _selectedUploaderId = null;
                    });
                  },
                  child: Text(
                    '重置筛选',
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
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

  Widget _buildDateHeader(
    String label,
    String countText,
    JadeGlassPalette palette,
    Color accent,
    Color accentEnd,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [accent, accentEnd]),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            countText,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // -------------------- Album Scheme A Timeline --------------------

  Widget _buildAlbumTimeline(
    JadeGlassPalette palette,
    Color accent,
    Color accentEnd,
    List<GroupResource> items,
  ) {
    final groups = _groupByDate(items);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 20),
      children: [
        if (_pending.isNotEmpty) ...[
          _buildDateHeader(
            '正在上传',
            '${_pending.length} 项',
            palette,
            accent,
            accentEnd,
          ),
          _buildTwoColumnGrid([
            for (final pItem in _pending)
              _buildPendingAlbumCard(pItem, palette),
          ]),
          const SizedBox(height: 10),
        ],
        for (final group in groups) ...[
          _buildDateHeader(
            group.label,
            '${group.items.length} 项',
            palette,
            accent,
            accentEnd,
          ),
          _buildTwoColumnGrid([
            for (final item in group.items)
              _buildAlbumMediaCard(item, palette),
          ]),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildTwoColumnGrid(List<Widget> children) {
    final rows = <Widget>[];
    for (int i = 0; i < children.length; i += 2) {
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: i + 2 < children.length ? 10 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: children[i]),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < children.length
                    ? children[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _buildAlbumMediaCard(GroupResource item, JadeGlassPalette palette) {
    final url = _repository.downloadUrl(item.id);
    final localPath = _validLocalPath(item);
    final uploader = _uploaderDisplayName(item.uploaderId);
    final timeStr = DateFormat('HH:mm').format(item.createdAt.toLocal());

    return Container(
      key: ValueKey('group_album_card_${item.id}'),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.glassCardBorder),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1.24,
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
                        color: palette.softChipBg,
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ),
                // Top-left media type tag
                Positioned(
                  top: 7,
                  left: 7,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x990F172A),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          item.isVideo
                              ? Icons.videocam_rounded
                              : Icons.photo_rounded,
                          size: 11,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          item.isVideo ? '视频' : '照片',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Top-right clean overflow action pill (replaces bare trash icon)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Material(
                    color: const Color(0x8A0F172A),
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: ValueKey('group_resource_actions_${item.id}'),
                      onTap: () => _showResourceActions(item),
                      child: const SizedBox(
                        width: 26,
                        height: 26,
                        child: Icon(
                          Icons.more_horiz_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Frosted footer with uploader + exact upload time
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: Row(
              children: [
                _buildUploaderAvatar(
                  item.uploaderId,
                  radius: 9,
                  fontSize: 9.5,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    uploader,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  timeStr,
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingAlbumCard(
    _PendingGroupResource item,
    JadeGlassPalette palette,
  ) {
    final progress = item.progress.clamp(0.0, 1.0);
    return Container(
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.glassCardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1.24,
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
                    uploadProgress: item.failed || progress >= 1
                        ? null
                        : progress,
                    uploadFailed: item.failed,
                  )
                else
                  Image.file(
                    File(item.path),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => ColoredBox(
                      color: palette.softChipBg,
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
                              size: 32,
                            )
                          : _UploadProgressBadge(progress: progress),
                    ),
                  ),
                if (item.failed)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: IconButton.filled(
                      key: ValueKey('remove_pending_group_resource_${item.id}'),
                      onPressed: () => setState(() => _pending.remove(item)),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0x990B1210),
                        minimumSize: const Size(26, 26),
                        padding: EdgeInsets.zero,
                      ),
                      icon: const Icon(
                        Icons.close,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: Text(
              item.failed ? '上传失败' : '上传中 ${(progress * 100).floor()}%',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: item.failed ? palette.dangerFg : palette.accentIcon,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------- Files Scheme A Timeline --------------------

  Widget _buildFilesTimeline(
    JadeGlassPalette palette,
    Color accent,
    Color accentEnd,
    List<GroupResource> items,
  ) {
    final groups = _groupByDate(items);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 20),
      children: [
        if (_pending.isNotEmpty) ...[
          _buildDateHeader(
            '正在上传',
            '${_pending.length} 个文件',
            palette,
            accent,
            accentEnd,
          ),
          for (final pItem in _pending) ...[
            _buildPendingFileItem(pItem, palette),
            const SizedBox(height: 9),
          ],
        ],
        for (final group in groups) ...[
          _buildDateHeader(
            group.label,
            '${group.items.length} 个文件',
            palette,
            accent,
            accentEnd,
          ),
          for (final item in group.items) ...[
            _buildFileCard(item, palette, accent),
            const SizedBox(height: 9),
          ],
          const SizedBox(height: 4),
        ],
      ],
    );
  }

  Widget _buildFileCard(
    GroupResource item,
    JadeGlassPalette palette,
    Color accent,
  ) {
    final uploader = _uploaderDisplayName(item.uploaderId);
    final timeStr = DateFormat('HH:mm').format(item.createdAt.toLocal());

    return Material(
      key: ValueKey('group_file_card_${item.id}'),
      color: palette.glassCardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: palette.glassCardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openFile(item),
        onLongPress: () => _showResourceActions(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              _buildServerFilePreview(item, palette),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.originalName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(3, 1.5, 6, 1.5),
                          decoration: BoxDecoration(
                            color: accent.withValues(
                              alpha: palette.isDark ? 0.22 : 0.11,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildUploaderAvatar(
                                item.uploaderId,
                                radius: 7.5,
                                fontSize: 8.5,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                uploader,
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${_size(item.fileSize)} · $timeStr',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Material(
                color: palette.softChipBg,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('group_resource_actions_${item.id}'),
                  onTap: () => _showResourceActions(item),
                  child: SizedBox(
                    width: 30,
                    height: 30,
                    child: Icon(
                      Icons.more_horiz_rounded,
                      size: 18,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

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
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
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
                fontSize: 12,
              ),
            ),
          ),
          trailing: item.failed
              ? IconButton(
                  onPressed: () => setState(() => _pending.remove(item)),
                  icon: Icon(Icons.close_rounded, color: palette.textSecondary),
                )
              : _UploadProgressBadge(progress: progress, size: 38),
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
        borderRadius: BorderRadius.circular(12),
        child: Image.file(
          File(item.path),
          width: 44,
          height: 44,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _styledFileBadge(item.name, palette),
        ),
      );
    }
    if (item.isVideo) {
      return AppVideoPreview(
        source: item.path,
        isLocal: true,
        width: 44,
        height: 44,
        fileName: item.name,
        coverSource: item.coverPath,
        coverIsLocal: item.coverPath != null,
        uploadProgress: item.failed || item.progress >= 1
            ? null
            : item.progress,
        uploadFailed: item.failed,
      );
    }
    return _styledFileBadge(item.name, palette);
  }

  Widget _buildServerFilePreview(
    GroupResource item,
    JadeGlassPalette palette,
  ) {
    final url = _repository.downloadUrl(item.id);
    final localPath = _validLocalPath(item);
    if (item.isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: PhotoPreview(
          thumbnailSide: 128,
          maxDecodeSide: 192,
          image: localPath == null
              ? AppImageCache.provider(url)
              : FileImage(File(localPath)),
          width: 44,
          height: 44,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) =>
              _styledFileBadge(item.originalName, palette),
        ),
      );
    }
    if (item.isVideo) {
      return AppVideoPreview(
        source: localPath ?? url,
        isLocal: localPath != null,
        width: 44,
        height: 44,
        fileName: item.originalName,
        coverSource: _coverSource(item),
        coverIsLocal: _validCoverPath(item) != null,
        autoCacheRemote: localPath == null,
        onLongPress: () => _showResourceActions(item),
      );
    }
    return _styledFileBadge(item.originalName, palette);
  }

  Widget _styledFileBadge(String fileName, JadeGlassPalette palette) {
    final ext = _extOf(fileName);
    final (String tag, List<Color> grad, IconData? icon) = switch (ext) {
      'pdf' => ('PDF', [const Color(0xFFF43F5E), const Color(0xFFE11D48)], null),
      'doc' || 'docx' => (
        'DOC',
        [const Color(0xFF3B82F6), const Color(0xFF1D4ED8)],
        null,
      ),
      'xls' || 'xlsx' || 'csv' => (
        'XLS',
        [const Color(0xFF10B981), const Color(0xFF047857)],
        null,
      ),
      'ppt' || 'pptx' => (
        'PPT',
        [const Color(0xFFF97316), const Color(0xFFEA580C)],
        null,
      ),
      'zip' || 'rar' || '7z' || 'tar' || 'gz' => (
        'ZIP',
        [const Color(0xFFF59E0B), const Color(0xFFD97706)],
        null,
      ),
      'mp3' || 'wav' || 'm4a' || 'aac' || 'flac' => (
        'MP3',
        [const Color(0xFF8B5CF6), const Color(0xFF6D28D9)],
        null,
      ),
      'txt' || 'md' => (
        'TXT',
        [const Color(0xFF06B6D4), const Color(0xFF0E7490)],
        null,
      ),
      _ => (
        ext.isNotEmpty && ext.length <= 4 ? ext.toUpperCase() : '',
        [const Color(0xFF64748B), const Color(0xFF475569)],
        ext.isEmpty || ext.length > 4 ? Icons.insert_drive_file_rounded : null,
      ),
    };

    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: grad,
        ),
        boxShadow: [
          BoxShadow(
            color: grad.first.withValues(alpha: 0.28),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: icon != null
          ? Icon(icon, color: Colors.white, size: 22)
          : Text(
              tag,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
            ),
    );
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
    final coverLocal = _validCoverPath(item);
    if (coverLocal != null) return coverLocal;
    return item.hasCover ? _repository.coverUrl(item.id) : null;
  }
}

class _ResourceDateGroup {
  _ResourceDateGroup({
    required this.key,
    required this.label,
    required this.items,
  });

  final String key;
  final String label;
  final List<GroupResource> items;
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
