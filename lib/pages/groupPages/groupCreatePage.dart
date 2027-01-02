import 'package:flutter_base/core/network/media_capacity.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../api/getGroupInfoAPI.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../utils/gloabl.dart';
import '../../utils/http.dart';
import '../../core/media/image_file_format.dart';

class GroupCreatePage extends StatefulWidget {
  const GroupCreatePage({super.key});

  @override
  State<GroupCreatePage> createState() => _GroupCreatePageState();
}

class _GroupCreatePageState extends State<GroupCreatePage> {
  final GlobalUtil _globalUtil = GlobalUtil();
  final ImagePicker _imagePicker = ImagePicker();
  final TextEditingController _groupIdController = TextEditingController();
  final TextEditingController _groupNameController = TextEditingController();

  XFile? _groupAvatar;
  String? _groupIdError;
  bool _isCreating = false;

  bool get _canCreate {
    return !_isCreating &&
        _groupAvatar != null &&
        _groupIdController.text.trim().length == 6 &&
        RegExp(r'^\d{6}$').hasMatch(_groupIdController.text.trim()) &&
        _groupNameController.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _groupIdController.dispose();
    _groupNameController.dispose();
    super.dispose();
  }

  void _validateGroupId(String value) {
    final normalized = value.trim();
    setState(() {
      if (normalized.isEmpty) {
        _groupIdError = null;
      } else if (!RegExp(r'^\d+$').hasMatch(normalized)) {
        _groupIdError = '群号只能输入数字';
      } else if (normalized.length != 6) {
        _groupIdError = '请输入6位群号';
      } else {
        _groupIdError = null;
      }
    });
  }

  Future<void> _pickGroupAvatar() async {
    try {
      final image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 82,
        maxWidth: 1024,
        maxHeight: 1024,
      );
      if (image == null || !mounted) return;

      if (await image.length() > 5 * 1024 * 1024) {
        _showMessage('图片不能超过5MB');
        return;
      }

      setState(() => _groupAvatar = image);
    } catch (_) {
      if (mounted) _showMessage('无法读取图片，请检查相册权限');
    }
  }

  Future<String> _avatarFileName(String path) async {
    final extension = await supportedImageExtension(path);
    return 'head_${DateTime.now().millisecondsSinceEpoch}.$extension';
  }

  Future<bool> _uploadGroupAvatar({
    required String groupId,
    required String groupName,
    required XFile avatar,
  }) async {
    final avatarName = await _avatarFileName(avatar.path);
    final uploaded = await HttpUtil().uploadImageFile(
      avatarName,
      avatar.path,
      userName: groupId,
    );
    if (!uploaded) return false;

    final updateCode = await updateGroupInfo(
      _globalUtil.userName!,
      int.parse(groupId),
      groupName,
      '欢迎加入群聊',
      200,
      1,
      avatarName,
    );
    return updateCode == 100;
  }

  Future<void> _createGroup() async {
    FocusScope.of(context).unfocus();
    final groupId = _groupIdController.text.trim();
    final groupName = _groupNameController.text.trim();

    if (_groupAvatar == null) {
      _showMessage('请上传群头像');
      return;
    }
    if (groupId.isEmpty || groupName.isEmpty) {
      _showMessage('请填写群号和群名称');
      return;
    }
    _validateGroupId(groupId);
    if (!RegExp(r'^\d{6}$').hasMatch(groupId)) return;
    if (_globalUtil.userName == null) {
      _showMessage('用户信息未初始化，请重新登录');
      return;
    }

    setState(() => _isCreating = true);
    try {
      final code = await createGroup(
        _globalUtil.userName!,
        groupName,
        int.parse(groupId),
      );
      if (!mounted) return;

      if (code == 102) {
        _showMessage('群号已存在，请更换其他群号');
        return;
      }
      if (code != 100) {
        _showMessage('创建群聊失败，请稍后重试');
        return;
      }

      var avatarUpdated = false;
      var avatarError = '群聊已创建，但群头像上传失败，可稍后在群设置中修改';
      try {
        avatarUpdated = await _uploadGroupAvatar(
          groupId: groupId,
          groupName: groupName,
          avatar: _groupAvatar!,
        );
      } catch (error) {
        if (serverStorageFull(error)) avatarError = '群聊已创建，$mediaFullMessage';
        avatarUpdated = false;
      }
      if (!mounted) return;
      if (!avatarUpdated) {
        _showMessage(avatarError);
        Navigator.of(context).pop(true);
        return;
      }

      _showMessage('群聊创建成功');
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) _showMessage('暂时无法确认建群结果，请检查网络并刷新群列表后再试');
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '创建群聊',
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              18,
              22,
              18,
              MediaQuery.paddingOf(context).bottom + 20,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 42).clamp(0, 9999),
              ),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    _GroupAvatarPicker(
                      avatar: _groupAvatar,
                      onTap: _isCreating ? null : _pickGroupAvatar,
                    ),
                    const SizedBox(height: 28),
                    _buildFormCard(palette),
                    const Spacer(),
                    const SizedBox(height: 36),
                    _buildCreateButton(),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFormCard(JadeGlassPalette palette) {
    return JadeGlassCard(
      radius: 22,
      child: Column(
        children: [
          _GroupFormField(
            key: const ValueKey('group_id_field'),
            label: '群号',
            hintText: '请输入群号',
            controller: _groupIdController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 6,
            errorText: _groupIdError,
            onChanged: _validateGroupId,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 18),
            child: Divider(
              height: 0.5,
              thickness: 0.5,
              color: palette.divider,
            ),
          ),
          _GroupFormField(
            key: const ValueKey('group_name_field'),
            label: '群名称',
            hintText: '请输入群名称',
            controller: _groupNameController,
            maxLength: 30,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }

  Widget _buildCreateButton() {
    final grad = jadePrimaryGradientColors(context);
    final enabled = _canCreate;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: enabled
              ? grad
              : grad.map((c) => c.withValues(alpha: 0.42)).toList(),
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: enabled ? 0.28 : 0.12),
          width: 0.9,
        ),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: grad.first.withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : const [],
      ),
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: FilledButton(
          key: const ValueKey('create_group_button'),
          onPressed: enabled ? _createGroup : null,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white.withValues(alpha: 0.85),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            elevation: 0,
          ),
          child: _isCreating
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text(
                  '创建群聊',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600),
                ),
        ),
      ),
    );
  }
}

class _GroupAvatarPicker extends StatelessWidget {
  const _GroupAvatarPicker({required this.avatar, required this.onTap});

  final XFile? avatar;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Semantics(
      button: true,
      label: '上传群头像',
      child: InkWell(
        key: const ValueKey('group_avatar_picker'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 108,
                    height: 108,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: palette.glassCardBg,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: palette.glassCardBorder,
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: palette.glassShadow,
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: avatar == null
                        ? Center(
                            child: JadeGlassIconBox(
                              icon: Icons.groups_rounded,
                              background: palette.emeraldTileBg,
                              color: palette.accentIcon,
                              size: 62,
                              radius: 20,
                              iconSize: 34,
                            ),
                          )
                        : Image.file(File(avatar!.path), fit: BoxFit.cover),
                  ),
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF07C160), Color(0xFF10B981)],
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: palette.glassCardBorder,
                          width: 2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x3307C160),
                            blurRadius: 8,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.photo_camera_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                avatar == null ? '上传群头像' : '更换群头像',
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
    );
  }
}

class _GroupFormField extends StatelessWidget {
  const _GroupFormField({
    super.key,
    required this.label,
    required this.hintText,
    required this.controller,
    this.keyboardType,
    this.inputFormatters,
    this.maxLength,
    this.errorText,
    required this.onChanged,
  });

  final String label;
  final String hintText;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final String? errorText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 18, 6),
      child: Row(
        crossAxisAlignment: errorText == null
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: errorText == null ? 0 : 14),
            child: SizedBox(
              width: 80,
              child: Text(
                label,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: keyboardType,
              inputFormatters: inputFormatters,
              maxLength: maxLength,
              onChanged: onChanged,
              style: TextStyle(color: palette.textPrimary, fontSize: 15.5),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: TextStyle(
                  color: palette.textSecondary.withValues(alpha: 0.72),
                  fontSize: 15.5,
                ),
                errorText: errorText,
                errorStyle: const TextStyle(fontSize: 12, height: 1),
                counterText: '',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
