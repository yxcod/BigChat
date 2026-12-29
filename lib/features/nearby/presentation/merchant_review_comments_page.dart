import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../shared/widgets/app_modal.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../star_shop/skin.dart';
import '../../../core/cache/app_image_cache.dart';
import '../../../shared/widgets/photo_preview.dart';
import '../../../shared/widgets/fullscreen_image_viewer.dart';
import '../../../utils/gloabl.dart';
import '../data/merchant_review_image_uploader.dart';
import '../data/merchant_reviews_repository.dart';
import '../domain/merchant_review.dart';

typedef MerchantReviewCommentImageUrlBuilder =
    String Function(String userId, String imageName);

class MerchantReviewCommentsPage extends StatefulWidget {
  const MerchantReviewCommentsPage({
    super.key,
    required this.review,
    required this.repository,
    this.imageUploader,
    this.imageUrlBuilder,
    this.currentUserId,
  });

  final MerchantReview review;
  final MerchantReviewsRepository repository;
  final MerchantReviewImageUploader? imageUploader;
  final MerchantReviewCommentImageUrlBuilder? imageUrlBuilder;
  final String? currentUserId;

  @override
  State<MerchantReviewCommentsPage> createState() =>
      _MerchantReviewCommentsPageState();
}

class _MerchantReviewCommentsPageState
    extends State<MerchantReviewCommentsPage> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  late MerchantReview _review;
  bool _sending = false;
  String? _selectedImagePath;
  late final MerchantReviewImageUploader _imageUploader;

  String get _currentUserId =>
      widget.currentUserId?.trim() ?? GlobalUtil().userName?.trim() ?? '';

  @override
  void initState() {
    super.initState();
    _review = widget.review;
    _imageUploader =
        widget.imageUploader ?? ServerMerchantReviewImageUploader();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final content = _controller.text.trim();
    final selectedImagePath = _selectedImagePath;
    if ((content.isEmpty && selectedImagePath == null) || _sending) return;
    setState(() => _sending = true);
    try {
      var imageName = '';
      if (selectedImagePath != null) {
        final authorId = GlobalUtil().userName?.trim() ?? '';
        if (authorId.isEmpty) throw StateError('无法获取当前用户信息');
        imageName = await _imageUploader.upload(
          authorId: authorId,
          localPath: selectedImagePath,
        );
      }
      final updated = await widget.repository.addComment(
        _review.merchant.id,
        content,
        imageName: imageName,
      );
      if (!mounted) return;
      _controller.clear();
      _focusNode.requestFocus();
      setState(() {
        _review = updated;
        _selectedImagePath = null;
        _sending = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('评论发送失败，请稍后重试')));
    }
  }

  Future<void> _pickImage() async {
    if (_sending) return;
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 2048,
      maxHeight: 2048,
    );
    if (image == null || !mounted) return;
    setState(() => _selectedImagePath = image.path);
  }

  ImageProvider<Object>? _commentImageProvider(MerchantReviewComment comment) {
    if (comment.imageName.trim().isEmpty || comment.userId.trim().isEmpty) {
      return null;
    }
    try {
      final url =
          widget.imageUrlBuilder?.call(comment.userId, comment.imageName) ??
          GlobalUtil().getImageURL(comment.userId, comment.imageName);
      return AppImageCache.provider(url);
    } catch (_) {
      return null;
    }
  }

  ImageProvider<Object>? _commentAvatarProvider(MerchantReviewComment comment) {
    final avatarName = comment.avatarName.trim();
    final userId = comment.userId.trim();
    if (avatarName.isEmpty || userId.isEmpty) return null;
    try {
      final url =
          avatarName.startsWith('http://') || avatarName.startsWith('https://')
          ? avatarName
          : widget.imageUrlBuilder?.call(userId, avatarName) ??
                GlobalUtil().getImageURL(userId, avatarName);
      return AppImageCache.provider(url);
    } catch (_) {
      return null;
    }
  }

  Future<void> _removeComment(MerchantReviewComment comment) async {
    if (_sending || comment.userId.trim() != _currentUserId) return;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: const Text('删除评论'),
        content: const Text('确定删除这条评论吗？'),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          AppModalAction(
            destructive: true,
            key: const ValueKey('confirm_remove_merchant_comment'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _sending = true);
    try {
      final updated = await widget.repository.removeComment(
        _review.merchant.id,
        comment.id,
      );
      if (!mounted) return;
      setState(() {
        _review = updated;
        _sending = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('评论删除失败，请稍后重试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '${_review.merchant.name} · 评论',
      trailing: _review.comments.isEmpty
          ? null
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: palette.emeraldTileBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_review.comments.length} 条',
                style: TextStyle(
                  color: palette.accentIcon,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
      body: Column(
        children: [
          Expanded(child: _buildComments(palette)),
          _buildComposer(palette),
        ],
      ),
    );
  }

  Widget _buildComments(JadeGlassPalette palette) {
    if (_review.comments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: JadeGlassCard(
            radius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                JadeGlassIconBox(
                  icon: Icons.chat_bubble_outline_rounded,
                  background: palette.emeraldTileBg,
                  color: palette.accentIcon,
                  size: 56,
                  radius: 18,
                  iconSize: 27,
                ),
                const SizedBox(height: 14),
                Text(
                  '还没有评论，说说你的体验吧',
                  style: TextStyle(color: palette.textSecondary, fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
      itemCount: _review.comments.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final comment = _review.comments[index];
        final avatar = _commentAvatarProvider(comment);
        final isMine =
            comment.userId.trim().isNotEmpty &&
            comment.userId.trim() == _currentUserId;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.glassCardBorder,
                boxShadow: [
                  BoxShadow(
                    color: palette.glassShadow,
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: CircleAvatar(
                key: ValueKey('merchant_comment_avatar_${comment.id}'),
                radius: 19,
                backgroundColor: palette.emeraldTileBg,
                backgroundImage: avatar,
                child: avatar == null
                    ? Text(
                        comment.displayName.trim().isEmpty
                            ? '用户'
                            : comment.displayName.trim().characters.first,
                        style: TextStyle(
                          color: palette.accentIcon,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: JadeGlassCard(
                radius: 18,
                padding: const EdgeInsets.fromLTRB(14, 11, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (comment.displayName.trim().isNotEmpty || isMine)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              comment.displayName.trim().isEmpty
                                  ? '我'
                                  : comment.displayName,
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (isMine)
                            IconButton(
                              key: ValueKey(
                                'remove_merchant_comment_${comment.id}',
                              ),
                              onPressed: _sending
                                  ? null
                                  : () => _removeComment(comment),
                              tooltip: '删除评论',
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints.tightFor(
                                width: 30,
                                height: 26,
                              ),
                              padding: EdgeInsets.zero,
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 17,
                                color: palette.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    if (comment.displayName.trim().isNotEmpty &&
                        comment.content.isNotEmpty)
                      const SizedBox(height: 5),
                    if (comment.content.isNotEmpty)
                      Text(
                        comment.content,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 14.5,
                          height: 1.45,
                        ),
                      ),
                    if (_commentImageProvider(comment)
                        case final provider?) ...[
                      if (comment.content.isNotEmpty) const SizedBox(height: 9),
                      _CommentThumbnail(
                        key: ValueKey('merchant_comment_image_${comment.id}'),
                        imageProvider: provider,
                        heroTag: 'merchant-comment-image-${comment.id}',
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildComposer(JadeGlassPalette palette) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: JadeGlassCard(
          radius: 26,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_selectedImagePath case final path?) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 4, bottom: 8),
                  child: _SelectedCommentImage(
                    path: path,
                    onRemove: _sending
                        ? null
                        : () => setState(() => _selectedImagePath = null),
                  ),
                ),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: palette.emeraldTileBg,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      key: const ValueKey('merchant_review_pick_image'),
                      onPressed: _sending ? null : _pickImage,
                      tooltip: '添加图片',
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.add_photo_alternate_outlined,
                        color: palette.accentIcon,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('merchant_review_comment_field'),
                      controller: _controller,
                      focusNode: _focusNode,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.newline,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 14.5,
                      ),
                      decoration: InputDecoration(
                        hintText: '写下你的评论',
                        hintStyle: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 14,
                        ),
                        filled: true,
                        fillColor: palette.softChipBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(
                            color: palette.softChipBorder,
                            width: 0.8,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(
                            color: palette.softChipBorder,
                            width: 0.8,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(
                            color: palette.accentIcon.withValues(alpha: 0.5),
                            width: 1,
                          ),
                        ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _SendCommentButton(
                    key: const ValueKey('merchant_review_send_comment'),
                    onPressed:
                        (_controller.text.trim().isEmpty &&
                                _selectedImagePath == null) ||
                            _sending
                        ? null
                        : _send,
                    sending: _sending,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SendCommentButton extends StatelessWidget {
  const _SendCommentButton({super.key, this.onPressed, required this.sending});

  final VoidCallback? onPressed;
  final bool sending;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final enabled = onPressed != null;
    final grad = skin.suite != 0
        ? [skin.spec.accentLight, skin.spec.accentEndLight]
        : const [Color(0xFF07C160), Color(0xFF10B981)];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: enabled
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: grad,
              )
            : null,
        color: enabled ? null : palette.divider,
        shape: BoxShape.circle,
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: grad.first.withValues(alpha: 0.26),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox.square(
            dimension: 40,
            child: Center(
              child: sending
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      Icons.send_rounded,
                      color: enabled ? Colors.white : palette.textSecondary,
                      size: 19,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CommentThumbnail extends StatelessWidget {
  const _CommentThumbnail({
    super.key,
    required this.imageProvider,
    required this.heroTag,
  });

  final ImageProvider<Object> imageProvider;
  final Object heroTag;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return GestureDetector(
      onTap: () => showFullscreenImage(
        context,
        imageProvider: imageProvider,
        heroTag: heroTag,
      ),
      child: Hero(
        tag: heroTag,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox.square(
            dimension: 94,
            child: PhotoPreview(
              image: imageProvider,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => ColoredBox(
                color: palette.slateTileBg,
                child: Icon(
                  Icons.broken_image_outlined,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectedCommentImage extends StatelessWidget {
  const _SelectedCommentImage({required this.path, required this.onRemove});

  final String path;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final provider = FileImage(File(path));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          key: const ValueKey('merchant_review_selected_image'),
          onTap: () => showFullscreenImage(context, imageProvider: provider),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: SizedBox.square(
              dimension: 72,
              child: Image(image: provider, fit: BoxFit.cover),
            ),
          ),
        ),
        Positioned(
          right: -8,
          top: -8,
          child: IconButton.filled(
            key: const ValueKey('merchant_review_remove_selected_image'),
            onPressed: onRemove,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 24, height: 24),
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xCC333333),
            ),
            icon: const Icon(Icons.close_rounded, size: 16),
          ),
        ),
      ],
    );
  }
}
