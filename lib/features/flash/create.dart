part of 'flash.dart';

class FlashCreatePage extends StatelessWidget {
  const FlashCreatePage({super.key, this.normal});
  final WidgetBuilder? normal;

  Future<void> _showRules(BuildContext context) async {
    final p = JadeGlassPalette.of(context);
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    await showAppDialog<void>(
      context: context,
      builder: (c) => AppDialog(
        title: Row(
          children: [
            Icon(Icons.bolt_rounded, color: accent, size: 22),
            const SizedBox(width: 6),
            const Text('闪聊说明'),
          ],
        ),
        content: Text(
          _notice,
          style: TextStyle(color: p.textSecondary, fontSize: 13.5, height: 1.6),
        ),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(c),
            child: const Text('我知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final spec = ShopSkin.of(context).spec;
    final accent = spec.accent(p.isDark);
    void push(WidgetBuilder w) =>
        Navigator.push(context, MaterialPageRoute(builder: w));
    Widget option(
      IconData icon,
      String title,
      String sub,
      VoidCallback action, {
      bool on = false,
      String? tag,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: action,
          borderRadius: BorderRadius.circular(21),
          child: _panel(
            context,
            Row(
              children: [
                _badge(context, icon, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (tag != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(
                                  alpha: p.isDark ? 0.24 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sub,
                        style: TextStyle(
                          color: p.textSecondary,
                          height: 1.4,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, color: p.textSecondary),
              ],
            ),
            highlight: on,
          ),
        ),
      ),
    );
    return JadeGlassPageScaffold(
      title: normal == null ? '发起闪聊' : '创建群聊',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          if (normal != null)
            option(
              Icons.groups_rounded,
              '普通群聊',
              '长期使用，保留完整群互动与群资料功能',
              () async {
                final created = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute<bool>(builder: normal!),
                );
                if (created == true && context.mounted) {
                  Navigator.pop(context, true);
                }
              },
            ),
          option(
            Icons.bolt_rounded,
            '创建闪聊群',
            '邀请好友，24 小时后自动解散',
            () => push((_) => const _Invite()),
            on: true,
            tag: '24h 轻聊',
          ),
          option(
            Icons.dialpad_rounded,
            '面对面建群',
            '附近的朋友输入相同四位数字即可加入',
            () => push((_) => const _Face()),
            tag: '近距离',
          ),
          option(
            Icons.qr_code_scanner_rounded,
            '扫码加入闪聊',
            '扫描群主展示的二维码，无需定位',
            () => _scan(context),
            tag: '免定位',
          ),
          const SizedBox(height: 6),
          _panel(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final chip in const ['24h 自动解散', '仅本机加密留存', '可转正式群'])
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: p.softChipBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.softChipBorder),
                        ),
                        child: Text(
                          chip,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () => _showRules(context),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      '闪聊仅在线转发且无云端备份，点此查看完整说明 ›',
                      style: TextStyle(
                        color: accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            padding: const EdgeInsets.all(13),
            radius: 18,
          ),
        ],
      ),
    );
  }
}

const _notice =
    '闪聊仅向在线成员实时转发。消息和附件留在各自手机上，离线时可能漏收。解散后会话保留在聊天列表，删除后无法恢复。若转为正式群，成员手机上的原记录将补交服务器。';

Future<void> _scan(BuildContext context) async {
  if (!await _confirm(context, '扫码加入闪聊', _notice, '开始扫码') || !context.mounted) {
    return;
  }
  bool used = false;
  final code = await Navigator.push<String>(
    context,
    MaterialPageRoute(
      builder: (c) => JadeGlassPageScaffold(
        title: '扫描闪聊二维码',
        body: MobileScanner(
          onDetect: (capture) {
            if (used || capture.barcodes.isEmpty) return;
            final raw = capture.barcodes.first.rawValue ?? '';
            if (RegExp(r'^qxflash:[0-9]{8,10}:[0-9a-f]{64}$').hasMatch(raw)) {
              used = true;
              Navigator.pop(c, raw);
            }
          },
        ),
      ),
    ),
  );
  if (code == null || !context.mounted) return;
  final parts = code.split(':');
  try {
    final result = await flash.action('join', {
      'id': int.parse(parts[1]),
      'ticket': parts[2],
    });
    if (context.mounted) _open(context, result['room']['id'], replace: true);
  } catch (e) {
    if (context.mounted) _toast(context, e);
  }
}

Future<void> _qr(BuildContext context, int id) async {
  try {
    final result = await flash.action('ticket', {'id': id});
    if (!context.mounted) return;
    final roomName = flash.rooms[id]?['name']?.toString() ?? '闪聊群';
    await showAppSheet<void>(
      context: context,
      builder: (c) {
        final p = JadeGlassPalette.of(c);
        final accent = ShopSkin.of(c).spec.accent(p.isDark);
        return AppSheet(
          title: const Text('闪聊入群二维码'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      accent.withValues(alpha: p.isDark ? 0.24 : 0.12),
                      p.glassCardBg,
                    ],
                  ),
                  border: Border.all(color: accent.withValues(alpha: 0.30)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.bolt_rounded, size: 17, color: accent),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            roomName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.16),
                            blurRadius: 14,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: QrImageView(
                        data: "qxflash:$id:${result['ticket']}",
                        size: 204,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '通过「创建群聊 → 扫码加入闪聊」进入\n${_time(result['valid'])} 前有效，再次生成后旧码失效',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
            ],
          ),
        );
      },
    );
  } catch (e) {
    if (context.mounted) _toast(context, e);
  }
}

class _Invite extends StatefulWidget {
  const _Invite({this.room});
  final FlashData? room;
  @override
  State<_Invite> createState() => _InviteState();
}

class _InviteState extends State<_Invite> {
  final selected = <String>{};
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  String query = '', name = '';
  bool busy = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String _friendDisplayName(dynamic f) => [
    f.remarks as String?,
    f.nickName as String?,
    f.userName as String?,
  ].firstWhere((v) => v != null && v.isNotEmpty)!;

  void _toggleFriend(String userName) {
    setState(() {
      if (selected.contains(userName)) {
        selected.remove(userName);
      } else if (selected.length < 99) {
        selected.add(userName);
      }
    });
    HapticFeedback.selectionClick();
  }

  Future<void> _showFlashRules() async {
    await showAppDialog<void>(
      context: context,
      builder: (ctx) => AppDialog(
        title: const Text('24 小时闪聊说明'),
        content: const Text(_notice),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('我知道了'),
          ),
        ],
      ),
    );
  }

  Future<void> submit() async {
    if (selected.isEmpty || busy) return;
    setState(() => busy = true);
    try {
      final id = widget.room?['id'];
      final v = await flash.action(id == null ? 'create' : 'invite', {
        'users': selected.toList(),
        if (id != null) 'id': id,
        'name': name.trim().isEmpty ? '好友闪聊' : name.trim(),
      });
      if (!mounted) return;
      if (id == null) {
        _open(context, v['room']['id'], replace: true);
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      if (context.mounted) _toast(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final spec = ShopSkin.of(context).spec;
    final accent = spec.accent(p.isDark);
    final accentEnd = p.isDark ? spec.accentEndDark : spec.accentEndLight;
    final allFriends = (GlobalUtil().userInfoModel.friendListData ?? [])
        .where(
          (f) =>
              f.userName != null &&
              f.userName != _me &&
              widget.room?['members']?[f.userName] == null,
        )
        .toList();
    final byUser = {for (final f in allFriends) f.userName!: f};
    final list = allFriends
        .where(
          (f) => [
            f.nickName,
            f.userName,
            f.remarks,
          ].join(' ').toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    final isCreate = widget.room == null;
    final enabled = selected.isNotEmpty && !busy;

    return JadeGlassPageScaffold(
      title: isCreate ? '创建闪聊群' : '邀请好友',
      trailing: isCreate
          ? IconButton(
              key: const ValueKey('flash_rule_icon_btn'),
              tooltip: '闪聊规则说明',
              icon: Icon(Icons.help_outline_rounded, color: accent, size: 21),
              onPressed: _showFlashRules,
            )
          : null,
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
                children: [
                  if (isCreate) ...[
                    // Stage 1: Compact Flash Identity Card + Pill Group Name Input
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
                      decoration: BoxDecoration(
                        color: p.glassCardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: accent.withValues(
                            alpha: p.isDark ? 0.36 : 0.24,
                          ),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(
                              alpha: p.isDark ? 0.14 : 0.08,
                            ),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [accent, accentEnd],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: accent.withValues(alpha: 0.28),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.bolt_rounded,
                                  color: Colors.white,
                                  size: 21,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '24 小时闪聊',
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        InkWell(
                                          key: const ValueKey('flash_rule_btn'),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          onTap: _showFlashRules,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: accent.withValues(
                                                alpha: p.isDark ? 0.20 : 0.10,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  '规则说明',
                                                  style: TextStyle(
                                                    color: accent,
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                Icon(
                                                  Icons.chevron_right_rounded,
                                                  size: 14,
                                                  color: accent,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        for (final tag in const [
                                          '仅在线转发',
                                          '本地留存 · 可转正式群',
                                        ])
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: accentEnd.withValues(
                                                alpha: p.isDark ? 0.20 : 0.10,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              tag,
                                              style: TextStyle(
                                                color: p.isDark
                                                    ? Colors.white.withValues(
                                                        alpha: 0.88,
                                                      )
                                                    : accentEnd,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const ValueKey('flash_group_name_input'),
                            controller: _nameCtrl,
                            maxLength: 18,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              counterText: '',
                              hintText: '输入闪聊群名（选填，默认好友闪聊）',
                              hintStyle: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.normal,
                              ),
                              suffixText: '${name.characters.length}/18',
                              suffixStyle: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                              filled: true,
                              fillColor: p.softChipBg,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 11,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: p.softChipBorder),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: p.softChipBorder),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(
                                  color: accent,
                                  width: 1.4,
                                ),
                              ),
                            ),
                            onChanged: (v) => setState(() => name = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Stage 2: Frosted Glass Search Pill
                  Container(
                    decoration: BoxDecoration(
                      color: p.glassCardBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: p.glassCardBorder),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(
                            alpha: p.isDark ? 0.10 : 0.06,
                          ),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: TextField(
                      key: const ValueKey('flash_friend_search'),
                      controller: _searchCtrl,
                      style: TextStyle(color: p.textPrimary, fontSize: 14),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          size: 20,
                          color: accent,
                        ),
                        suffixIcon: query.isNotEmpty
                            ? IconButton(
                                tooltip: '清空搜索',
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: p.textSecondary,
                                ),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => query = '');
                                },
                              )
                            : null,
                        hintText: '按昵称、备注或账号搜索',
                        hintStyle: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13.5,
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                      onChanged: (v) => setState(() => query = v),
                    ),
                  ),

                  // Stage 3: Selected Friends Avatar Capsule Strip
                  if (selected.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      child: Row(
                        children: [
                          Text(
                            '已选 ${selected.length} 人',
                            style: TextStyle(
                              color: accent,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 8),
                          for (final userName in selected) ...[
                            Padding(
                              padding: const EdgeInsets.only(right: 7),
                              child: Material(
                                key: ValueKey('flash_selected_chip_$userName'),
                                color: p.glassCardBg,
                                shape: StadiumBorder(
                                  side: BorderSide(
                                    color: accent.withValues(
                                      alpha: p.isDark ? 0.42 : 0.30,
                                    ),
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () => _toggleFriend(userName),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      4,
                                      3.5,
                                      8,
                                      3.5,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        UserAvatar(
                                          imageUrl:
                                              (byUser[userName]?.avatar ?? '')
                                                  .isEmpty
                                              ? ''
                                              : GlobalUtil().getImageURL(
                                                  userName,
                                                  byUser[userName]!.avatar!,
                                                ),
                                          radius: 10,
                                        ),
                                        const SizedBox(width: 5),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 96,
                                          ),
                                          child: Text(
                                            byUser[userName] != null
                                                ? _friendDisplayName(
                                                    byUser[userName],
                                                  )
                                                : userName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 3),
                                        Icon(
                                          Icons.close_rounded,
                                          size: 13.5,
                                          color: p.textSecondary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 12),

                  // Stage 4: Floating Frosted Friend Micro-Cards
                  if (list.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 30,
                      ),
                      decoration: BoxDecoration(
                        color: p.glassCardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: p.glassCardBorder),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            query.isEmpty
                                ? Icons.group_add_outlined
                                : Icons.person_search_rounded,
                            size: 28,
                            color: p.textSecondary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            query.isEmpty ? '暂无可邀请的好友' : '未找到匹配的好友',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final f in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: _buildFriendCard(
                          context: context,
                          userName: f.userName!,
                          displayName: _friendDisplayName(f),
                          avatarFile: f.avatar ?? '',
                          picked: selected.contains(f.userName),
                          p: p,
                          accent: accent,
                          accentEnd: accentEnd,
                        ),
                      ),
                ],
              ),
            ),

            // Stage 5: Frosted Floating Bottom Dock CTA
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: p.glassCardBg.withValues(alpha: p.isDark ? 0.90 : 0.86),
                border: Border(top: BorderSide(color: p.glassCardBorder)),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const ValueKey('flash_create_submit'),
                  borderRadius: BorderRadius.circular(16),
                  onTap: enabled ? submit : null,
                  child: Ink(
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: enabled
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [accent, accentEnd],
                            )
                          : null,
                      color: enabled ? null : p.softChipBg,
                      border: enabled
                          ? null
                          : Border.all(color: p.softChipBorder),
                      boxShadow: enabled
                          ? [
                              BoxShadow(
                                color: accent.withValues(alpha: 0.30),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ]
                          : null,
                    ),
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isCreate) ...[
                            Icon(
                              Icons.bolt_rounded,
                              size: 19,
                              color: enabled ? Colors.white : p.textSecondary,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            busy
                                ? '正在处理…'
                                : '${isCreate ? '创建闪聊群' : '邀请好友'}（${selected.length}）',
                            style: TextStyle(
                              color: enabled ? Colors.white : p.textSecondary,
                              fontSize: 15,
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

  Widget _buildFriendCard({
    required BuildContext context,
    required String userName,
    required String displayName,
    required String avatarFile,
    required bool picked,
    required JadeGlassPalette p,
    required Color accent,
    required Color accentEnd,
  }) {
    return Material(
      key: ValueKey('flash_friend_card_$userName'),
      color: picked
          ? Color.alphaBlend(
              accent.withValues(alpha: p.isDark ? 0.16 : 0.07),
              p.glassCardBg,
            )
          : p.glassCardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: picked
              ? accent.withValues(alpha: p.isDark ? 0.56 : 0.42)
              : p.glassCardBorder,
          width: picked ? 1.3 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _toggleFriend(userName),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(1.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: picked
                        ? accent.withValues(alpha: 0.7)
                        : p.softChipBorder,
                    width: 1.4,
                  ),
                ),
                child: _avatar(userName, avatarFile),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: picked
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [accent, accentEnd],
                        )
                      : null,
                  color: picked ? null : p.softChipBg,
                  border: Border.all(
                    color: picked
                        ? Colors.transparent
                        : accent.withValues(alpha: p.isDark ? 0.36 : 0.28),
                    width: 1.6,
                  ),
                  boxShadow: picked
                      ? [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.34),
                            blurRadius: 7,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: picked
                    ? const Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: Colors.white,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _avatar(String user, String file) => UserAvatar(
  imageUrl: file.isEmpty ? '' : GlobalUtil().getImageURL(user, file),
  radius: 19,
);

Future<Position?> selectLobbyFix(
  Stream<Position> fixes, {
  Future<void>? cancel,
  Duration limit = const Duration(seconds: 15),
}) async {
  final result = Completer<Position?>();
  cancel?.then((_) {
    if (!result.isCompleted) result.complete(null);
  });
  final subscription = fixes.listen(
    (p) {
      if (result.isCompleted) return;
      if (p.accuracy > 0 &&
          p.accuracy <= 50 &&
          DateTime.now().difference(p.timestamp).abs() <=
              const Duration(seconds: 10)) {
        result.complete(p);
      }
    },
    onError: (Object e) {
      if (!result.isCompleted) result.completeError(e);
    },
    onDone: () {
      if (!result.isCompleted) result.complete(null);
    },
  );
  try {
    return await result.future.timeout(limit, onTimeout: () => null);
  } finally {
    await subscription.cancel();
  }
}

class _Face extends StatefulWidget {
  const _Face();
  @override
  State<_Face> createState() => _FaceState();
}

class _FaceState extends State<_Face> {
  final _disposed = Completer<void>();

  @override
  void dispose() {
    _disposed.complete();
    super.dispose();
  }

  String pin = '';
  bool busy = false;
  Future<void> join() async {
    if (pin.length != 4 || busy) return;
    setState(() => busy = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (![
        LocationPermission.always,
        LocationPermission.whileInUse,
      ].contains(perm)) {
        throw '未获得定位权限，也可以扫码加入';
      }
      if (!mounted) return;
      // A cached network fix may place two adjacent phones in different lobbies.
      // Stop listening after the first fresh, precise fix or the deadline.
      final fixes = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
        ),
      );
      final pos = await selectLobbyFix(fixes, cancel: _disposed.future);
      if (pos == null) throw '定位精度不足，请开启精确定位后重试，或扫码加入';
      if (!mounted) return;
      final result = await flash.action('create', {
        'pin': pin,
        'lat': pos.latitude,
        'lon': pos.longitude,
      });
      if (mounted) _open(context, result['room']['id'], replace: true);
    } catch (e) {
      if (mounted) {
        _toast(context, e is String ? e : '暂时无法定位，请检查定位服务或扫码加入');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final spec = ShopSkin.of(context).spec;
    final accent = spec.accent(p.isDark);
    final accentEnd = p.isDark ? spec.accentEndDark : spec.accentEndLight;
    final canJoin = pin.length == 4 && !busy;

    return JadeGlassPageScaffold(
      title: '面对面建群',
      trailing: IconButton(
        tooltip: '扫码加入',
        onPressed: busy ? null : () => _scan(context),
        icon: const Icon(Icons.qr_code_scanner_rounded),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
          children: [
            // Radar + 4-digit crystal PIN card
            _panel(
              context,
              Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          accent.withValues(alpha: p.isDark ? 0.30 : 0.20),
                          accent.withValues(alpha: 0),
                        ],
                      ),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.32),
                        width: 1.2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: _badge(context, Icons.bolt_rounded, size: 46),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '和身边的朋友输入相同 4 位数字',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '附近 100 米精准匹配 · 大厅有效 5 分钟',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      for (int i = 0; i < 4; i++)
                        Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            height: 58,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              color: p.isDark
                                  ? Colors.white.withValues(alpha: 0.07)
                                  : Colors.white.withValues(alpha: 0.90),
                              border: Border.all(
                                color: i == pin.length
                                    ? accent
                                    : i < pin.length
                                    ? accent.withValues(alpha: 0.42)
                                    : p.glassCardBorder,
                                width: i == pin.length ? 1.8 : 1.1,
                              ),
                              boxShadow: i == pin.length
                                  ? [
                                      BoxShadow(
                                        color: accent.withValues(alpha: 0.20),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ]
                                  : null,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              i < pin.length ? pin[i] : '·',
                              style: TextStyle(
                                color: i < pin.length
                                    ? accent
                                    : p.textSecondary.withValues(alpha: 0.5),
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              highlight: true,
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
            ),
            const SizedBox(height: 14),

            // Frosted Glass Numeric Keypad
            for (final row in const ['123', '456', '789', 'x0<'])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    for (final n in row.split(''))
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: TextButton(
                            style: TextButton.styleFrom(
                              backgroundColor: p.glassCardBg,
                              foregroundColor: p.textPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(color: p.glassCardBorder),
                              ),
                            ),
                            onPressed: busy
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      if (n == 'x') {
                                        pin = '';
                                      } else if (n == '<') {
                                        if (pin.isNotEmpty) {
                                          pin = pin.substring(0, pin.length - 1);
                                        }
                                      } else if (pin.length < 4) {
                                        pin += n;
                                      }
                                    });
                                  },
                            child: n == '<'
                                ? Icon(
                                    Icons.backspace_outlined,
                                    size: 20,
                                    color: p.textSecondary,
                                  )
                                : Text(
                                    n == 'x' ? '清空' : n,
                                    style: TextStyle(
                                      fontSize: n == 'x' ? 14 : 21,
                                      fontWeight: FontWeight.w700,
                                      color: n == 'x'
                                          ? p.textSecondary
                                          : p.textPrimary,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 6),

            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: canJoin
                    ? LinearGradient(colors: [accent, accentEnd])
                    : null,
                boxShadow: canJoin
                    ? [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.30),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ]
                    : null,
              ),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: canJoin ? Colors.transparent : null,
                  shadowColor: Colors.transparent,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                onPressed: canJoin ? join : null,
                child: Text(
                  busy ? '正在匹配附近的人…' : '进入等待大厅',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton.icon(
                onPressed: busy ? null : () => _scan(context),
                icon: Icon(
                  Icons.qr_code_scanner_rounded,
                  size: 16,
                  color: accent,
                ),
                label: Text(
                  '定位不便？直接扫码加入 ›',
                  style: TextStyle(
                    color: accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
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
