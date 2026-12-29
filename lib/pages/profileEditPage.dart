import 'package:flutter_base/core/network/media_capacity.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../api/getInfoAPI.dart';
import '../app/theme/app_colors.dart';
import '../model/userInfoModel.dart';
import '../shared/widgets/app_modal.dart';
import '../shared/widgets/jade_glass_scaffold.dart';
import '../shared/widgets/user_avatar.dart';
import '../utils/gloabl.dart';
import 'change_password_page.dart';
import 'profile_field_editor_page.dart';
import 'region_editor_page.dart';

class ProfileEditPage extends StatefulWidget {
  const ProfileEditPage({super.key, required this.profileInfo});

  final Map<String, dynamic>? profileInfo;

  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends State<ProfileEditPage> {
  bool _isLoading = false;
  late String _nickName;
  late String _signature;
  late int _gender;
  late String _region;

  @override
  void initState() {
    super.initState();
    final current = GlobalUtil().userInfoModel;
    final info = widget.profileInfo ?? const <String, dynamic>{};
    _nickName = info['nickName']?.toString() ?? current.nickName ?? '';
    _signature = info['signature']?.toString() ?? current.signature ?? '';
    _gender = _parseGender(info['gender'], fallback: current.gender);
    _region = info['region']?.toString() ?? current.region;
  }

  int _parseGender(dynamic value, {required int fallback}) {
    if (value is int && value >= 0 && value <= 2) return value;
    final parsed = int.tryParse(value?.toString() ?? '');
    return parsed != null && parsed >= 0 && parsed <= 2 ? parsed : fallback;
  }

  String _buildAvatarUrl() {
    final avatarName = GlobalUtil().userInfoModel.avatar ?? 'head.jpg';
    return GlobalUtil().getImageURL(GlobalUtil().userName ?? '', avatarName);
  }

  Future<void> _changeAvatar() async {
    setState(() => _isLoading = true);
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final avatarFileName = 'head_$timestamp.jpg';
      final Uint8List? imageData = await GlobalUtil().selectAndUploadAvatar(
        avatarFileName,
      );
      if (!mounted) return;
      if (imageData == null) {
        _showMessage('头像修改取消或失败');
        return;
      }

      final current = GlobalUtil().userInfoModel;
      final updated = UserInfoModel(
        userName: current.userName,
        nickName: current.nickName,
        avatar: avatarFileName,
        gender: current.gender,
        region: current.region,
        signature: current.signature,
        friendListData: current.friendListData,
      );
      final code = await updateUserInfoApi(updated);
      if (!mounted) return;
      if (code == 100) {
        GlobalUtil().userInfoModel = updated;
        setState(() {});
        _showMessage('头像修改成功');
      } else {
        _showMessage('头像修改失败，请稍后重试');
      }
    } catch (error) {
      debugPrint('修改头像失败：$error');
      if (mounted) _showMessage(uploadFailure(error, '头像修改失败，请稍后重试'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _editText({
    required String title,
    required String initialValue,
    required String hintText,
    required int maxLength,
    required ValueChanged<String> onChanged,
    int maxLines = 1,
  }) async {
    final value = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileFieldEditorPage(
          title: title,
          initialValue: initialValue,
          hintText: hintText,
          maxLength: maxLength,
          maxLines: maxLines,
        ),
      ),
    );
    if (value != null && mounted) setState(() => onChanged(value));
  }

  Future<void> _editGender() async {
    final selected = await showAppMenu<int>(
      context: context,
      title: '选择性别',
      items: (context) => [
        for (final option in const [(0, '保密'), (1, '男'), (2, '女')])
          ListTile(
            key: Key('gender_option_${option.$1}'),
            title: Text(option.$2),
            trailing: _gender == option.$1
                ? const Icon(Icons.check, color: AppColors.primary)
                : null,
            onTap: () => Navigator.pop(context, option.$1),
          ),
      ],
    );
    if (selected != null && mounted) setState(() => _gender = selected);
  }

  Future<void> _editRegion() async {
    final region = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => RegionEditorPage(initialRegion: _region),
      ),
    );
    if (region != null && mounted) setState(() => _region = region);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Widget _avatarCard(JadeGlassPalette palette, bool compact) {
    final avatarUrl = _buildAvatarUrl();
    return JadeGlassCard(
      radius: 22,
      padding: EdgeInsets.symmetric(
        horizontal: 16,
        vertical: compact ? 14 : 18,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF10B981).withValues(alpha: 0.45),
                  const Color(0xFF2DD4BF).withValues(alpha: 0.25),
                ],
              ),
            ),
            child: UserAvatar(imageUrl: avatarUrl, radius: compact ? 28 : 33),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '头像',
                  style: TextStyle(
                    fontSize: compact ? 15.5 : 17,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '展示在聊天与个人主页',
                  style: TextStyle(
                    fontSize: compact ? 11.5 : 12.5,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: const Key('change_avatar_button'),
            onPressed: _isLoading ? null : _changeAvatar,
            style: TextButton.styleFrom(
              backgroundColor: palette.emeraldTileBg,
              foregroundColor: palette.accentIcon,
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 12 : 14,
                vertical: compact ? 7 : 9,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              textStyle: TextStyle(
                fontSize: compact ? 13 : 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('更换头像'),
          ),
        ],
      ),
    );
  }

  Widget _profileRow({
    required Key key,
    required String label,
    required String value,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required JadeGlassPalette palette,
    required bool compact,
    required VoidCallback onTap,
  }) {
    final isEmpty = value.trim().isEmpty;
    return InkWell(
      key: key,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: compact ? 10 : 14,
        ),
        child: Row(
          children: [
            JadeGlassIconBox(
              icon: icon,
              background: iconBg,
              color: iconColor,
              size: compact ? 34 : 40,
              iconSize: compact ? 18 : 20,
              radius: compact ? 10 : 12,
            ),
            SizedBox(width: compact ? 12 : 14),
            SizedBox(
              width: 72,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: compact ? 15 : 16,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            ),
            Expanded(
              child: Text(
                isEmpty ? '未设置' : value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: isEmpty
                      ? palette.textSecondary.withValues(alpha: 0.7)
                      : palette.textSecondary,
                  fontSize: compact ? 14.5 : 15.5,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right,
              size: 22,
              color: palette.textSecondary.withValues(alpha: 0.75),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final compact = MediaQuery.sizeOf(context).height < 660;
    final dividerIndent = compact ? 62.0 : 70.0;

    return JadeGlassPageScaffold(
      title: '编辑资料',
      trailing: Tooltip(
        message: '修改密码',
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
              key: const Key('open_change_password_page'),
              customBorder: const CircleBorder(),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const ChangePasswordPage(),
                ),
              ),
              child: Icon(
                Icons.lock_outline_rounded,
                size: 18,
                color: palette.accentIcon,
              ),
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              12,
              compact ? 4 : 8,
              12,
              MediaQuery.paddingOf(context).bottom + 28,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _avatarCard(palette, compact),
                SizedBox(height: compact ? 12 : 18),
                Padding(
                  padding: compact
                      ? const EdgeInsets.fromLTRB(6, 2, 6, 6)
                      : const EdgeInsets.fromLTRB(8, 4, 8, 9),
                  child: Text(
                    '基本资料',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: compact ? 12 : 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                JadeGlassCard(
                  radius: 20,
                  child: Material(
                    color: Colors.transparent,
                    child: Column(
                      children: [
                        _profileRow(
                          key: const Key('edit_nickname_row'),
                          label: '昵称',
                          value: _nickName,
                          icon: Icons.badge_outlined,
                          iconBg: palette.emeraldTileBg,
                          iconColor: palette.accentIcon,
                          palette: palette,
                          compact: compact,
                          onTap: () => _editText(
                            title: '设置昵称',
                            initialValue: _nickName,
                            hintText: '请输入昵称',
                            maxLength: 10,
                            onChanged: (value) => _nickName = value,
                          ),
                        ),
                        Divider(
                          height: 1,
                          indent: dividerIndent,
                          endIndent: 16,
                          color: palette.divider,
                        ),
                        _profileRow(
                          key: const Key('edit_gender_row'),
                          label: '性别',
                          value: userGenderLabel(_gender),
                          icon: Icons.wc_rounded,
                          iconBg: palette.tealTileBg,
                          iconColor: palette.tealIcon,
                          palette: palette,
                          compact: compact,
                          onTap: _editGender,
                        ),
                        Divider(
                          height: 1,
                          indent: dividerIndent,
                          endIndent: 16,
                          color: palette.divider,
                        ),
                        _profileRow(
                          key: const Key('edit_region_row'),
                          label: '地区',
                          value: _region,
                          icon: Icons.location_on_outlined,
                          iconBg: palette.jadeTileBg,
                          iconColor: palette.jadeIcon,
                          palette: palette,
                          compact: compact,
                          onTap: _editRegion,
                        ),
                        Divider(
                          height: 1,
                          indent: dividerIndent,
                          endIndent: 16,
                          color: palette.divider,
                        ),
                        _profileRow(
                          key: const Key('edit_signature_row'),
                          label: '个性签名',
                          value: _signature,
                          icon: Icons.edit_note_rounded,
                          iconBg: palette.slateTileBg,
                          iconColor: palette.slateIcon,
                          palette: palette,
                          compact: compact,
                          onTap: () => _editText(
                            title: '设置个性签名',
                            initialValue: _signature,
                            hintText: '请输入个性签名',
                            maxLength: 200,
                            maxLines: 4,
                            onChanged: (value) => _signature = value,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: compact ? 18 : 24),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [Color(0xFF07C160), Color(0xFF10B981)],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x3307C160),
                        blurRadius: 16,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: FilledButton(
                    key: const Key('save_profile_button'),
                    onPressed: _isLoading ? null : _saveProfile,
                    style: FilledButton.styleFrom(
                      minimumSize: Size(double.infinity, compact ? 48 : 52),
                      backgroundColor: Colors.transparent,
                      disabledBackgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: const Text(
                      '保存',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '完善资料，让好友更了解你',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          if (_isLoading)
            const ColoredBox(
              color: Color.fromRGBO(0, 0, 0, 0.22),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _saveProfile() async {
    if (_nickName.trim().isEmpty) {
      _showMessage('请输入昵称');
      return;
    }
    if (_nickName.trim().characters.length > 10) {
      _showMessage('昵称不能超过10个字');
      return;
    }
    if (_region.trim().characters.length > 8) {
      _showMessage('地区不能超过8个字');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final current = GlobalUtil().userInfoModel;
      final updated = UserInfoModel(
        userName: current.userName,
        nickName: _nickName.trim(),
        avatar: current.avatar,
        gender: _gender,
        region: _region.trim(),
        signature: _signature.trim(),
        friendListData: current.friendListData,
      );
      final code = await updateUserInfoApi(updated);
      if (!mounted) return;
      if (code == 100) {
        GlobalUtil().userInfoModel = updated;
        _showMessage('个人信息保存成功');
        Navigator.pop(context, true);
      } else {
        _showMessage('个人信息保存失败，请稍后重试');
      }
    } catch (error) {
      debugPrint('保存个人信息失败：$error');
      if (mounted) _showMessage('个人信息保存失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}
