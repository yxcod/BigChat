import '../../square/square.dart';
import 'package:flutter_base/core/network/media_capacity.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/media/video_media.dart';
import '../../../shared/widgets/app_modal.dart';
import '../../../shared/widgets/app_video_player.dart';
import '../../../shared/widgets/fullscreen_image_viewer.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../data/moment_media_uploader.dart';
import '../data/moments_repository.dart';
import '../domain/moment.dart';
import 'moment_location_picker_page.dart';

class MomentComposerPage extends StatefulWidget {
  const MomentComposerPage({
    super.key,
    required this.repository,
    required this.authorId,
    required this.authorName,
    required this.authorAvatarUrl,
    this.mediaUploader,
    this.locationLoader,
  });

  final MomentsRepository repository;
  final String authorId;
  final String authorName;
  final String authorAvatarUrl;
  final MomentMediaUploader? mediaUploader;
  final NearbyPlacesLoader? locationLoader;

  @override
  State<MomentComposerPage> createState() => _MomentComposerPageState();
}

class _MomentComposerPageState extends State<MomentComposerPage> {
  final TextEditingController _contentController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();
  final List<String> _mediaPaths = [];
  MomentVisibility _visibility = MomentVisibility.public;
  String? _location;
  bool _isPublishing = false;
  bool _alsoSquare = false;
  double _publishProgress = 0;
  String _publishStatus = '';

  bool get _canPublish =>
      _contentController.text.trim().isNotEmpty || _mediaPaths.isNotEmpty;

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_mediaPaths.any(isVideoPath)) return;
    final remaining = 9 - _mediaPaths.length;
    if (remaining <= 0) return;
    final images = await _imagePicker.pickMultiImage(
      imageQuality: 85,
      maxWidth: 2048,
      maxHeight: 2048,
    );
    if (!mounted || images.isEmpty) return;
    setState(() {
      _mediaPaths.addAll(images.take(remaining).map((image) => image.path));
    });
  }

  Future<void> _pickVideo() async {
    try {
      final video = await _imagePicker.pickVideo(source: ImageSource.gallery);
      if (video == null) return;
      await validateVideoFile(video.path);
      if (mounted) {
        setState(() {
          _mediaPaths
            ..clear()
            ..add(video.path);
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('无法选择视频：$error'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _chooseMedia() async {
    final choice = await showAppMenu<String>(
      context: context,
      title: '添加到动态',
      items: (context) => [
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('选择图片'),
          subtitle: const Text('最多9张'),
          onTap: () => Navigator.pop(context, 'image'),
        ),
        ListTile(
          leading: const Icon(Icons.video_library_outlined),
          title: const Text('选择视频'),
          subtitle: const Text('单个视频不超过4GB'),
          onTap: () => Navigator.pop(context, 'video'),
        ),
      ],
    );
    if (choice == 'image') await _pickImages();
    if (choice == 'video') await _pickVideo();
  }

  Future<void> _publish() async {
    if (!_canPublish || _isPublishing) return;
    setState(() {
      _isPublishing = true;
      _publishProgress = 0;
      _publishStatus = _mediaPaths.isEmpty ? '正在发布动态' : '正在准备媒体';
    });
    try {
      final uploadedMedia = _mediaPaths.isEmpty
          ? const <MomentUploadedMedia>[]
          : await (widget.mediaUploader ?? ServerMomentMediaUploader()).upload(
              authorId: widget.authorId,
              localPaths: _mediaPaths,
              onProgress: (progress, status) {
                if (!mounted) return;
                setState(() {
                  _publishProgress = progress * 0.96;
                  _publishStatus = status;
                });
              },
            );
      final mediaPaths = uploadedMedia.map((item) => item.url).toList();
      if (mounted) {
        setState(() {
          _publishProgress = 0.98;
          _publishStatus = '正在发布动态';
        });
      }
      await widget.repository.publish(
        MomentDraft(
          authorId: widget.authorId,
          authorName: widget.authorName,
          authorAvatarUrl: widget.authorAvatarUrl,
          content: _contentController.text,
          mediaPaths: mediaPaths,
          mediaThumbnailUrls: {
            for (final item in uploadedMedia)
              if (item.thumbnailUrl?.isNotEmpty == true)
                item.url: item.thumbnailUrl!,
          },
          localMediaPaths: {
            for (final item in uploadedMedia)
              if (item.localPath?.isNotEmpty == true) item.url: item.localPath!,
          },
          localThumbnailPaths: {
            for (final item in uploadedMedia)
              if (item.localThumbnailPath?.isNotEmpty == true)
                item.url: item.localThumbnailPath!,
          },
          visibility: _visibility,
          location: _location,
        ),
      );
      if (mounted && _alsoSquare) {
        await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => SquareComposer(
              initial: _contentController.text,
              paths: List.of(_mediaPaths),
              video: _mediaPaths.any(isVideoPath),
            ),
          ),
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(uploadFailure(error, '发布失败：$error')),
          duration: const Duration(seconds: 2),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isPublishing = false;
          _publishProgress = 0;
          _publishStatus = '';
        });
      }
    }
  }

  Future<void> _chooseVisibility() async {
    final selected = await showAppMenu<MomentVisibility>(
      context: context,
      title: '谁可以看',
      items: (context) => [
        ...MomentVisibility.values.map(
          (visibility) => ListTile(
            title: Text(_visibilityLabel(visibility)),
            trailing: visibility == _visibility
                ? Icon(
                    Icons.check,
                    color: JadeGlassPalette.of(context).accentIcon,
                  )
                : null,
            onTap: () => Navigator.pop(context, visibility),
          ),
        ),
      ],
    );
    if (selected != null && mounted) {
      setState(() => _visibility = selected);
    }
  }

  Future<void> _editLocation() async {
    final location = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => MomentLocationPickerPage(
          selectedLocation: _location,
          loader: widget.locationLoader,
        ),
      ),
    );
    if (location != null && mounted) {
      setState(() => _location = location.isEmpty ? null : location);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '发布动态',
      leading: TextButton(
        onPressed: () => Navigator.maybePop(context),
        style: TextButton.styleFrom(
          foregroundColor: palette.textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(48, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          '取消',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 15.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      trailing: SizedBox(
        height: 34,
        child: FilledButton(
          key: const Key('publish_moment_button'),
          onPressed: _canPublish && !_isPublishing ? _publish : null,
          style: FilledButton.styleFrom(
            backgroundColor: palette.accentIcon,
            foregroundColor: Colors.white,
            disabledBackgroundColor: palette.slateTileBg,
            disabledForegroundColor: palette.textSecondary,
            minimumSize: const Size(62, 34),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
          ),
          child: _isPublishing
              ? Text(
                  '${(_publishProgress * 100).round()}%',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                )
              : const Text(
                  '发布',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          12,
          8,
          12,
          MediaQuery.paddingOf(context).bottom + 28,
        ),
        children: [
          if (_isPublishing) ...[
            JadeGlassCard(
              radius: 16,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: _publishProgress,
                      color: palette.accentIcon,
                      backgroundColor: palette.emeraldTileBg,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _publishStatus,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          JadeGlassCard(
            radius: 22,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('moment_content_field'),
                  controller: _contentController,
                  autofocus: true,
                  minLines: 5,
                  maxLines: 10,
                  maxLength: 1000,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 16,
                    height: 1.5,
                  ),
                  decoration: InputDecoration(
                    hintText: '记录这一刻的想法……',
                    hintStyle: TextStyle(color: palette.textSecondary),
                    border: InputBorder.none,
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                _MediaGrid(
                  paths: _mediaPaths,
                  palette: palette,
                  onAdd: _chooseMedia,
                  onRemove: (path) => setState(() => _mediaPaths.remove(path)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          JadeGlassCard(
            radius: 20,
            child: Material(
              color: Colors.transparent,
              child: Column(
                children: [
                  ListTile(
                    key: const Key('moment_location_button'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    leading: JadeGlassIconBox(
                      icon: Icons.location_on_outlined,
                      background: palette.emeraldTileBg,
                      color: palette.accentIcon,
                      size: 40,
                      iconSize: 21,
                      radius: 12,
                    ),
                    title: Text(
                      '所在位置',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 150),
                          child: Text(
                            _location ?? '不显示',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _location != null
                                  ? palette.accentIcon
                                  : palette.textSecondary,
                              fontSize: 14,
                              fontWeight: _location != null
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: palette.textSecondary,
                        ),
                      ],
                    ),
                    onTap: _editLocation,
                  ),
                  Divider(
                    height: 1,
                    indent: 68,
                    endIndent: 16,
                    color: palette.divider,
                  ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    leading: JadeGlassIconBox(
                      icon: Icons.visibility_outlined,
                      background: palette.tealTileBg,
                      color: palette.tealIcon,
                      size: 40,
                      iconSize: 21,
                      radius: 12,
                    ),
                    title: Text(
                      '谁可以看',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: palette.emeraldTileBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            _visibilityLabel(_visibility),
                            style: TextStyle(
                              color: palette.accentIcon,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: palette.textSecondary,
                        ),
                      ],
                    ),
                    onTap: _chooseVisibility,
                  ),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    title: const Text('同时发布到星广场'),
                    subtitle: const Text('动态发布后单独确认，广场内容可被陌生人看到'),
                    value: _alsoSquare,
                    onChanged: _isPublishing
                        ? null
                        : (v) => setState(() => _alsoSquare = v),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MediaGrid extends StatelessWidget {
  const _MediaGrid({
    required this.paths,
    required this.palette,
    required this.onAdd,
    required this.onRemove,
  });

  final List<String> paths;
  final JadeGlassPalette palette;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final hasVideo = paths.any(isVideoPath);
    final count = paths.length + (!hasVideo && paths.length < 9 ? 1 : 0);
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: count,
      itemBuilder: (context, index) {
        if (index == paths.length) {
          return Material(
            color: palette.softChipBg,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: const Key('add_moment_images'),
              onTap: onAdd,
              borderRadius: BorderRadius.circular(14),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.softChipBorder, width: 1),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 30,
                      color: palette.accentIcon,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '图片/视频',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        final path = paths[index];
        return Stack(
          fit: StackFit.expand,
          children: [
            if (isVideoPath(path))
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AppVideoPreview(
                  source: path,
                  isLocal: true,
                  width: double.infinity,
                  height: double.infinity,
                ),
              )
            else
              GestureDetector(
                onTap: () => showFullscreenImage(
                  context,
                  imageProvider: FileImage(File(path)),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.file(File(path), fit: BoxFit.cover),
                ),
              ),
            Positioned(
              top: 5,
              right: 5,
              child: InkWell(
                onTap: () => onRemove(path),
                child: const CircleAvatar(
                  radius: 12,
                  backgroundColor: Color(0x990B1210),
                  child: Icon(Icons.close, size: 15, color: Colors.white),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

String _visibilityLabel(MomentVisibility visibility) {
  return switch (visibility) {
    MomentVisibility.public => '公开',
    MomentVisibility.friendsOnly => '仅好友',
    MomentVisibility.private => '仅自己',
  };
}
