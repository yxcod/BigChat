import 'package:flutter_base/core/network/media_capacity.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/user_avatar.dart';
import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import 'groupMembersPage.dart';
import '../../model/groupMemberModel.dart';
import '../../model/groupInfoModel.dart';
import '../../api/getGroupMemberAPI.dart';
import '../../api/getGroupInfoAPI.dart';
import '../../api/delete_chat_history_api.dart';
import '../../utils/gloabl.dart';
import '../../utils/http.dart';
import '../../core/config/refresh_intervals.dart';
import '../../features/groups/domain/group_role_policy.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../features/groups/presentation/group_route_registry.dart';
import '../../features/chat/domain/chat_realtime_event.dart';
import '../../utils/WebSocketManager.dart';
import '../../features/group_resources/presentation/group_resources_page.dart';
import '../../features/group_resources/presentation/group_resource_list_page.dart';
import '../../features/group_resources/domain/group_resource.dart';
import '../../shared/pages/app_text_editor_page.dart';
import '../../features/groups/application/group_notification_settings_service.dart';
import '../../features/groups/application/group_membership_verifier.dart';
import '../../features/circle/circle.dart' show openGroupMessageSearch;
import '../../core/media/image_file_format.dart';
import '../../features/groups/data/group_data_cache.dart';

class GroupChatSettingsPage extends StatefulWidget {
  final String groupId;
  final String groupName;
  final List<GroupMemberModel> groupMembers;
  final bool loadRemoteData;

  const GroupChatSettingsPage({
    Key? key,
    required this.groupId,
    required this.groupName,
    this.groupMembers = const [],
    this.loadRemoteData = true,
  }) : super(key: key);

  @override
  _GroupChatSettingsPageState createState() => _GroupChatSettingsPageState();
}

class _GroupChatSettingsPageState extends State<GroupChatSettingsPage> {
  String _groupName = '';
  String _groupAnnouncement = '未设置';
  String _groupAvatar = '';
  List<Map<String, dynamic>> _members = [];
  // 存储所有定时器，便于在需要时停止
  Timer? _timer;
  Timer? _groupInfoTimer;
  final globalUtil = GlobalUtil();
  // 静态缓存已经加载成功的头像 URL，避免重复加载
  static Map<String, String> _avatarCache = {};

  int _myRole = GroupRolePolicy.member;
  bool get _canManageMembers => GroupRolePolicy.canManageMembers(_myRole);
  WebSocketMessageSubscription? _groupEventSubscription;
  // 当前用户的本群昵称
  String _myNickname = '';
  // 群的创建时间
  String _groupCreatedAt = '';
  // 群公告
  String _groupDescription = '';
  // 群信息模型，用于存储完整的群信息
  GroupInfoModel? _groupInfoModel;
  // 上传取消令牌
  CancelToken? _uploadCancelToken;
  final GroupNotificationSettingsService _groupNotificationSettings =
      GroupNotificationSettingsService.instance;
  bool _groupMuted = false;

  Future<void> _pickGroupAvatar() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 800,
      maxHeight: 800,
    );

    if (image != null) {
      // 创建取消令牌
      _uploadCancelToken = CancelToken();

      try {
        if (await image.length() > 5 * 1024 * 1024) {
          throw Exception('图片压缩后仍超过5MB，请选择较小的图片');
        }

        // 生成带时间戳的图片名
        String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
        final extension = await supportedImageExtension(image.path);
        String imageName = 'head_$timestamp.$extension';

        // 创建 HttpUtil 实例
        final httpUtil = HttpUtil();

        // 调用 uploadImage 函数上传图片，使用群 ID 作为 userName
        bool success = await httpUtil.uploadImageFile(
          imageName,
          image.path,
          userName: widget.groupId, // 使用群 ID 作为 userName
          cancelToken: _uploadCancelToken,
        );

        if (mounted) {
          if (success) {
            // 更新群信息中的头像字段
            try {
              // 获取当前用户的 userName
              String? currentUserId = globalUtil.userName;
              if (currentUserId == null) {
                throw Exception('当前用户未登录');
              }

              // 将 groupId 转换为 int 类型
              int groupIdInt = int.parse(widget.groupId);

              // 获取当前群的信息，用于保持其他字段不变
              int maxMembers = _groupInfoModel?.maxMembers ?? 200;
              int isActive = _groupInfoModel?.isActive ?? 1;

              // 准备群公告内容，确保不是 '未设置'
              String description = _groupDescription == '未设置'
                  ? ''
                  : _groupDescription;

              // 调用 API 更新群信息，传入新的头像名
              int code = await updateGroupInfo(
                currentUserId,
                groupIdInt,
                _groupName, // 保持群名称不变
                description, // 保持群公告不变
                maxMembers,
                isActive,
                imageName, // 新的头像名
              );

              if (code == 100) {
                // 更新成功，重新获取群信息
                await _fetchGroupInfo();

                // 更新 _groupAvatar 为新的头像 URL
                try {
                  String url = globalUtil.getImageURL(
                    widget.groupId,
                    imageName,
                  );
                  setState(() {
                    _groupAvatar = url;
                  });
                } catch (e) {
                  print('更新群头像 URL 失败: $e');
                  setState(() {
                    _groupAvatar = image.path;
                  });
                }

                // 显示成功提示
                showAppDialog(
                  context: context,
                  builder: (context) {
                    return AppDialog(
                      title: Text('提示'),
                      content: Text('群头像已更新'),
                      actions: [
                        AppModalAction(
                          onPressed: () => Navigator.pop(context),
                          child: Text('确定'),
                        ),
                      ],
                    );
                  },
                );
              } else {
                throw Exception('更新群信息失败，错误码: $code');
              }
            } catch (e) {
              print('更新群头像失败: $e');
              // 显示错误提示
              showAppDialog(
                context: context,
                builder: (context) {
                  return AppDialog(
                    title: Text('提示'),
                    content: Text('更新群头像失败: $e'),
                    actions: [
                      AppModalAction(
                        onPressed: () => Navigator.pop(context),
                        child: Text('确定'),
                      ),
                    ],
                  );
                },
              );
            }
          } else {
            // 显示失败提示
            showAppDialog(
              context: context,
              builder: (context) {
                return AppDialog(
                  title: Text('提示'),
                  content: Text('群头像上传失败'),
                  actions: [
                    AppModalAction(
                      onPressed: () => Navigator.pop(context),
                      child: Text('确定'),
                    ),
                  ],
                );
              },
            );
          }
        }
      } catch (e) {
        if (mounted) {
          // 显示错误提示
          showAppDialog(
            context: context,
            builder: (context) {
              return AppDialog(
                title: Text('提示'),
                content: Text(uploadFailure(e, '上传失败: $e')),
                actions: [
                  AppModalAction(
                    onPressed: () => Navigator.pop(context),
                    child: Text('确定'),
                  ),
                ],
              );
            },
          );
        }
      } finally {
        // 重置取消令牌
        _uploadCancelToken = null;
      }
    }
  }

  void _inviteMembers() async {
    await Navigator.pushNamed(
      context,
      '/selectContactsPage',
      arguments: {'groupId': widget.groupId},
    );
    if (mounted) {
      await _fetchGroupMembers();
      await _fetchGroupInfo();
    }
  }

  @override
  void initState() {
    super.initState();
    GroupRouteRegistry.enter(int.tryParse(widget.groupId) ?? 0);
    _groupEventSubscription = WebSocketManager().addMessageListener(
      _handleGroupEvent,
    );
    _groupName = widget.groupName;
    _groupAnnouncement = '未设置';
    _groupDescription = '未设置';
    final groupId = int.tryParse(widget.groupId) ?? 0;
    final initialMembers = widget.groupMembers.isNotEmpty
        ? widget.groupMembers
        : globalUtil.getGroupMembers(groupId);
    if (initialMembers.isNotEmpty) {
      _members = _memberViewModels(initialMembers);
      final currentUserId = globalUtil.userName?.trim() ?? '';
      for (final member in initialMembers) {
        if (member.userId == currentUserId && member.isQuit == 0) {
          _myNickname = member.groupNickName;
          _myRole = member.role;
          break;
        }
      }
    }
    final cachedGroup = GroupDataCache()
        .loadGroups(globalUtil.userName ?? '')
        .where((group) => group.groupId == groupId)
        .firstOrNull;
    if (cachedGroup != null) _applyGroupInfo(cachedGroup);
    unawaited(_loadGroupNotificationSetting());
    // 初始化时不需要手动设置群头像 URL，会在 _fetchGroupInfo 中自动设置
    // 群头像 URL 会根据 GroupInfoModel 中的 groupAvatar 字段动态生成
    // 只有当 groupAvatar 字段发生变化时，才会重新从网络上获取头像
    // 初始化时获取一次成员列表
    if (widget.loadRemoteData) {
      _fetchGroupMembers();
      // 初始化时获取一次群信息
      _fetchGroupInfo();
      // 操作完成后会主动刷新，定时器只作为低频兜底。
      _timer = RefreshIntervals.background(
        RefreshIntervals.groupFallback,
        (timer) => _fetchGroupMembers(),
      );
      _groupInfoTimer = RefreshIntervals.background(
        RefreshIntervals.groupFallback,
        (timer) => _fetchGroupInfo(),
      );
    }
  }

  Future<void> _loadGroupNotificationSetting() async {
    await _groupNotificationSettings.ensureCurrentUserLoaded();
    if (!mounted) return;
    setState(() {
      _groupMuted = _groupNotificationSettings.isMuted(
        int.tryParse(widget.groupId) ?? 0,
      );
    });
  }

  Future<void> _setGroupMuted(bool value) async {
    final previous = _groupMuted;
    setState(() => _groupMuted = value);
    try {
      await _groupNotificationSettings.setMuted(
        int.tryParse(widget.groupId) ?? 0,
        value,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _groupMuted = previous);
      _showSnackBar('免打扰设置保存失败，请重试');
    }
  }

  // 获取群信息
  Future<void> _fetchGroupInfo() async {
    try {
      // 获取当前用户的所有群信息
      List<GroupInfoModel> groups = await getGroups(globalUtil.userName ?? '');
      // 找到当前群
      for (var group in groups) {
        if (group.groupId.toString() == widget.groupId) {
          if (mounted) setState(() => _applyGroupInfo(group));
          break;
        }
      }
    } catch (e) {
      print('获取群信息失败: $e');
    }
  }

  void _applyGroupInfo(GroupInfoModel group) {
    final createdAt = DateTime.fromMillisecondsSinceEpoch(group.createdAt);
    _groupCreatedAt =
        '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}';
    _groupDescription = group.description;
    _groupAnnouncement = group.description.isEmpty ? '未设置' : group.description;
    _groupName = group.groupName;
    _groupInfoModel = group;
    _groupAvatar = UserAvatar.resolveGroupAvatarUrl(
      widget.groupId,
      group.groupAvatar,
    );
  }

  @override
  void dispose() {
    GroupRouteRegistry.leave(int.tryParse(widget.groupId) ?? 0);
    _groupEventSubscription?.cancel();
    // 清理所有定时器
    _timer?.cancel();
    _groupInfoTimer?.cancel();
    // 取消上传操作
    if (_uploadCancelToken != null && !_uploadCancelToken!.isCancelled) {
      _uploadCancelToken!.cancel('页面已关闭');
    }
    super.dispose();
  }

  void _handleGroupEvent(dynamic rawMessage) {
    if (rawMessage is! Map<String, dynamic>) return;
    final event = ChatRealtimeEvent.parse(rawMessage);
    if (event.groupId != int.tryParse(widget.groupId)) return;
    if (event.type == ChatRealtimeEventType.groupMemberRoleUpdated ||
        event.type == ChatRealtimeEventType.groupMemberMuteUpdated) {
      unawaited(_fetchGroupMembers());
    }
  }

  Future<void> _fetchGroupMembers() async {
    try {
      int groupIdInt = int.parse(widget.groupId);
      List<GroupMemberModel> members = await getGroupMembers(groupIdInt);
      if (members.isNotEmpty) globalUtil.addGroupMembers(groupIdInt, members);

      // 根据用户要求，userId 就是 userName。成员列表缺失时必须再通过
      // 当前账号可见群资料确认，不能直接把群主误判成已被移除。
      final currentUserId = globalUtil.userName?.trim() ?? '';
      if (currentUserId.isEmpty) return;
      final membership = await resolveGroupMembership(
        userId: currentUserId,
        groupId: groupIdInt,
        members: members,
      );
      if (membership.removalConfirmed) {
        print('未找到当前用户在群成员列表中');
        // 停止所有定时器，防止重复触发弹窗
        _timer?.cancel();
        _groupInfoTimer?.cancel();
        // 用户不在群成员列表中，说明已被移除出群聊
        if (mounted) {
          // 返回主界面，通过系统通知查看移群原因
          Navigator.of(context).pushNamedAndRemoveUntil(
            '/mainWidget',
            (route) => false, // 清除所有路由，使mainWidget成为根页面
          );
        }
        return;
      }

      final currentMember = membership.currentMember;
      final myRole =
          currentMember?.role ??
          (membership.visibleGroup?.creatorId == currentUserId
              ? GroupRolePolicy.owner
              : GroupRolePolicy.member);

      if (!mounted) return;
      setState(() {
        _myNickname = currentMember?.groupNickName ?? '';
        _myRole = myRole;
        if (members.isNotEmpty) _members = _memberViewModels(members);
      });
    } catch (e) {
      print('获取群聊成员列表失败: $e');
    }
  }

  List<Map<String, dynamic>> _memberViewModels(List<GroupMemberModel> members) {
    final groupId = int.tryParse(widget.groupId);
    return members.map((member) {
      final avatarUrl = UserAvatar.resolveUserAvatarUrl(
        member.userId,
        rawAvatar: member.avatar,
        groupId: groupId,
      );
      if (avatarUrl.isNotEmpty) {
        _avatarCache[member.userId] = avatarUrl;
      } else {
        _avatarCache.remove(member.userId);
      }
      return {
        'id': member.userId,
        'name': member.groupNickName,
        'avatar': avatarUrl,
      };
    }).toList();
  }

  void _editGroupName() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => AppTextEditorPage(
          title: '编辑群聊名称',
          initialValue: _groupName,
          hintText: '请输入群聊名称',
          maxLength: 30,
          allowEmpty: false,
          emptyMessage: '群聊名称不能为空',
          fieldKey: const Key('group_name_editor'),
          saveButtonKey: const Key('group_name_save_button'),
        ),
      ),
    );

    if (result != null && result.isNotEmpty) {
      try {
        print('开始更新群名称: $result');
        print('群名称长度: ${result.length}');
        print('群名称编码: ${result.runes}');
        // 获取当前用户的 userName
        String? currentUserId = globalUtil.userName;
        if (currentUserId == null) {
          throw Exception('当前用户未登录');
        }

        // 将 groupId 转换为 int 类型
        int groupIdInt = int.parse(widget.groupId);

        // 获取当前群的信息，用于保持 maxMembers 和 isActive 不变
        int maxMembers = _groupInfoModel?.maxMembers ?? 200;
        int isActive = _groupInfoModel?.isActive ?? 1;

        // 准备群公告内容，确保不是 '未设置'
        String description = _groupDescription == '未设置'
            ? ''
            : _groupDescription;
        print('群公告 (发送到服务器): $description');

        // 调用 API 更新群信息
        print('准备调用 updateGroupInfo');
        int code = await updateGroupInfo(
          currentUserId,
          groupIdInt,
          result.trim(), // 新的群名称，去除前后空格
          description, // 保持群公告不变
          maxMembers,
          isActive,
          null, // 不更新头像字段
        );
        print('updateGroupInfo 返回码: $code');

        if (code == 100) {
          setState(() {
            _groupName = result.trim();
          });

          // 显示成功提示
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('群名称更新成功'),
              duration: const Duration(seconds: 2),
            ),
          );
          print('群名称更新成功');
        } else {
          throw Exception('更新失败，错误码: $code');
        }
      } catch (e) {
        print('更新群名称失败: $e');

        // 显示错误提示
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('群名称更新失败: $e'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _editGroupAnnouncement() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => AppTextEditorPage(
          title: '编辑群介绍',
          initialValue: _groupAnnouncement == '未设置' ? '' : _groupAnnouncement,
          hintText: '请输入群介绍',
          maxLength: 20,
          maxLines: 4,
          fieldKey: const Key('group_description_editor'),
          saveButtonKey: const Key('group_description_save_button'),
        ),
      ),
    );

    if (result != null) {
      try {
        // 获取当前用户的 userName
        String? currentUserId = globalUtil.userName;
        if (currentUserId == null) {
          throw Exception('当前用户未登录');
        }

        // 将 groupId 转换为 int 类型
        int groupIdInt = int.parse(widget.groupId);

        // 获取当前群的信息，用于保持 maxMembers 和 isActive 不变
        int maxMembers = _groupInfoModel?.maxMembers ?? 200;
        int isActive = _groupInfoModel?.isActive ?? 1;

        // 准备新的群公告内容
        String newDescription = result.isEmpty ? '未设置' : result;

        // 准备发送到服务器的群公告内容，确保不是 '未设置'
        String descriptionForServer = result.isEmpty ? '' : result;

        int code = await updateGroupInfo(
          currentUserId,
          groupIdInt,
          _groupName, // 保持群名称不变
          descriptionForServer, // 新的群公告
          maxMembers,
          isActive,
          null, // 不更新头像字段
        );

        if (code == 100) {
          setState(() {
            _groupAnnouncement = newDescription;
            _groupDescription = newDescription; // 同时更新 _groupDescription
          });

          // 显示成功提示
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('群公告更新成功'),
              duration: const Duration(seconds: 2),
            ),
          );
          print('群公告更新成功');
        } else {
          throw Exception('更新失败，错误码: $code');
        }
      } catch (e) {
        print('更新群公告失败: $e');

        // 显示错误提示
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('群公告更新失败: $e'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _viewAllMembers() {
    // 导航到群成员页面
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => GroupMembersPage(
          groupId: widget.groupId,
          groupName: widget.groupName,
        ),
      ),
    );
  }

  void _exitGroup() {
    // 实现退出群聊功能
    showAppDialog(
      context: context,
      builder: (context) {
        return AppDialog(
          title: Text('退出群聊'),
          content: Text('确定要退出该群聊吗？退出后将不再接收群消息。'),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(context),
              child: Text('取消'),
            ),
            AppModalAction(
              destructive: true,
              onPressed: () async {
                Navigator.pop(context);

                try {
                  // 获取当前用户的 userName
                  String? currentUserId = globalUtil.userName;
                  if (currentUserId == null) {
                    throw Exception('当前用户未登录');
                  }

                  // 将 groupId 转换为 int 类型
                  int groupIdInt = int.parse(widget.groupId);

                  // 调用 minuGroup 函数，将用户自身从群聊中移除
                  int code = await minuGroup(groupIdInt, [currentUserId]);

                  if (code == 100) {
                    // 主动退群后立即清理本地群状态，并离开该群相关的全部页面。
                    // 仅 pop 设置页会重新露出仍在栈中的群聊页，也会让“我的群聊”
                    // 暂时保留旧数据，直到下一次定时刷新。
                    globalUtil.clearGroupMembers(groupIdInt);
                    await globalUtil.deleteChatRecords(
                      GlobalUtil.groupConversationKey(groupIdInt),
                    );
                    if (!context.mounted) return;
                    Navigator.of(
                      context,
                    ).pushNamedAndRemoveUntil('/mainWidget', (route) => false);
                  } else {
                    throw Exception('退出群聊失败，错误码: $code');
                  }
                } catch (e) {
                  print('退出群聊失败: $e');
                  // 显示错误提示
                  showAppDialog(
                    context: context,
                    builder: (context) {
                      return AppDialog(
                        title: Text('提示'),
                        content: Text('退出群聊失败: $e'),
                        actions: [
                          AppModalAction(
                            onPressed: () => Navigator.pop(context),
                            child: Text('确定'),
                          ),
                        ],
                      );
                    },
                  );
                }
              },
              child: Text('确定'),
            ),
          ],
        );
      },
    );
  }

  void _showDeleteChatHistoryDialog() {
    showAppDialog(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: Text('删除群聊记录'),
        content: Text('将永久删除该群在服务器和本机保存的全部聊天记录，所有群成员均无法再查看。确定继续吗？'),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text('取消'),
          ),
          AppModalAction(
            destructive: true,
            onPressed: () async {
              Navigator.pop(dialogContext);
              final currentUserName = globalUtil.userName ?? '';
              if (currentUserName.isEmpty) {
                _showSnackBar('当前用户未登录');
                return;
              }
              try {
                final response = await deleteGroupChatHistoryApi(
                  userName: currentUserName,
                  groupId: int.parse(widget.groupId),
                );
                if (response['code'] != 100) {
                  throw Exception(response['msg'] ?? '服务器删除失败');
                }
                await globalUtil.deleteChatRecords(
                  GlobalUtil.groupConversationKey(widget.groupId),
                );
                if (!mounted) return;
                _showSnackBar('群聊记录已删除');
                Navigator.pop(context, true);
              } catch (error) {
                debugPrint('删除群聊记录失败: $error');
                if (mounted) _showSnackBar('删除群聊记录失败，请重试');
              }
            },
            child: Text('删除'),
          ),
        ],
      ),
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  void _openGroupResources() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupResourcesPage(
          groupId: int.parse(widget.groupId),
          groupName: _groupName,
        ),
      ),
    );
  }

  Widget _buildResourceShortcut({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    required String subtitle,
    required GroupResourceType type,
    required JadeGlassPalette palette,
  }) {
    return Expanded(
      child: Material(
        color: palette.isDark
            ? const Color(0x4010B981)
            : palette.softChipBg,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => GroupResourceListPage(
                groupId: int.parse(widget.groupId),
                groupName: _groupName,
                type: type,
              ),
            ),
          ),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.softChipBorder, width: 1),
            ),
            child: Row(
              children: [
                JadeGlassIconBox(
                  icon: icon,
                  background: iconBg,
                  color: iconColor,
                  size: 40,
                  iconSize: 21,
                  radius: 12,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _editMyNickname() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => AppTextEditorPage(
          title: '设置本群昵称',
          initialValue: _myNickname,
          hintText: '请输入我在本群的昵称',
          maxLength: 30,
          fieldKey: const Key('group_nickname_editor'),
          saveButtonKey: const Key('group_nickname_save_button'),
        ),
      ),
    );

    if (result != null) {
      try {
        // 获取当前用户的 userName（userId）
        String? currentUserId = globalUtil.userName;
        if (currentUserId == null) {
          throw Exception('当前用户未登录');
        }

        // 将 groupId 转换为 int 类型
        int groupIdInt = int.parse(widget.groupId);

        // 调用 API 更新信息
        int code = await updateGroupMemberNickname(
          currentUserId,
          groupIdInt,
          result.trim(),
        );

        if (code == 100) {
          setState(() {
            _myNickname = result.trim();
          });

          // 显示成功提示
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('昵称更新成功'),
              duration: const Duration(seconds: 2),
            ),
          );
        } else {
          throw Exception('更新失败，错误码: $code');
        }
      } catch (e) {
        print('更新群昵称失败: $e');

        // 显示错误提示
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('昵称更新失败: $e'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Widget _buildInfoRow({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    required JadeGlassPalette palette,
    String? value,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    final rowContent = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          JadeGlassIconBox(
            icon: icon,
            background: iconBg,
            color: iconColor,
            size: 38,
            iconSize: 20,
            radius: 12,
          ),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child:
                  trailing ??
                  Text(
                    value ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 14.5,
                      color: palette.textSecondary,
                    ),
                  ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              color: palette.textSecondary.withValues(alpha: 0.75),
              size: 21,
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return rowContent;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: rowContent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '群聊设置',
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          12,
          8,
          12,
          MediaQuery.paddingOf(context).bottom + 32,
        ),
        children: [
          // 群聊基本信息头卡
          JadeGlassCard(
            radius: 22,
            child: Stack(
              children: [
                Positioned(
                  right: -28,
                  top: -28,
                  child: IgnorePointer(
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFF10B981).withValues(
                              alpha: palette.isDark ? 0.22 : 0.14,
                            ),
                            const Color(0xFF10B981).withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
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
                        child: UserAvatar(
                          imageUrl: _groupAvatar,
                          radius: 30,
                          isGroup: true,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _groupName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              _groupDescription.isNotEmpty
                                  ? _groupDescription
                                  : '未设置群公告',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: palette.textSecondary,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 群聊成员卡片
          JadeGlassCard(
            radius: 20,
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '群聊成员',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                    Material(
                      color: palette.emeraldTileBg,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _viewAllMembers,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4.5,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '查看${_members.length}名成员',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.accentIcon,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: palette.accentIcon,
                                size: 16,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 76,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _members.length + (_canManageMembers ? 2 : 1),
                    itemBuilder: (context, index) {
                      if (index < _members.length) {
                        final member = _members[index];
                        return Container(
                          width: 56,
                          margin: const EdgeInsets.only(right: 10),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(1.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: palette.glassCardBorder,
                                    width: 1,
                                  ),
                                ),
                                child: UserAvatar(
                                  imageUrl:
                                      (member['avatar']?.toString().isNotEmpty ==
                                          true)
                                      ? member['avatar'].toString()
                                      : (_avatarCache[member['id']] ?? ''),
                                  radius: 22,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                member['name'],
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.textPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        );
                      } else if (index == _members.length) {
                        return Container(
                          width: 56,
                          margin: const EdgeInsets.only(right: 10),
                          child: GestureDetector(
                            onTap: _inviteMembers,
                            child: Column(
                              children: [
                                Container(
                                  width: 47,
                                  height: 47,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: palette.emeraldTileBg,
                                    border: Border.all(
                                      color: palette.softChipBorder,
                                      width: 1,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.add_rounded,
                                    color: palette.accentIcon,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '邀请',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: palette.accentIcon,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      } else if (_canManageMembers &&
                          index == _members.length + 1) {
                        return Container(
                          width: 56,
                          margin: const EdgeInsets.only(right: 10),
                          child: GestureDetector(
                            onTap: () {
                              Navigator.pushNamed(
                                context,
                                '/selectGroupMembersToRemovePage',
                                arguments: {'groupId': widget.groupId},
                              ).then((result) {
                                if (result != null) {
                                  _fetchGroupMembers();
                                }
                              });
                            },
                            child: Column(
                              children: [
                                Container(
                                  width: 47,
                                  height: 47,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: palette.dangerTileBg,
                                    border: Border.all(
                                      color: palette.dangerFg.withValues(
                                        alpha: 0.2,
                                      ),
                                      width: 1,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.remove_rounded,
                                    color: palette.dangerFg,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '移除',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: palette.dangerFg,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      } else {
                        return const SizedBox.shrink();
                      }
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 群消息免打扰开关
          JadeGlassCard(
            key: const ValueKey('group_notification_settings_card'),
            radius: 20,
            child: Material(
              color: Colors.transparent,
              child: SwitchListTile(
                key: const ValueKey('group_mute_switch'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 7,
                ),
                secondary: JadeGlassIconBox(
                  icon: Icons.notifications_off_outlined,
                  background: palette.emeraldTileBg,
                  color: palette.accentIcon,
                  size: 40,
                  iconSize: 21,
                  radius: 12,
                ),
                title: Text(
                  '群消息免打扰',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '开启后不再响铃或弹窗提醒',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
                value: _groupMuted,
                activeThumbColor: Colors.white,
                activeTrackColor: palette.accentIcon,
                inactiveThumbColor: Colors.white,
                inactiveTrackColor: palette.isDark
                    ? const Color(0xFF283C34)
                    : const Color(0xFFD6E3DD),
                trackOutlineColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                onChanged: _setGroupMuted,
              ),
            ),
          ),

          const SizedBox(height: 14),

          // 查找聊天内容（群消息搜索）
          JadeGlassCard(
            key: const ValueKey('group_message_search_card'),
            radius: 20,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  final parsedId = int.tryParse(widget.groupId);
                  if (parsedId == null || parsedId <= 0) return;
                  unawaited(
                    openGroupMessageSearch(context, groupId: parsedId),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      JadeGlassIconBox(
                        icon: Icons.manage_search_rounded,
                        background: palette.emeraldTileBg,
                        color: palette.accentIcon,
                        size: 40,
                        iconSize: 22,
                        radius: 12,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '查找聊天内容',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '按关键词、成员、日期或类型搜索本群消息',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: palette.textSecondary,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 14),

          // 群资源卡片
          JadeGlassCard(
            radius: 20,
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _openGroupResources,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '群资源',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '全部',
                            style: TextStyle(
                              fontSize: 13,
                              color: palette.textSecondary,
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: palette.textSecondary,
                            size: 19,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _buildResourceShortcut(
                      icon: Icons.folder_rounded,
                      iconBg: palette.isDark
                          ? const Color(0x33F59E0B)
                          : const Color(0xFFFFF4DE),
                      iconColor: palette.isDark
                          ? const Color(0xFFFBBF24)
                          : const Color(0xFFD97706),
                      label: '群文件',
                      subtitle: '共享文档与资料',
                      type: GroupResourceType.file,
                      palette: palette,
                    ),
                    const SizedBox(width: 10),
                    _buildResourceShortcut(
                      icon: Icons.photo_library_rounded,
                      iconBg: palette.tealTileBg,
                      iconColor: palette.tealIcon,
                      label: '群相册',
                      subtitle: '照片与精彩视频',
                      type: GroupResourceType.album,
                      palette: palette,
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 9),
            child: Text(
              '群聊信息',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: palette.textSecondary,
              ),
            ),
          ),

          // 群聊信息分组卡
          JadeGlassCard(
            radius: 20,
            child: Column(
              children: [
                _buildInfoRow(
                  icon: Icons.badge_outlined,
                  iconBg: palette.emeraldTileBg,
                  iconColor: palette.accentIcon,
                  label: '群聊名称',
                  value: _groupName,
                  palette: palette,
                  onTap: _editGroupName,
                ),
                Divider(
                  height: 1,
                  indent: 66,
                  endIndent: 16,
                  color: palette.divider,
                ),
                _buildInfoRow(
                  icon: Icons.photo_camera_outlined,
                  iconBg: palette.tealTileBg,
                  iconColor: palette.tealIcon,
                  label: '群头像',
                  palette: palette,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.all(1),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: palette.glassCardBorder,
                            width: 1,
                          ),
                        ),
                        child: _groupAvatar.isNotEmpty &&
                                !_groupAvatar.startsWith('http') &&
                                File(_groupAvatar).existsSync()
                            ? ClipOval(
                                child: Image.file(
                                  File(_groupAvatar),
                                  width: 32,
                                  height: 32,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : UserAvatar(
                                imageUrl: _groupAvatar,
                                radius: 16,
                                isGroup: true,
                              ),
                      ),
                      Text(
                        '修改',
                        style: TextStyle(
                          fontSize: 14,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  onTap: _pickGroupAvatar,
                ),
                Divider(
                  height: 1,
                  indent: 66,
                  endIndent: 16,
                  color: palette.divider,
                ),
                _buildInfoRow(
                  icon: Icons.description_outlined,
                  iconBg: palette.jadeTileBg,
                  iconColor: palette.jadeIcon,
                  label: '群介绍',
                  value: _groupAnnouncement,
                  palette: palette,
                  onTap: _editGroupAnnouncement,
                ),
                Divider(
                  height: 1,
                  indent: 66,
                  endIndent: 16,
                  color: palette.divider,
                ),
                _buildInfoRow(
                  icon: Icons.person_outline_rounded,
                  iconBg: palette.slateTileBg,
                  iconColor: palette.slateIcon,
                  label: '我在本群的昵称',
                  value: _myNickname.isEmpty ? '未设置' : _myNickname,
                  palette: palette,
                  onTap: _editMyNickname,
                ),
                Divider(
                  height: 1,
                  indent: 66,
                  endIndent: 16,
                  color: palette.divider,
                ),
                _buildInfoRow(
                  icon: Icons.tag_rounded,
                  iconBg: palette.emeraldTileBg,
                  iconColor: palette.accentIcon,
                  label: '群号',
                  value: widget.groupId,
                  palette: palette,
                ),
                Divider(
                  height: 1,
                  indent: 66,
                  endIndent: 16,
                  color: palette.divider,
                ),
                _buildInfoRow(
                  icon: Icons.calendar_today_outlined,
                  iconBg: palette.tealTileBg,
                  iconColor: palette.tealIcon,
                  label: '创建时间',
                  value: _groupCreatedAt.isNotEmpty ? _groupCreatedAt : '加载中...',
                  palette: palette,
                ),
              ],
            ),
          ),

          if (_canManageMembers) ...[
            const SizedBox(height: 18),
            JadeGlassCard(
              radius: 18,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _showDeleteChatHistoryDialog,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.delete_sweep_outlined,
                          color: palette.dangerFg,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '删除群聊记录',
                          style: TextStyle(
                            color: palette.dangerFg,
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
          ],

          const SizedBox(height: 12),

          // 退出群聊按钮
          DecoratedBox(
            decoration: BoxDecoration(
              color: palette.dangerFg,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: palette.dangerFg.withValues(alpha: 0.25),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: _exitGroup,
                child: const SizedBox(
                  height: 52,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.logout_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Text(
                        '退出群聊',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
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
    );
  }
}
