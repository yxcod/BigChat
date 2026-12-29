import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../app/theme/app_theme_context.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../utils/gloabl.dart';
import '../star_shop/skin.dart';
import 'emerald_art.dart';
import 'points_api.dart';

Future<PointData?> composePoints(
  BuildContext context, {
  required String target,
  required String name,
  required bool group,
  String avatar = '',
  PointRequest api = requestPoints,
}) => Navigator.of(context).push<PointData>(
  MaterialPageRoute(builder: (_) => _Compose(target, name, group, avatar, api)),
);

class _Compose extends StatefulWidget {
  const _Compose(this.target, this.name, this.group, this.avatar, this.api);
  final String target, name, avatar;
  final bool group;
  final PointRequest api;
  @override
  State<_Compose> createState() => _ComposeState();
}

class _ComposeState extends State<_Compose>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this);
  bool? _reduce;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduce == reduced) return;
    _reduce = reduced;
    if (reduced) {
      _clock.value = sent ? 1 : 0;
    } else if (!sent) {
      // Three gentle cycles, then rest while the user edits.
      _clock.duration = const Duration(milliseconds: 9600);
      _clock.forward(from: 0);
    }
  }

  final amount = TextEditingController(),
      shares = TextEditingController(text: '1'),
      note = TextEditingController();
  bool equal = false, busy = false, uncertain = false;
  final amountFocus = FocusNode();
  final scroll = ScrollController();
  bool confirming = false, sent = false;
  bool get locked => busy || uncertain;
  String? error;
  bool balanceFailed = false;
  late final avatarUrl =
      UserAvatar.isDefault(widget.avatar) || GlobalUtil().token == null
      ? ''
      : GlobalUtil().getImageURL(widget.target, widget.avatar);
  final key = requestKey();
  int? balance;
  @override
  void initState() {
    super.initState();
    _balance();
  }

  Future<void> _balance() async {
    try {
      final r = await widget.api({'op': 'balance'});
      if (mounted) setState(() => balance = r['balance']);
    } catch (_) {
      if (mounted) setState(() => balanceFailed = true);
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    amountFocus.dispose();
    scroll.dispose();
    amount.dispose();
    shares.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (busy || confirming) return;
    FocusScope.of(context).unfocus();
    final n = int.tryParse(amount.text) ?? 0;
    final count = widget.group ? (int.tryParse(shares.text) ?? 0) : 1;
    String? hint;
    if (n < 1 || n > 1000000) {
      hint = '请输入整数，范围为 1 至 1,000,000 枚';
    } else if (count < 1 || count > 200 || count > n) {
      hint = '可发 1 到 200 份，每份至少 1 枚';
    } else if (equal && n % count != 0) {
      hint = '等额福袋的星贝总数需能被份数整除';
    }
    if (hint != null) {
      setState(() => error = hint);
      return;
    }
    if (!uncertain) {
      confirming = true;
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (ctx) => AppDialog(
          title: Text(widget.group ? '确认发出福袋？' : '确认赠送星贝？'),
          content: Text(
            '向 ${widget.name}（${widget.target}）发出 ${pointsText(n)} 枚星贝${widget.group ? '，共 $count 份' : ''}。发出后将立即扣减可用星贝。',
          ),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            AppModalAction(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认发出'),
            ),
          ],
        ),
      );
      confirming = false;
      if (ok != true || !mounted) return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final PointData message;
    try {
      final result = await widget.api({
        'op': 'send',
        'mode': widget.group ? (equal ? 'equal' : 'random') : 'direct',
        'amount': n,
        'shares': count,
        'target': widget.target,
        'note': note.text.trim(),
        'key': key,
      });
      message = PointData.from(result['message']);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          uncertain =
              uncertain || e is! PointsError || e.message.startsWith('服务暂');
          error = uncertain ? '结果尚未确认。可安全重试本次请求，或先查看星贝明细。' : e.toString();
        });
      }
      return;
    }
    if (!mounted) return;
    // Once acknowledged, animation or navigation must never trigger a retry.
    setState(() => sent = true);
    if (scroll.hasClients) scroll.jumpTo(0);
    final route = ModalRoute.of<PointData>(context)!;
    if (!MediaQuery.disableAnimationsOf(context)) {
      _clock.duration = const Duration(milliseconds: 920);
      try {
        await _clock.forward(from: 0).orCancel;
      } on TickerCanceled {
        // A change in motion preferences can complete the transition early.
      }
    }
    if (!mounted || !route.isActive) return;
    if (route.isCurrent) {
      Navigator.pop(context, message);
    } else {
      Navigator.of(context).removeRoute(route, message);
    }
  }

  Color get ink => JadeGlassPalette.of(context).textPrimary;
  Color get tint => JadeGlassPalette.of(context).softChipBg;
  Color get accent => JadeGlassPalette.of(context).accentIcon;
  Color get green {
    final skin = ShopSkin.of(context);
    return skin.suite != 0 ? skin.spec.accentLight : const Color(0xff0a865b);
  }
  bool get reduced => MediaQuery.disableAnimationsOf(context);

  void clearError([String? _]) {
    if (error != null && !locked) setState(() => error = null);
  }

  Widget choice(String title, bool selected, VoidCallback choose) {
    return Expanded(
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected ? green : tint,
          borderRadius: BorderRadius.circular(17),
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: locked
                ? null
                : () {
                    FocusScope.of(context).unfocus();
                    clearError();
                    choose();
                  },
            child: Container(
              alignment: Alignment.center,
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                title,
                style: TextStyle(
                  color: selected ? Colors.white : ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget groupOptions() {
    void adjust(int n) {
      FocusScope.of(context).unfocus();
      shares.text = n.clamp(1, 200).toString();
      clearError();
    }

    return Column(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(
              children: [
                choice('拼手气', !equal, () => setState(() => equal = false)),
                choice('等额', equal, () => setState(() => equal = true)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                '领取份数',
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(18),
              ),
              child: ValueListenableBuilder(
                valueListenable: shares,
                builder: (context, v, child) {
                  final count = int.tryParse(v.text) ?? 0;
                  return Row(
                    children: [
                      IconButton(
                        tooltip: '减少份数',
                        color: accent,
                        icon: const Icon(Icons.remove_rounded),
                        onPressed: locked || count <= 1
                            ? null
                            : () => adjust(count - 1),
                      ),
                      SizedBox(
                        width: 56,
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.4,
                          child: TextField(
                            controller: shares,
                            enabled: !locked,
                            textAlign: TextAlign.center,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            onChanged: clearError,
                            onTap: () => shares.selection = TextSelection(
                              baseOffset: 0,
                              extentOffset: shares.text.length,
                            ),
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            ),
                            decoration: const InputDecoration.collapsed(
                              hintText: '份',
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '增加份数',
                        color: accent,
                        icon: const Icon(Icons.add_rounded),
                        onPressed: locked || count >= 200
                            ? null
                            : () => adjust(count + 1),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget quantity() {
    final label = widget.group ? '星贝总数' : '赠送数量';
    return ListenableBuilder(
      listenable: Listenable.merge([amount, amountFocus]),
      builder: (context, child) {
        final n = int.tryParse(amount.text) ?? 0;
        final rolling = !amountFocus.hasFocus && amount.text.isNotEmpty;
        final style = TextStyle(
          color: ink,
          fontSize: 36,
          fontWeight: FontWeight.bold,
          height: 1.2,
        );
        final left = (balance ?? 0) - n;
        final unit = Text(
          '枚',
          style: TextStyle(
            color: ink,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              style: TextStyle(
                color: ink,
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 42),
                  Expanded(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Semantics(
                          label: label,
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.0,
                            child: TextField(
                              controller: amount,
                              focusNode: amountFocus,
                              enabled: !locked,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              textInputAction: TextInputAction.done,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(7),
                              ],
                              onChanged: clearError,
                              style: style.copyWith(
                                color: rolling ? Colors.transparent : ink,
                              ),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                hintText: '0',
                                hintStyle: style.copyWith(
                                  color: ink.withValues(alpha: .38),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ExcludeSemantics(
                              child: Opacity(
                                opacity: rolling ? 1 : 0,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    children: [
                                      _RollingPoints(n, style),
                                      const SizedBox(width: 6),
                                      unit,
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
                  SizedBox(width: 42, child: rolling ? null : unit),
                ],
              ),
            ),
            const SizedBox(height: 7),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  balanceFailed
                      ? '暂时无法读取余额，提交时将再次核对'
                      : '可用星贝  ${balance == null ? "—" : pointsText(balance!)}',
                  style: TextStyle(
                    color: context.appTextSecondary,
                    fontSize: 13,
                  ),
                ),
                if (balance != null && n > 0)
                  if (left < 0)
                    Text(
                      '可用星贝不足',
                      style: TextStyle(
                        color: context.appTheme.colorScheme.error,
                        fontSize: 13,
                      ),
                    )
                  else
                    Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        Text(
                          '预计剩余  ',
                          style: TextStyle(color: accent, fontSize: 13),
                        ),
                        _RollingPoints(
                          left,
                          TextStyle(
                            color: accent,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
              ],
            ),
            if (!widget.group) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  for (final preset in [18, 66, 88]) ...[
                    if (preset != 18) const SizedBox(width: 12),
                    choice(
                      '$preset',
                      n == preset,
                      () => amount.text = '$preset',
                    ),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget form() {
    return SingleChildScrollView(
      controller: scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              UserAvatar(
                imageUrl: avatarUrl,
                radius: 23,
                isGroup: widget.group,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${widget.group ? '发到' : '赠予'}  ${widget.name}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (widget.group) ...[groupOptions(), const SizedBox(height: 14)],
          quantity(),
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(16),
            ),
            child: TextField(
              controller: note,
              enabled: !locked,
              maxLength: 32,
              maxLines: 2,
              textInputAction: TextInputAction.done,
              onChanged: clearError,
              decoration: const InputDecoration(
                hintText: '留言（选填）',
                border: InputBorder.none,
                contentPadding: EdgeInsets.fromLTRB(14, 12, 14, 8),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.schedule_rounded, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.group
                      ? '群成员每人限领一次，发起人不参与。24 小时后未领取的部分自动退回。'
                      : '对方可领取或退回。24 小时内未领取，星贝自动退回。',
                  style: TextStyle(
                    color: context.appTextSecondary,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget footer() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error!,
                style: TextStyle(
                  color: context.appTheme.colorScheme.error,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        FilledButton(
          onPressed: busy ? null : send,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            backgroundColor: green,
            foregroundColor: Colors.white,
            disabledBackgroundColor: sent
                ? green
                : green.withValues(alpha: .66),
            disabledForegroundColor: Colors.white,
            textStyle: context.appTheme.textTheme.labelLarge?.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Text(
            sent
                ? '已发出'
                : busy
                ? '正在提交…'
                : uncertain
                ? '重试本次请求'
                : widget.group
                ? '发出福袋'
                : '赠送星贝',
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: palette.pageBg,
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.opaque,
          child: Stack(
            children: [
              Positioned.fill(child: JadeAmbientBackdrop(palette: palette)),
              SafeArea(
                bottom: false,
                child: LayoutBuilder(
                builder: (context, box) {
                  final available =
                      box.maxHeight - MediaQuery.paddingOf(context).bottom;
                  final normal =
                      (available + inset - (widget.group ? 614 : 548)).clamp(
                        84.0,
                        220.0,
                      );
                  // Follow the system keyboard instead of running a second resize animation.
                  final height = (normal - inset).clamp(
                    0.0,
                    (available - 260).clamp(0.0, 220.0),
                  );
                  final compact = available < 240;
                  return Column(
                    children: [
                      SizedBox(
                        height: compact && inset > 0 ? 0 : 52,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: palette.glassCardBg,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: palette.glassCardBorder,
                                      width: 1,
                                    ),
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
                                      customBorder: const CircleBorder(),
                                      onTap: () => Navigator.of(context).maybePop(),
                                      child: Icon(
                                        Icons.chevron_left_rounded,
                                        color: palette.textPrimary,
                                        size: 24,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 52,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    widget.group ? '发星贝福袋' : '赠送星贝',
                                    style: TextStyle(
                                      color: ink,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 17.5,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        height: height,
                        width: double.infinity,
                        child: EmeraldArt(
                          group: widget.group,
                          sent: sent,
                          clock: _clock,
                        ),
                      ),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: palette.glassCardBg,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(28),
                            ),
                            border: Border(
                              top: BorderSide(
                                color: palette.glassCardBorder,
                                width: 1.2,
                              ),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: palette.glassShadow,
                                blurRadius: 20,
                                offset: const Offset(0, -4),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Material(
                            color: Colors.transparent,
                            child: SafeArea(
                              top: false,
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 520,
                                  ),
                                  child: Column(
                                    children: [
                                      Expanded(child: form()),
                                      if (!compact || inset == 0) footer(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RollingPoints extends StatelessWidget {
  const _RollingPoints(this.amount, this.style);
  final int amount;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: amount.toDouble()),
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 280,
    ),
    curve: Curves.easeOutCubic,
    builder: (_, value, child) => Text(pointsText(value.round()), style: style),
  );
}
