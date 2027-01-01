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
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final dark = p.isDark;
    final accent = spec.accent(dark);
    final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;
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
            backgroundColor: danger ? p.dangerFg : accent,
            foregroundColor:
                ThemeData.estimateBrightnessForColor(
                      danger ? p.dangerFg : accent,
                    ) ==
                    Brightness.dark
                ? Colors.white
                : Colors.black,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          onPressed: busy ? null : onTap,
          child: Text(label),
        );
    return JadeGlassPageScaffold(
      title: widget.settings ? '云盘手势密码' : '私人云盘',
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: JadeGlassCard(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 62,
                        height: 62,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              accent.withValues(alpha: dark ? 0.34 : 0.18),
                              accentEnd.withValues(alpha: dark ? 0.22 : 0.10),
                            ],
                          ),
                          border: Border.all(
                            color: accent.withValues(alpha: dark ? 0.50 : 0.30),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(
                                alpha: dark ? 0.28 : 0.16,
                              ),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Icon(
                          enabled
                              ? Icons.lock_rounded
                              : Icons.pattern_rounded,
                          color: dark
                              ? Color.lerp(accent, Colors.white, 0.25)
                              : accent,
                          size: 30,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      hint,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13.5,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (phase == _Phase.loading || busy)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(color: accent),
                      ),
                    if (phase == _Phase.failed)
                      action('重新检查', () {
                        setState(() => phase = _Phase.loading);
                        load();
                      }),
                    if (drawing)
                      IgnorePointer(
                        ignoring: busy,
                        child: _PatternPad(
                          onDraw: drawn,
                          hasError: message.isNotEmpty,
                        ),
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
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: p.dangerFg.withValues(
                              alpha: dark ? 0.16 : 0.10,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            message,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.dangerFg,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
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
                            fontSize: 12.5,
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

class _PatternSpark {
  _PatternSpark({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.born,
    required this.life,
    required this.size,
    required this.angle,
    required this.spin,
    required this.seed,
  });

  final double x;
  final double y;
  final double vx;
  final double vy;
  final double born;
  final double life;
  final double size;
  final double angle;
  final double spin;
  final int seed;
}

class _PatternPad extends StatefulWidget {
  const _PatternPad({required this.onDraw, this.hasError = false});
  final ValueChanged<String> onDraw;
  final bool hasError;
  @override
  State<_PatternPad> createState() => _PatternPadState();
}

Offset _point(int index, double side) =>
    Offset((index % 3 + .5) * side / 3, (index ~/ 3 + .5) * side / 3);

class _PatternPadState extends State<_PatternPad>
    with SingleTickerProviderStateMixin {
  final points = <int>[];
  final Map<int, double> _hitTimes = {};
  final List<_PatternSpark> _sparks = [];
  final Random _rng = Random();
  late final AnimationController _ticker;
  int? pointer;
  Offset? tip;
  Offset? _lastTrailEmit;
  double _elapsed = 0;
  double _lastTickVal = 0;

  bool get _isFlutterTest => Platform.environment['FLUTTER_TEST'] == 'true';

  @override
  void initState() {
    super.initState();
    _ticker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..addListener(_onTick);
    AppEffectsController.instance.addListener(_syncTicker);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  void _syncTicker() {
    if (!mounted) return;
    final allow =
        !_isFlutterTest &&
        AppEffectsController.instance.enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (allow && !_ticker.isAnimating) {
      _ticker.repeat();
    } else if (!allow && _ticker.isAnimating) {
      _ticker.stop();
    }
  }

  void _onTick() {
    final v = _ticker.value;
    var delta = v - _lastTickVal;
    if (delta < 0) delta += 1.0;
    _lastTickVal = v;
    _elapsed += delta * 6.0;
    if (_sparks.isNotEmpty) {
      _sparks.removeWhere((s) => _elapsed - s.born > s.life);
    }
  }

  @override
  void dispose() {
    AppEffectsController.instance.removeListener(_syncTicker);
    _ticker.dispose();
    super.dispose();
  }

  void _spawnBurst(Offset center, double side, {int count = 8}) {
    if (_isFlutterTest || !AppEffectsController.instance.enabled) return;
    for (int k = 0; k < count; k++) {
      final a = (k / count) * pi * 2 + (_rng.nextDouble() - 0.5) * 0.45;
      final speed = side * (0.14 + _rng.nextDouble() * 0.16);
      _sparks.add(
        _PatternSpark(
          x: center.dx,
          y: center.dy,
          vx: cos(a) * speed,
          vy: sin(a) * speed,
          born: _elapsed,
          life: 0.48 + _rng.nextDouble() * 0.34,
          size: 3.4 + _rng.nextDouble() * 3.8,
          angle: _rng.nextDouble() * pi * 2,
          spin: (_rng.nextDouble() - 0.5) * 4.2,
          seed: _rng.nextInt(1000),
        ),
      );
    }
    if (_sparks.length > 64) {
      _sparks.removeRange(0, _sparks.length - 64);
    }
  }

  void _spawnTrail(Offset pos, double side) {
    if (_isFlutterTest || !AppEffectsController.instance.enabled) return;
    if (_lastTrailEmit != null && (pos - _lastTrailEmit!).distance < 15) return;
    _lastTrailEmit = pos;
    final a = _rng.nextDouble() * pi * 2;
    final speed = side * (0.04 + _rng.nextDouble() * 0.06);
    _sparks.add(
      _PatternSpark(
        x: pos.dx + (_rng.nextDouble() - 0.5) * 6,
        y: pos.dy + (_rng.nextDouble() - 0.5) * 6,
        vx: cos(a) * speed,
        vy: sin(a) * speed - 8,
        born: _elapsed,
        life: 0.38 + _rng.nextDouble() * 0.24,
        size: 2.6 + _rng.nextDouble() * 2.8,
        angle: _rng.nextDouble() * pi * 2,
        spin: (_rng.nextDouble() - 0.5) * 3.6,
        seed: _rng.nextInt(1000),
      ),
    );
    if (_sparks.length > 64) {
      _sparks.removeRange(0, _sparks.length - 64);
    }
  }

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
            _hitTimes[mid] = _elapsed;
            _spawnBurst(_point(mid, side), side, count: 6);
          }
        }
        points.add(i);
        _hitTimes[i] = _elapsed;
        _spawnBurst(_point(i, side), side, count: 9);
        HapticFeedback.selectionClick();
      }
    }
    if (points.isNotEmpty) {
      _spawnTrail(pos, side);
    }
    setState(() => tip = pos);
  }

  void finish(bool submit) {
    final value = points.join();
    setState(() {
      points.clear();
      _hitTimes.clear();
      pointer = null;
      tip = null;
      _lastTrailEmit = null;
    });
    if (submit && value.isNotEmpty) widget.onDraw(value);
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final dark = p.isDark;
    final accent = spec.accent(dark);
    final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;
    final padBg = _padBackdropColors(p, spec, dark);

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
                      borderRadius: BorderRadius.circular(26),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(26),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: padBg,
                          ),
                          border: Border.all(
                            color: accent.withValues(alpha: dark ? 0.34 : 0.22),
                            width: 1.15,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: accentEnd.withValues(
                                alpha: dark ? 0.16 : 0.10,
                              ),
                              blurRadius: 18,
                              spreadRadius: -4,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: AnimatedBuilder(
                          animation: _ticker,
                          builder: (_, _) => CustomPaint(
                            painter: _PatternPainter(
                              p: p,
                              spec: spec,
                              motif: spec.ambientMotif,
                              points: List.of(points),
                              tip: tip,
                              hitTimes: Map.of(_hitTimes),
                              sparks: List.of(_sparks),
                              elapsed: _isFlutterTest ? 0.45 : _elapsed,
                              hasError: widget.hasError,
                            ),
                          ),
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

  List<Color> _padBackdropColors(
    JadeGlassPalette p,
    ShopSuiteSpec spec,
    bool dark,
  ) {
    final accent = spec.accent(dark);
    final end = dark ? spec.accentEndDark : spec.accentEndLight;
    if (dark) {
      return [
        Color.alphaBlend(accent.withValues(alpha: 0.16), spec.darkBg),
        Color.alphaBlend(spec.deep.withValues(alpha: 0.38), spec.darkBg),
        Color.alphaBlend(end.withValues(alpha: 0.14), spec.darkBg),
      ];
    }
    return [
      Color.alphaBlend(accent.withValues(alpha: 0.10), Colors.white),
      Color.alphaBlend(spec.lightBg.withValues(alpha: 0.72), Colors.white),
      Color.alphaBlend(end.withValues(alpha: 0.11), Colors.white),
    ];
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter({
    required this.p,
    required this.spec,
    required this.motif,
    required this.points,
    required this.tip,
    required this.hitTimes,
    required this.sparks,
    required this.elapsed,
    required this.hasError,
  });

  final JadeGlassPalette p;
  final ShopSuiteSpec spec;
  final ShopAmbientMotif motif;
  final List<int> points;
  final Offset? tip;
  final Map<int, double> hitTimes;
  final List<_PatternSpark> sparks;
  final double elapsed;
  final bool hasError;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width;
    final dark = p.isDark;
    final accent = spec.accent(dark);
    final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;
    final highlight = spec.highlight;
    final primary = hasError && points.isEmpty ? p.dangerFg : accent;

    // Layer 1: Theme-tailored atmospheric backdrop texture.
    _paintThemeBackdrop(canvas, size, primary, accentEnd, highlight, dark);

    // Layer 2: Multi-layered glowing gesture beam & flowing energy pulses.
    if (points.isNotEmpty) {
      _paintGestureBeam(canvas, size, side, primary, accentEnd, highlight, dark);
    }

    // Layer 3: Expanding node-hit shockwaves & theme-specific particle bursts.
    _paintHitShockwaves(canvas, side, primary, accentEnd, highlight, dark);
    _paintSparks(canvas, primary, accentEnd, highlight, dark);

    // Layer 4: Sculpted multi-layer 9 nodes with theme emblems.
    _paintNodes(canvas, side, primary, accentEnd, highlight, dark);
  }

  void _paintThemeBackdrop(
    Canvas canvas,
    Size size,
    Color accent,
    Color accentEnd,
    Color highlight,
    bool dark,
  ) {
    final rect = Offset.zero & size;
    final side = size.width;
    final breathe = 0.5 + 0.5 * sin(elapsed * 1.4);

    // Soft central radial mist
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment(
            0.25 * cos(elapsed * 0.6),
            0.25 * sin(elapsed * 0.6),
          ),
          radius: 0.92,
          colors: [
            highlight.withValues(alpha: dark ? 0.14 : 0.16),
            accent.withValues(alpha: dark ? 0.06 : 0.05),
            accent.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );

    switch (motif) {
      case ShopAmbientMotif.quantumOrbit:
        // Holographic cyber micro-grid & glowing corner brackets
        final gridPaint = Paint()
          ..color = accent.withValues(alpha: dark ? 0.11 : 0.08)
          ..strokeWidth = 0.8;
        final step = side / 6;
        for (int k = 1; k < 6; k++) {
          canvas.drawLine(Offset(step * k, 12), Offset(step * k, side - 12), gridPaint);
          canvas.drawLine(Offset(12, step * k), Offset(side - 12, step * k), gridPaint);
        }
        final bracket = Paint()
          ..color = accent.withValues(alpha: dark ? 0.55 : 0.36)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.square;
        const m = 13.0;
        const len = 14.0;
        for (final (dx, dy) in [
          (1.0, 1.0),
          (-1.0, 1.0),
          (1.0, -1.0),
          (-1.0, -1.0),
        ]) {
          final cx = dx > 0 ? m : side - m;
          final cy = dy > 0 ? m : side - m;
          canvas.drawLine(Offset(cx, cy), Offset(cx + dx * len, cy), bracket);
          canvas.drawLine(Offset(cx, cy), Offset(cx, cy + dy * len), bracket);
        }
      case ShopAmbientMotif.cosmicStars:
        // Subtle twinkling constellation specks
        const starCoords = [
          Offset(0.14, 0.16),
          Offset(0.84, 0.14),
          Offset(0.50, 0.09),
          Offset(0.11, 0.52),
          Offset(0.89, 0.48),
          Offset(0.18, 0.86),
          Offset(0.82, 0.88),
          Offset(0.52, 0.92),
        ];
        for (int k = 0; k < starCoords.length; k++) {
          final twinkle = 0.35 + 0.65 * (0.5 + 0.5 * sin(elapsed * 2.4 + k * 1.3));
          final c = Offset(starCoords[k].dx * side, starCoords[k].dy * side);
          _drawStar4(
            canvas,
            c,
            3.2 + (k % 2) * 1.4,
            highlight.withValues(alpha: (dark ? 0.65 : 0.45) * twinkle),
          );
        }
      case ShopAmbientMotif.oceanBubbles:
        // Soft caustic wave bands
        final wavePaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = accent.withValues(alpha: dark ? 0.16 : 0.13);
        for (int w = 0; w < 2; w++) {
          final path = Path();
          final baseY = side * (0.34 + w * 0.34);
          for (double x = 0; x <= side; x += 12) {
            final y =
                baseY + sin(x / side * pi * 2.5 + elapsed * 1.6 + w * 1.8) * 7;
            if (x == 0) {
              path.moveTo(x, y);
            } else {
              path.lineTo(x, y);
            }
          }
          canvas.drawPath(path, wavePaint);
        }
      case ShopAmbientMotif.sakuraPetals:
        // Delicate floating background petal silhouettes
        for (int k = 0; k < 4; k++) {
          final px = side * (0.15 + k * 0.23) + sin(elapsed + k) * 6;
          final py = side * (0.14 + (k % 2) * 0.72) + cos(elapsed * 0.9 + k) * 5;
          _drawPetal(
            canvas,
            Offset(px, py),
            5.5,
            elapsed * 0.5 + k * 1.2,
            accent.withValues(alpha: dark ? 0.20 : 0.14),
          );
        }
      case ShopAmbientMotif.silverAurora:
        // Diagonal frosted aurora sheen band
        canvas.save();
        canvas.translate(side * 0.5, side * 0.5);
        canvas.rotate(-0.55);
        final bandRect = Rect.fromCenter(
          center: Offset(sin(elapsed * 0.7) * 18, 0),
          width: side * 1.4,
          height: side * 0.28,
        );
        canvas.drawRect(
          bandRect,
          Paint()
            ..shader = LinearGradient(
              colors: [
                highlight.withValues(alpha: 0),
                highlight.withValues(alpha: dark ? 0.13 : 0.18),
                highlight.withValues(alpha: 0),
              ],
            ).createShader(bandRect),
        );
        canvas.restore();
      case ShopAmbientMotif.summerForest:
        // Warm dappled sunlit bokeh orbs
        for (final (ox, oy, r) in [
          (0.18, 0.20, 22.0),
          (0.84, 0.26, 18.0),
          (0.78, 0.80, 26.0),
        ]) {
          canvas.drawCircle(
            Offset(side * ox, side * oy),
            r + breathe * 3,
            Paint()
              ..color = highlight.withValues(alpha: dark ? 0.08 : 0.12)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
          );
        }
      case ShopAmbientMotif.youthfulPrism:
        // Dreamy pastel corner sparkles
        for (final (ox, oy, k) in [
          (0.14, 0.14, 0),
          (0.86, 0.18, 1),
          (0.16, 0.86, 2),
          (0.85, 0.84, 3),
        ]) {
          final tw = 0.4 + 0.6 * (0.5 + 0.5 * sin(elapsed * 2.2 + k * 1.5));
          _drawStar4(
            canvas,
            Offset(side * ox, side * oy),
            4.6,
            (k.isEven ? accent : accentEnd).withValues(alpha: 0.42 * tw),
          );
        }
      case ShopAmbientMotif.none:
        // Subtle serene jade concentric ripple watermark
        canvas.drawCircle(
          Offset(side / 2, side / 2),
          side * (0.38 + breathe * 0.015),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0
            ..color = accent.withValues(alpha: dark ? 0.12 : 0.09),
        );
    }
  }

  void _paintGestureBeam(
    Canvas canvas,
    Size size,
    double side,
    Color accent,
    Color accentEnd,
    Color highlight,
    bool dark,
  ) {
    final pts = <Offset>[
      for (final i in points) _point(i, side),
      if (tip != null) tip!,
    ];
    if (pts.length < 2) return;

    final path = Path()..addPolygon(pts, false);
    final rect = Offset.zero & size;
    final beamColors = switch (motif) {
      ShopAmbientMotif.youthfulPrism => [
        accent,
        highlight,
        accentEnd,
        const Color(0xFF7DD3FC),
      ],
      ShopAmbientMotif.quantumOrbit => [
        const Color(0xFF22D3EE),
        accent,
        accentEnd,
      ],
      ShopAmbientMotif.cosmicStars => [
        accent,
        highlight,
        accentEnd,
      ],
      _ => [accent, accentEnd, highlight],
    };
    final beamShader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: beamColors,
    ).createShader(rect);

    // 1. Wide luminous outer halo
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = motif == ShopAmbientMotif.quantumOrbit ? 16 : 14
        ..color = accent.withValues(alpha: dark ? 0.30 : 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );

    // 2. Main gradient energy ribbon
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 5.4
        ..shader = beamShader,
    );

    // 3. Specular inner core
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2.0
        ..color = Colors.white.withValues(alpha: dark ? 0.85 : 0.72),
    );

    // 4. Flowing energy beads along each segment
    final pulseSpeed = motif == ShopAmbientMotif.quantumOrbit ? 2.2 : 1.35;
    for (int s = 0; s < pts.length - 1; s++) {
      final a = pts[s];
      final b = pts[s + 1];
      if ((b - a).distance < 12) continue;
      final t = (elapsed * pulseSpeed + s * 0.27) % 1.0;
      final bead = Offset.lerp(a, b, t)!;
      canvas.drawCircle(
        bead,
        motif == ShopAmbientMotif.quantumOrbit ? 4.2 : 3.6,
        Paint()
          ..color = highlight.withValues(alpha: 0.9)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawCircle(
        bead,
        1.8,
        Paint()..color = Colors.white,
      );
    }

    // 5. Glowing fingertip cursor while dragging
    if (tip != null) {
      canvas.drawCircle(
        tip!,
        11,
        Paint()
          ..color = accent.withValues(alpha: 0.24)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawCircle(
        tip!,
        4.2,
        Paint()..color = Colors.white.withValues(alpha: 0.92),
      );
    }
  }

  void _paintHitShockwaves(
    Canvas canvas,
    double side,
    Color accent,
    Color accentEnd,
    Color highlight,
    bool dark,
  ) {
    for (final entry in hitTimes.entries) {
      final age = elapsed - entry.value;
      if (age < 0 || age > 0.75) continue;
      final t = (age / 0.75).clamp(0.0, 1.0);
      final ease = Curves.easeOutCubic.transform(t);
      final fade = (1.0 - t).clamp(0.0, 1.0);
      final center = _point(entry.key, side);
      final r = side * (0.075 + ease * 0.105);

      if (motif == ShopAmbientMotif.quantumOrbit) {
        // Rotating holographic hexagon lock-on ring
        _drawHexagon(
          canvas,
          center,
          r,
          elapsed * 2.2 + entry.key,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0 * fade + 0.5
            ..color = accent.withValues(alpha: 0.75 * fade),
        );
      } else if (motif == ShopAmbientMotif.silverAurora) {
        // Rotating diamond crystal flare
        _drawDiamond(
          canvas,
          center,
          r * 0.95,
          elapsed * 1.4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8 * fade + 0.5
            ..color = highlight.withValues(alpha: 0.80 * fade),
        );
      } else {
        // Concentric glowing ripple wave
        canvas.drawCircle(
          center,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4 * fade + 0.6
            ..color = Color.lerp(accent, highlight, ease)!.withValues(
              alpha: 0.68 * fade,
            ),
        );
        if (motif == ShopAmbientMotif.none ||
            motif == ShopAmbientMotif.oceanBubbles) {
          canvas.drawCircle(
            center,
            r * 0.72,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2 * fade
              ..color = accentEnd.withValues(alpha: 0.45 * fade),
          );
        }
      }
    }
  }

  void _paintSparks(
    Canvas canvas,
    Color accent,
    Color accentEnd,
    Color highlight,
    bool dark,
  ) {
    for (final s in sparks) {
      final age = elapsed - s.born;
      if (age < 0 || age > s.life) continue;
      final t = (age / s.life).clamp(0.0, 1.0);
      final fade = (1.0 - t * t).clamp(0.0, 1.0);
      final drag = 1.0 - 0.35 * t;
      final pos = Offset(s.x + s.vx * age * drag, s.y + s.vy * age * drag);
      final rot = s.angle + s.spin * age;
      final sz = s.size * (0.65 + 0.55 * (1 - t));
      final tone = s.seed.isEven ? accent : accentEnd;

      switch (motif) {
        case ShopAmbientMotif.oceanBubbles:
          // Glossy rising bubble with crescent specular rim
          canvas.drawCircle(
            pos,
            sz,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..color = Color.lerp(tone, Colors.white, 0.45)!.withValues(
                alpha: 0.85 * fade,
              ),
          );
          canvas.drawCircle(
            pos + Offset(-sz * 0.32, -sz * 0.32),
            sz * 0.28,
            Paint()..color = Colors.white.withValues(alpha: 0.85 * fade),
          );
        case ShopAmbientMotif.cosmicStars:
          _drawStar4(
            canvas,
            pos,
            sz * 1.3,
            Color.lerp(highlight, Colors.white, 0.35)!.withValues(
              alpha: 0.92 * fade,
            ),
            rotation: rot,
          );
        case ShopAmbientMotif.sakuraPetals:
          _drawPetal(
            canvas,
            pos,
            sz * 1.35,
            rot,
            Color.lerp(tone, Colors.white, 0.28)!.withValues(
              alpha: 0.88 * fade,
            ),
          );
        case ShopAmbientMotif.quantumOrbit:
          _drawDiamond(
            canvas,
            pos,
            sz * 1.1,
            rot,
            Paint()
              ..color = Color.lerp(
                const Color(0xFF22D3EE),
                tone,
                0.4,
              )!.withValues(alpha: 0.9 * fade),
          );
        case ShopAmbientMotif.silverAurora:
          _drawStar4(
            canvas,
            pos,
            sz * 1.2,
            Color.lerp(highlight, Colors.white, 0.55)!.withValues(
              alpha: 0.9 * fade,
            ),
            rotation: rot,
          );
        case ShopAmbientMotif.summerForest:
          // Warm glowing firefly orb
          canvas.drawCircle(
            pos,
            sz * 1.45,
            Paint()
              ..color = highlight.withValues(alpha: 0.42 * fade)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
          );
          canvas.drawCircle(
            pos,
            sz * 0.55,
            Paint()..color = Colors.white.withValues(alpha: 0.95 * fade),
          );
        case ShopAmbientMotif.youthfulPrism:
          if (s.seed % 3 == 0) {
            _drawButterfly(
              canvas,
              pos,
              sz * 1.3,
              rot * 0.4,
              Color.lerp(tone, highlight, 0.35)!.withValues(alpha: 0.9 * fade),
            );
          } else {
            _drawStar4(
              canvas,
              pos,
              sz * 1.15,
              Color.lerp(tone, Colors.white, 0.3)!.withValues(
                alpha: 0.88 * fade,
              ),
              rotation: rot,
            );
          }
        case ShopAmbientMotif.none:
          // Translucent jade dewdrop spark
          canvas.drawCircle(
            pos,
            sz * 0.85,
            Paint()
              ..color = Color.lerp(accent, highlight, 0.4)!.withValues(
                alpha: 0.78 * fade,
              ),
          );
          canvas.drawCircle(
            pos + Offset(-sz * 0.25, -sz * 0.25),
            sz * 0.26,
            Paint()..color = Colors.white.withValues(alpha: 0.85 * fade),
          );
      }
    }
  }

  void _paintNodes(
    Canvas canvas,
    double side,
    Color accent,
    Color accentEnd,
    Color highlight,
    bool dark,
  ) {
    final breathe = 0.5 + 0.5 * sin(elapsed * 2.1);
    for (int i = 0; i < 9; i++) {
      final center = _point(i, side);
      final selected = points.contains(i);
      final hitAge = hitTimes.containsKey(i) ? (elapsed - hitTimes[i]!) : 9.0;
      final pop = selected && hitAge >= 0 && hitAge < 0.26
          ? 1.0 + sin((hitAge / 0.26) * pi) * 0.14
          : 1.0;
      final radius = side * (selected ? 0.080 : 0.064) * pop;
      final rect = Rect.fromCircle(center: center, radius: radius);

      // 1. Ambient glow halo on selected nodes
      if (selected) {
        canvas.drawCircle(
          center,
          radius * (1.32 + breathe * 0.08),
          Paint()
            ..color = accent.withValues(alpha: dark ? 0.30 : 0.20)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
        );
      }

      // 2. Soft drop shadow
      canvas.drawCircle(
        center + const Offset(0, 2.5),
        radius + 1,
        Paint()
          ..color = p.glassShadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );

      // 3. Sculpted dome body
      final base = selected ? accent : p.glassCardBg;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: selected
                ? [
                    Color.lerp(accent, Colors.white, 0.28)!,
                    accent,
                    accentEnd,
                  ]
                : [
                    Color.lerp(base, Colors.white, dark ? 0.14 : 0.45)!,
                    base,
                    Color.lerp(base, accent, dark ? 0.20 : 0.14)!,
                  ],
          ).createShader(rect),
      );

      // 4. Top-left glass specular crescent (use alpha-0 white to avoid Impeller dark fringe)
      canvas.drawCircle(
        center + Offset(-radius * 0.26, -radius * 0.26),
        radius * 0.44,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(
                alpha: selected ? 0.42 : (dark ? 0.18 : 0.55),
              ),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(
            Rect.fromCircle(
              center: center + Offset(-radius * 0.26, -radius * 0.26),
              radius: radius * 0.44,
            ),
          ),
      );

      // 5. Crisp outer rim (theme-tailored ring on selected)
      if (selected && motif == ShopAmbientMotif.quantumOrbit) {
        _drawHexagon(
          canvas,
          center,
          radius * 1.12,
          elapsed * 1.5 + i,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = highlight.withValues(alpha: 0.9),
        );
      } else {
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = selected ? 1.8 : 1.35
            ..color = selected
                ? Color.lerp(accent, Colors.white, 0.35)!
                : accent.withValues(alpha: dark ? 0.30 : 0.22),
        );
      }

      // 6. Theme-styled inner gem / core
      final coreColor = selected ? Colors.white : accent;
      final coreR = radius * (selected ? 0.42 : 0.36);
      if (selected &&
          (motif == ShopAmbientMotif.cosmicStars ||
              motif == ShopAmbientMotif.youthfulPrism)) {
        _drawStar4(canvas, center, coreR * 1.25, coreColor);
      } else if (selected && motif == ShopAmbientMotif.silverAurora) {
        _drawDiamond(
          canvas,
          center,
          coreR * 1.1,
          0,
          Paint()..color = coreColor,
        );
      } else if (selected && motif == ShopAmbientMotif.quantumOrbit) {
        _drawHexagon(
          canvas,
          center,
          coreR,
          0,
          Paint()..color = coreColor,
        );
      } else {
        canvas.drawCircle(center, coreR, Paint()..color = coreColor);
      }
    }
  }

  void _drawStar4(
    Canvas canvas,
    Offset c,
    double r,
    Color color, {
    double rotation = 0,
  }) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    if (rotation != 0) canvas.rotate(rotation);
    final inner = r * 0.30;
    final path = Path()
      ..moveTo(0, -r)
      ..quadraticBezierTo(inner * 0.4, -inner * 0.4, r, 0)
      ..quadraticBezierTo(inner * 0.4, inner * 0.4, 0, r)
      ..quadraticBezierTo(-inner * 0.4, inner * 0.4, -r, 0)
      ..quadraticBezierTo(-inner * 0.4, -inner * 0.4, 0, -r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  void _drawPetal(
    Canvas canvas,
    Offset c,
    double r,
    double rotation,
    Color color,
  ) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rotation);
    final path = Path()
      ..moveTo(0, -r)
      ..cubicTo(r * 0.72, -r * 0.45, r * 0.65, r * 0.55, 0, r)
      ..cubicTo(-r * 0.65, r * 0.55, -r * 0.72, -r * 0.45, 0, -r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  void _drawButterfly(
    Canvas canvas,
    Offset c,
    double r,
    double rotation,
    Color color,
  ) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rotation);
    final paint = Paint()..color = color;
    final leftWing = Path()
      ..moveTo(0, 0)
      ..cubicTo(-r * 1.1, -r * 0.9, -r * 1.15, r * 0.2, 0, r * 0.15)
      ..cubicTo(-r * 0.85, r * 0.35, -r * 0.7, r * 0.95, 0, r * 0.35)
      ..close();
    final rightWing = Path()
      ..moveTo(0, 0)
      ..cubicTo(r * 1.1, -r * 0.9, r * 1.15, r * 0.2, 0, r * 0.15)
      ..cubicTo(r * 0.85, r * 0.35, r * 0.7, r * 0.95, 0, r * 0.35)
      ..close();
    canvas.drawPath(leftWing, paint);
    canvas.drawPath(rightWing, paint);
    canvas.restore();
  }

  void _drawHexagon(
    Canvas canvas,
    Offset c,
    double r,
    double rotation,
    Paint paint,
  ) {
    final path = Path();
    for (int k = 0; k < 6; k++) {
      final a = rotation + k * pi / 3;
      final pt = Offset(c.dx + cos(a) * r, c.dy + sin(a) * r);
      if (k == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  void _drawDiamond(
    Canvas canvas,
    Offset c,
    double r,
    double rotation,
    Paint paint,
  ) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    if (rotation != 0) canvas.rotate(rotation);
    final path = Path()
      ..moveTo(0, -r)
      ..lineTo(r * 0.76, 0)
      ..lineTo(0, r)
      ..lineTo(-r * 0.76, 0)
      ..close();
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PatternPainter old) => true;
}
