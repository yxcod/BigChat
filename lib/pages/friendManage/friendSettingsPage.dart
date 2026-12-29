import 'package:flutter/material.dart';

import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../api/delete_chat_history_api.dart';
import '../../api/getFriendRequestsAPI.dart';
import '../../app/theme/app_colors.dart';
import '../../core/parsing/json_value_parser.dart';
import '../../features/blacklist/data/blacklist_repository.dart';
import '../../features/reporting/presentation/user_report_page.dart';
import '../../utils/gloabl.dart';
import 'editFriendRemarkPage.dart';

typedef FriendRemarkUpdater =
    Future<Map<String, dynamic>> Function(
      String currentUserName,
      String friendUserName,
      String remark,
    );
typedef FriendBlocker = Future<void> Function(String friendUserName);

class FriendSettingsResult {
  const FriendSettingsResult({
    required this.remark,
    this.friendDeleted = false,
  });

  final String remark;
  final bool friendDeleted;
}

class FriendSettingsPage extends StatefulWidget {
  const FriendSettingsPage({
    super.key,
    required this.friendData,
    this.remarkUpdater = updateFriendRemarkApi,
    this.blocker,
  });

  final Map<String, dynamic> friendData;
  final FriendRemarkUpdater remarkUpdater;
  final FriendBlocker? blocker;

  @override
  State<FriendSettingsPage> createState() => _FriendSettingsPageState();
}

class _FriendSettingsPageState extends State<FriendSettingsPage> {
  final GlobalUtil _globalUtil = GlobalUtil();
  late String _remark;
  bool _isBusy = false;

  String get _friendUserName =>
      widget.friendData['userName']?.toString().trim() ?? '';

  @override
  void initState() {
    super.initState();
    _remark = widget.friendData['remark']?.toString().trim() ?? '';
  }

  void _close() {
    Navigator.pop(context, FriendSettingsResult(remark: _remark));
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _editRemark() async {
    final newRemark = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => EditFriendRemarkPage(initialRemark: _remark),
      ),
    );
    if (!mounted || newRemark == null) return;

    final currentUserName = _globalUtil.userName ?? '';
    if (currentUserName.isEmpty || _friendUserName.isEmpty) {
      _showMessage('获取用户信息失败');
      return;
    }
    setState(() => _isBusy = true);
    try {
      final normalizedRemark = newRemark.trim();
      final response = await widget.remarkUpdater(
        currentUserName,
        _friendUserName,
        normalizedRemark,
      );
      if (!mounted) return;
      if (JsonValueParser.intValue(response['code'], fallback: -1) != 100) {
        throw Exception(response['msg'] ?? response['message'] ?? '备注修改失败');
      }
      _globalUtil.updateCachedFriendRemark(_friendUserName, normalizedRemark);
      setState(() => _remark = normalizedRemark);
      _showMessage('备注修改成功');
    } catch (error) {
      debugPrint('修改备注失败: $error');
      _showMessage('备注修改失败，请重试');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _deleteChatHistory() async {
    final confirmed = await showAppSheet<bool>(
      useRootNavigator: true,
      context: context,
      builder: (dialogContext) => AppSheet(
        title: const Text('删除聊天记录'),
        content: const AppGuide([
          (Icons.chat_bubble_outline_rounded, '我的记录', '删除后，你将无法再查看这些聊天记录。'),
          (Icons.person_outline_rounded, '对方的记录', '这不会影响对方保存的聊天记录。'),
          (Icons.cloud_outlined, '服务器上的记录', '双方都删除后，服务器才会永久清理对应记录。'),
        ]),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          AppModalAction(
            destructive: true,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    final currentUserName = _globalUtil.userName ?? '';
    if (currentUserName.isEmpty || _friendUserName.isEmpty) {
      _showMessage('获取用户信息失败');
      return;
    }
    setState(() => _isBusy = true);
    try {
      final sessionId = GlobalUtil.generateSessionId(
        currentUserName,
        _friendUserName,
      );
      final response = await deletePrivateChatHistoryApi(
        userName: currentUserName,
        peerUserName: _friendUserName,
        conversationId: sessionId,
      );
      if (response['code'] != 100) {
        throw Exception(response['msg'] ?? '服务器删除失败');
      }
      await _globalUtil.deleteChatRecords(_friendUserName);
      _showMessage('聊天记录已删除');
    } catch (error) {
      debugPrint('删除聊天记录失败: $error');
      _showMessage('删除聊天记录失败，请重试');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _deleteFriend() async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: const Text('删除好友'),
        content: const Text('确定要删除该好友吗？'),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          AppModalAction(
            destructive: true,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    final currentUserName = _globalUtil.userName ?? '';
    if (currentUserName.isEmpty || _friendUserName.isEmpty) {
      _showMessage('获取用户信息失败');
      return;
    }
    setState(() => _isBusy = true);
    try {
      final sessionId = GlobalUtil.generateSessionId(
        currentUserName,
        _friendUserName,
      );
      final response = await handledeleteFriendApi(
        currentUserName,
        _friendUserName,
        sessionId,
      );
      if (response['code'] != 100) {
        throw Exception(response['msg'] ?? '好友删除失败');
      }
      if (_globalUtil.userName != currentUserName) return;
      await _globalUtil.removeFriendAndChat(_friendUserName);
      if (!mounted) return;
      Navigator.pop(
        context,
        FriendSettingsResult(remark: _remark, friendDeleted: true),
      );
    } catch (error) {
      debugPrint('删除好友失败: $error');
      _showMessage('删除好友失败，请重试');
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _blockFriend() async {
    final confirmed = await showAppSheet<bool>(
      useRootNavigator: true,
      context: context,
      builder: (dialogContext) => AppSheet(
        title: const Text('加入黑名单'),
        content: const AppGuide([
          (Icons.person_remove_outlined, '解除好友关系', '双方将无法私聊，也不能向对方发起好友申请。'),
          (Icons.visibility_off_outlined, '限制互相访问', '双方将无法查看对方的动态、空间和点评内容。'),
          (Icons.groups_outlined, '共同群聊不受影响', '你们仍可在共同加入的群里聊天。'),
        ]),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          AppModalAction(
            destructive: true,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('加入黑名单'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_friendUserName.isEmpty) {
      _showMessage('获取用户信息失败');
      return;
    }
    setState(() => _isBusy = true);
    try {
      if (widget.blocker != null) {
        await widget.blocker!(_friendUserName);
      } else {
        await BlacklistRepository().block(_friendUserName);
      }
      if (!mounted) return;
      _globalUtil.removeCachedFriend(_friendUserName);
      Navigator.pop(
        context,
        FriendSettingsResult(remark: _remark, friendDeleted: true),
      );
    } catch (error) {
      debugPrint('加入黑名单失败: $error');
      _showMessage('加入黑名单失败，请稍后重试');
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _openReportPage() {
    final nickname = widget.friendData['nickname']?.toString().trim() ?? '';
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UserReportPage(
          userName: _friendUserName,
          displayName: _remark.isNotEmpty
              ? _remark
              : (nickname.isEmpty ? _friendUserName : nickname),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '设置',
      onBack: _close,
      body: Stack(
        children: [
          ListView(
            padding: EdgeInsets.fromLTRB(
              14,
              10,
              14,
              MediaQuery.paddingOf(context).bottom + 32,
            ),
            children: [
              _SettingsCard(
                children: [
                  _SettingsTile(
                    icon: Icons.edit_note_rounded,
                    iconBg: palette.emeraldTileBg,
                    iconColor: palette.accentIcon,
                    label: '备注',
                    value: _remark.isEmpty ? '未设置' : _remark,
                    onTap: _isBusy ? null : _editRemark,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _SettingsCard(
                key: const Key('friend_settings_actions_card'),
                children: [
                  _SettingsActionTile(
                    key: const Key('delete_chat_history_button'),
                    icon: Icons.cleaning_services_outlined,
                    iconBg: palette.tealTileBg,
                    iconColor: palette.tealIcon,
                    label: '删除聊天记录',
                    onTap: _isBusy ? null : _deleteChatHistory,
                  ),
                  Divider(
                    height: 1,
                    indent: 64,
                    endIndent: 16,
                    color: palette.divider,
                  ),
                  _SettingsActionTile(
                    key: const Key('block_friend_button'),
                    icon: Icons.block_rounded,
                    iconBg: palette.slateTileBg,
                    iconColor: palette.slateIcon,
                    label: '加入黑名单',
                    onTap: _isBusy ? null : _blockFriend,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _CenteredActionButton(
                key: const Key('delete_friend_button'),
                label: '删除好友',
                color: palette.dangerFg,
                onTap: _isBusy ? null : _deleteFriend,
              ),
              const SizedBox(height: 20),
              _TextActionButton(
                key: const Key('report_user_button'),
                label: '被骚扰了？举报该用户',
                onTap: _isBusy ? null : _openReportPage,
              ),
            ],
          ),
          if (_isBusy)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0x22000000),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return JadeGlassCard(
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    this.value,
    this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('friend_remark_tile'),
        onTap: onTap,
        child: SizedBox(
          width: double.infinity,
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                JadeGlassIconBox(
                  icon: icon,
                  background: iconBg,
                  color: iconColor,
                  size: 36,
                  radius: 11,
                  iconSize: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (value != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * 0.42,
                    ),
                    child: Text(
                      value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 15,
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 18,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Icon(
                      Icons.arrow_forward_ios,
                      key: const Key('friend_remark_arrow'),
                      size: 15,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsActionTile extends StatelessWidget {
  const _SettingsActionTile({
    super.key,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                JadeGlassIconBox(
                  icon: icon,
                  background: iconBg,
                  color: iconColor,
                  size: 36,
                  radius: 11,
                  iconSize: 19,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: palette.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CenteredActionButton extends StatelessWidget {
  const _CenteredActionButton({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return JadeGlassCard(
      radius: 20,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 58,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.person_remove_outlined, size: 19, color: color),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TextActionButton extends StatelessWidget {
  const _TextActionButton({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Center(
      child: TextButton.icon(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: palette.accentIcon,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500),
        ),
        icon: const Icon(Icons.flag_outlined, size: 17),
        label: Text(label),
      ),
    );
  }
}
