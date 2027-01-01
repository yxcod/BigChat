part of 'flash.dart';

class FlashCreatePage extends StatelessWidget {
  const FlashCreatePage({super.key, this.normal});
  final WidgetBuilder? normal;
  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    void push(WidgetBuilder w) =>
        Navigator.push(context, MaterialPageRoute(builder: w));
    Widget option(
      IconData icon,
      String title,
      String sub,
      VoidCallback action, {
      bool on = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: action,
        borderRadius: BorderRadius.circular(21),
        child: _panel(
          context,
          Row(
            children: [
              _badge(context, icon),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      sub,
                      style: TextStyle(
                        color: p.textSecondary,
                        height: 1.45,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.textSecondary),
            ],
          ),
          highlight: on,
        ),
      ),
    );
    return JadeGlassPageScaffold(
      title: normal == null ? '发起闪聊' : '创建群聊',
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          if (normal != null)
            option(
              Icons.groups_rounded,
              '普通群聊',
              '长期使用，保留完整群功能',
              () => push(normal!),
            ),
          option(
            Icons.bolt_rounded,
            '创建闪聊群',
            '邀请好友，24 小时后自动解散',
            () => push((_) => const _Invite()),
            on: true,
          ),
          option(
            Icons.dialpad_rounded,
            '面对面建群',
            '附近的朋友输入相同四位数字',
            () => push((_) => const _Face()),
          ),
          option(
            Icons.qr_code_scanner_rounded,
            '扫码加入闪聊',
            '扫描群主展示的二维码，无需定位',
            () => _scan(context),
          ),
          Text(
            _notice,
            style: TextStyle(
              color: p.textSecondary,
              height: 1.65,
              fontSize: 13,
            ),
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
    await showAppSheet<void>(
      context: context,
      builder: (c) => AppSheet(
        title: const Text('邀请身边的朋友'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: QrImageView(
                data: "qxflash:$id:${result['ticket']}",
                size: 208,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '通过「创建群聊 → 扫码加入闪聊」进入。\n${_time(result['valid'])} 前有效，再次生成后旧码失效。',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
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
  String query = '', name = '';
  bool busy = false;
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
    final list = (GlobalUtil().userInfoModel.friendListData ?? [])
        .where(
          (f) =>
              f.userName != null &&
              f.userName != _me &&
              widget.room?['members']?[f.userName] == null &&
              [
                f.nickName,
                f.userName,
                f.remarks,
              ].join(' ').toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    return JadeGlassPageScaffold(
      title: widget.room == null ? '创建闪聊群' : '邀请好友',
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (widget.room == null) ...[
                    _panel(
                      context,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '⚡ 24 小时闪聊',
                            style: TextStyle(
                              color: p.accentIcon,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _notice,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13,
                              height: 1.5,
                            ),
                          ),
                          TextField(
                            maxLength: 18,
                            decoration: const InputDecoration(
                              labelText: '群名（选填）',
                              hintText: '好友闪聊',
                            ),
                            onChanged: (v) => name = v,
                          ),
                        ],
                      ),
                      highlight: true,
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: '按昵称、备注或账号搜索',
                    ),
                    onChanged: (v) => setState(() => query = v),
                  ),
                  const SizedBox(height: 8),
                  if (list.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: Text('暂无可邀请的好友')),
                    ),
                  for (final f in list)
                    CheckboxListTile(
                      value: selected.contains(f.userName),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          if (selected.length < 99) selected.add(f.userName!);
                        } else {
                          selected.remove(f.userName);
                        }
                      }),
                      secondary: _avatar(f.userName!, f.avatar ?? ''),
                      title: Text(
                        [
                          f.remarks,
                          f.nickName,
                          f.userName,
                        ].firstWhere((v) => v != null && v.isNotEmpty)!,
                      ),
                      subtitle: Text(f.userName!),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: selected.isEmpty || busy ? null : submit,
                  child: Text(
                    '${widget.room == null ? '创建闪聊群' : '邀请好友'}（${selected.length}）',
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

Widget _avatar(String user, String file) => UserAvatar(
  imageUrl: file.isEmpty ? '' : GlobalUtil().getImageURL(user, file),
  radius: 19,
);

class _Face extends StatefulWidget {
  const _Face();
  @override
  State<_Face> createState() => _FaceState();
}

class _FaceState extends State<_Face> {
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
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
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
    return JadeGlassPageScaffold(
      title: '面对面建群',
      trailing: IconButton(
        onPressed: busy ? null : () => _scan(context),
        icon: const Icon(Icons.qr_code_scanner_rounded),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 40),
        children: [
          Center(child: _badge(context, Icons.near_me_rounded, size: 60)),
          const SizedBox(height: 17),
          const Text(
            '和身边的朋友输入相同的四位数字',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            '使用一次定位，在附近 100 米内匹配。等待大厅有效期 5 分钟，请核对成员后再建群。',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.textSecondary, height: 1.5),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              for (int i = 0; i < 4; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: _panel(
                      context,
                      Center(
                        child: Text(
                          i < pin.length ? pin[i] : '·',
                          style: TextStyle(
                            color: p.accentIcon,
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      highlight: i == pin.length,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          for (final row in ['123', '456', '789', 'x0<'])
            Row(
              children: [
                for (final n in row.split(''))
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: p.glassCardBg,
                          foregroundColor: p.textPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                if (n == 'x') {
                                  pin = '';
                                } else if (n == '<') {
                                  if (pin.isNotEmpty) {
                                    pin = pin.substring(0, pin.length - 1);
                                  }
                                } else if (pin.length < 4) {
                                  pin += n;
                                }
                              }),
                        child: n == '<'
                            ? const Icon(Icons.backspace_outlined)
                            : Text(
                                n == 'x' ? '清空' : n,
                                style: TextStyle(fontSize: n == 'x' ? 14 : 21),
                              ),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: pin.length == 4 && !busy ? join : null,
            child: Text(busy ? '正在匹配附近的人…' : '进入等待大厅'),
          ),
          const SizedBox(height: 12),
          Text(
            _notice,
            style: TextStyle(color: p.textSecondary, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }
}
