part of 'drive.dart';

class _DriveLocked implements Exception {
  const _DriveLocked();
}

class DrivePage extends StatelessWidget {
  const DrivePage({super.key});
  @override
  Widget build(BuildContext context) => const _DriveGate();
}

class DriveLockSettingsPage extends StatelessWidget {
  const DriveLockSettingsPage({super.key});
  @override
  Widget build(BuildContext context) => const _DriveGate(settings: true);
}

Future<bool> _authorizeSave(BuildContext context, String owner) async {
  if (!await _readNotice(context,owner) || !context.mounted) return false;
  final status = await callDrive(owner, 'lockStatus');
  if (!context.mounted || owner != _me) return false;
  if (status['enabled'] == false) return true;
  if (status['enabled'] != true) throw const _DriveLocked();
  final result = await Navigator.push<bool>(
    context,
    MaterialPageRoute(builder: (_) => const _DriveGate(once: true)),
  );
  return result == true && context.mounted && owner == _me;
}

enum _Phase { loading, failed, settings, unlock, draw, confirm, password, open }

class _DriveGate extends StatefulWidget {
  const _DriveGate({this.settings = false, this.once = false});
  final bool settings, once;
  @override
  State<_DriveGate> createState() => _DriveGateState();
}

class _DriveGateState extends State<_DriveGate> with WidgetsBindingObserver {
  final owner = _me;
  final session = GlobalUtil().token;
  final password = TextEditingController();
  _Phase phase = _Phase.loading;
  bool enabled = false, busy = false, disable = false, obscure = true;
  String pattern = '', message = '';
  int remaining = 5;
  Timer? timeout;
  DateTime? paused;
  bool get current => owner == _me && session == GlobalUtil().token;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) { if(mounted) load(); });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timeout?.cancel();
    password.dispose();
    super.dispose();
  }

  void relock() {
    if (!mounted || phase != _Phase.open || !enabled || !current) return;
    timeout?.cancel();
    AppConfig.setDriveTicket(null, null);
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).popUntil((r) => r == route || r.isFirst);
    }
    if (mounted) setState(() => phase = _Phase.unlock);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      paused = DateTime.now();
      password.clear();
    } else if (state == AppLifecycleState.resumed && paused != null) {
      if (DateTime.now().difference(paused!) >= const Duration(seconds: 30)) {
        relock();
      }
      paused = null;
    }
  }

  Future<void> load() async {
    try {
      if (!widget.settings && !widget.once && !await _readNotice(context,owner)) throw const _DriveLocked();
      if(!mounted||!current)return;
      final result = await callDrive(owner, 'lockStatus');
      if (!mounted || !current) return;
      if (result['enabled'] is! bool) throw const _DriveLocked();
      enabled = result['enabled'] == true;
      remaining = result['remaining'] as int? ?? 5;
      if (widget.once && !enabled) {
        Navigator.pop(context, true);
        return;
      }
      setState(
        () => phase = widget.settings
            ? _Phase.settings
            : enabled
            ? _Phase.unlock
            : _Phase.open,
      );
    } catch (_) {
      if (mounted) setState(() => phase = _Phase.failed);
    }
  }

  void start({bool closing = false}) {
    setState(() {
      pattern = message = '';
      disable = closing;
      obscure = true;
      password.clear();
      phase = closing ? _Phase.password : _Phase.draw;
    });
  }

  void drawn(String value) {
    if (busy) return;
    if (value.length < 4) {
      setState(() => message = '请至少连接 4 个不同的点');
    } else if (phase == _Phase.unlock) {
      submit('lockVerify', {'pattern': value});
    } else if (phase == _Phase.draw) {
      setState(() {
        pattern = value;
        message = '';
        phase = _Phase.confirm;
      });
    } else if (phase == _Phase.confirm) {
      setState(() {
        if (pattern != value) {
          pattern = '';
          message = '两次手势不一致，请重新绘制';
          phase = _Phase.draw;
        } else {
          message = '';
          phase = _Phase.password;
        }
      });
    }
  }

  Future<void> verifyPassword() async {
    if (busy) return;
    if (password.text.isEmpty) {
      setState(() => message = '请输入全信登录密码');
      return;
    }
    if (disable) {
      final confirmed = await showAppDialog<bool>(
        context: context,
        builder: (c) => AppDialog(
          title: const Text('关闭云盘手势密码？'),
          content: const Text('所有设备登录全信后都可以直接进入私人云盘。'),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消'),
            ),
            AppModalAction(
              destructive: true,
              onPressed: () => Navigator.pop(c, true),
              child: const Text('确认关闭'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    final secret = password.text;
    password.clear();
    await submit(disable ? 'lockDisable' : 'lockSet', {
      'password': secret,
      if (!disable) 'pattern': pattern,
    });
  }

  Future<void> submit(String op, Data body) async {
    if (busy || !current) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      Data result;
      try {
        result = await _requestDrive(owner, op, body);
      } on DioException catch (error) {
        if (error.response?.statusCode != 401) rethrow;
        result = {'code': 401};
      }
      if (!current) return;
      if (result['code'] == 440 || result['code'] == 401) {
        final nav = GlobalNavigatorKey.navigatorState;
        AppConfig.setDriveTicket(null, null);
        WebSocketManager().disconnect();
        PushNotificationService.instance.endSession();
        GlobalUtil().resetSessionState();
        await StorageUtil.clearAuthenticatedSession();
        if (nav != null && nav.mounted) {
          nav.pushNamedAndRemoveUntil('/login', (_) => false);
          ScaffoldMessenger.maybeOf(nav.context)?.showSnackBar(
            const SnackBar(content: Text('云盘验证失败次数过多或登录已失效，请重新登录')),
          );
        }
        return;
      }
      if (!mounted) return;
      if (result['code'] == 422) {
        remaining = result['remaining'] as int;
        message = op == 'lockVerify' ? '手势不正确，请重试' : '登录密码不正确，请重试';
        return;
      }
      if (result['code'] != 100) throw const _DriveLocked();
      remaining = 5;
      pattern = '';
      if (op == 'lockVerify') {
        final ticket = result['ticket'] as String;
        if (ticket.length != 32) throw const _DriveLocked();
        AppConfig.setDriveTicket(session, ticket);
        if (widget.once) {
          Navigator.pop(context, true);
          return;
        }
        phase = _Phase.open;
        timeout?.cancel();
        timeout = Timer(const Duration(minutes: 30), relock);
      } else {
        AppConfig.setDriveTicket(null, null);
        enabled = result['enabled'] as bool;
        phase = widget.settings ? _Phase.settings : _Phase.unlock;
        tip(context, disable ? '已关闭手势密码' : '手势密码已保存，所有设备同步生效');
      }
    } catch (_) {
      message = '未能确认验证结果，请检查网络后重试';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (phase == _Phase.open && current) return const _DriveBrowser();
    final p = JadeGlassPalette.of(context);
    final drawing = {
      _Phase.unlock,
      _Phase.draw,
      _Phase.confirm,
    }.contains(phase);
    final title = switch (phase) {
      _Phase.settings => enabled ? '手势保护已开启' : '保护你的私人云盘',
      _Phase.unlock => '绘制手势解锁',
      _Phase.draw => enabled ? '绘制新手势' : '设置手势密码',
      _Phase.confirm => '再次绘制相同手势',
      _Phase.password => '验证全信登录密码',
      _Phase.failed => '无法读取云盘安全设置',
      _ => '正在检查云盘安全设置',
    };
    final hint = switch (phase) {
      _Phase.settings => '手势密码绑定当前账号，换设备也生效。忘记手势时，可用登录密码重置。',
      _Phase.unlock => '重新进入、后台停留 30 秒或解锁满 30 分钟后需再次验证。',
      _Phase.password =>
        disable ? '验证通过后将关闭所有设备的云盘手势保护。' : '输入当前账号的登录密码，确认保存新手势。',
      _Phase.failed => '请检查网络及服务端版本后重试。',
      _Phase.draw || _Phase.confirm => '一笔连接至少 4 个点，经过中间点时会自动连上。',
      _ => '',
    };
    Widget action(String label, VoidCallback onTap, {bool danger = false}) =>
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: danger ? p.dangerFg : p.accentIcon,
            foregroundColor:
                ThemeData.estimateBrightnessForColor(
                      danger ? p.dangerFg : p.accentIcon,
                    ) ==
                    Brightness.dark
                ? Colors.white
                : Colors.black,
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: busy ? null : onTap,
          child: Text(label),
        );
    return JadeGlassPageScaffold(
      title: widget.settings ? '云盘手势密码' : '私人云盘',
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: JadeGlassCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: JadeGlassIconBox(
                        icon: enabled
                            ? Icons.lock_rounded
                            : Icons.pattern_rounded,
                        background: p.emeraldTileBg,
                        color: p.accentIcon,
                        size: 54,
                        iconSize: 29,
                        radius: 18,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 20,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      hint,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.textSecondary, height: 1.5),
                    ),
                    const SizedBox(height: 16),
                    if (phase == _Phase.loading || busy)
                      LinearProgressIndicator(color: p.accentIcon),
                    if (phase == _Phase.failed)
                      action('重新检查', () {
                        setState(() => phase = _Phase.loading);
                        load();
                      }),
                    if (drawing)
                      IgnorePointer(
                        ignoring: busy,
                        child: _PatternPad(onDraw: drawn),
                      ),
                    if (phase == _Phase.password) ...[
                      TextField(
                        controller: password,
                        obscureText: obscure,
                        enableSuggestions: false,
                        autocorrect: false,
                        onSubmitted: (_) => verifyPassword(),
                        style: TextStyle(color: p.textPrimary),
                        decoration: InputDecoration(
                          labelText: '全信登录密码',
                          filled: true,
                          fillColor: p.softChipBg,
                          suffixIcon: IconButton(
                            tooltip: obscure ? '显示密码' : '隐藏密码',
                            onPressed: () => setState(() => obscure = !obscure),
                            icon: Icon(
                              obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      action(
                        disable ? '关闭手势密码' : '验证并保存',
                        verifyPassword,
                        danger: disable,
                      ),
                    ],
                    if (message.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          message,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.dangerFg),
                        ),
                      ),
                    if (phase == _Phase.settings) ...[
                      action(enabled ? '重置手势密码' : '开启手势密码', () => start()),
                      if (enabled)
                        TextButton(
                          onPressed: () => start(closing: true),
                          child: Text(
                            '关闭手势密码',
                            style: TextStyle(color: p.dangerFg),
                          ),
                        ),
                    ],
                    if (phase == _Phase.unlock ||
                        phase == _Phase.password ||
                        phase == _Phase.settings)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          remaining == 5
                              ? '手势或登录密码连续输错 5 次将自动退出全信'
                              : '还可尝试 $remaining 次，之后将退出全信',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: remaining < 5 ? p.dangerFg : p.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    if (phase == _Phase.unlock)
                      TextButton(
                        onPressed: busy ? null : () => start(),
                        child: const Text('忘记手势？使用登录密码重置'),
                      ),
                    if (phase == _Phase.password ||
                        phase == _Phase.confirm ||
                        phase == _Phase.draw)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () {
                                password.clear();
                                setState(() {
                                  pattern = message = '';
                                  phase = widget.settings
                                      ? _Phase.settings
                                      : _Phase.unlock;
                                });
                              },
                        child: const Text('取消'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PatternPad extends StatefulWidget {
  const _PatternPad({required this.onDraw});
  final ValueChanged<String> onDraw;
  @override
  State<_PatternPad> createState() => _PatternPadState();
}

Offset _point(int index, double side) =>
    Offset((index % 3 + .5) * side / 3, (index ~/ 3 + .5) * side / 3);

class _PatternPadState extends State<_PatternPad> {
  final points = <int>[];
  int? pointer;
  Offset? tip;

  void move(Offset pos, double side) {
    final start = tip ?? pos;
    final samples = max(1, ((pos - start).distance / (side / 20)).ceil());
    for (int n = 1; n <= samples; n++) {
      final sample = Offset.lerp(start, pos, n / samples)!;
      for (int i = 0; i < 9; i++) {
        if (points.contains(i) ||
            (sample - _point(i, side)).distance > side * .095) {
          continue;
        }
        if (points.isNotEmpty) {
          final prev = points.last;
          final mid = (prev + i) ~/ 2;
          if ((prev ~/ 3 + i ~/ 3).isEven &&
              (prev % 3 + i % 3).isEven &&
              !points.contains(mid)) {
            points.add(mid);
          }
        }
        points.add(i);
        HapticFeedback.selectionClick();
      }
    }
    setState(() => tip = pos);
  }

  void finish(bool submit) {
    final value = points.join();
    setState(() {
      points.clear();
      pointer = null;
      tip = null;
    });
    if (submit && value.isNotEmpty) widget.onDraw(value);
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(
            builder: (context, box) {
              final side = box.maxWidth;
              return Semantics(
                label: '九点手势区，按住并滑动连接至少四点',
                child: RawGestureDetector(
                  gestures: {
                    EagerGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                          EagerGestureRecognizer
                        >(EagerGestureRecognizer.new, (_) {}),
                  },
                  child: Listener(
                    key: const Key('drive_pattern_pad'),
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (e) {
                      if (pointer == null) {
                        pointer = e.pointer;
                        move(e.localPosition, side);
                      }
                    },
                    onPointerMove: (e) {
                      if (pointer == e.pointer) move(e.localPosition, side);
                    },
                    onPointerUp: (e) {
                      if (pointer == e.pointer) {
                        move(e.localPosition, side);
                        finish(true);
                      }
                    },
                    onPointerCancel: (e) {
                      if (pointer == e.pointer) finish(false);
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              p.emeraldTileBg,
                              p.softChipBg,
                              p.tealTileBg,
                            ],
                          ),
                        ),
                        child: CustomPaint(
                          painter: _PatternPainter(p, List.of(points), tip),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter(this.p, this.points, this.tip);
  final JadeGlassPalette p;
  final List<int> points;
  final Offset? tip;
  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width;
    final color = p.accentIcon;
    if (points.isNotEmpty) {
      final path = Path()
        ..addPolygon([
          for (final i in points) _point(i, side),
          if (tip != null) tip!,
        ], false);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(
        path,
        stroke
          ..strokeWidth = 12
          ..color = color.withValues(alpha: .16),
      );
      canvas.drawPath(
        path,
        stroke
          ..strokeWidth = 5
          ..color = color,
      );
    }
    for (int i = 0; i < 9; i++) {
      final center = _point(i, side);
      final selected = points.contains(i);
      final radius = side * (selected ? .077 : .063);
      final rect = Rect.fromCircle(center: center, radius: radius);
      final base = selected ? color : p.glassCardBg;
      canvas.drawCircle(
        center + const Offset(0, 2),
        radius + 1,
        Paint()
          ..color = p.glassShadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(base, Colors.white, .26)!,
              base,
              Color.lerp(base, color, .24)!,
            ],
          ).createShader(rect),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = selected ? color : p.softChipBorder,
      );
      canvas.drawCircle(
        center,
        radius * .38,
        Paint()..color = selected ? Colors.white : color,
      );
    }
  }

  @override
  bool shouldRepaint(_PatternPainter old) => true;
}
