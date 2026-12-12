import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../utils/gloabl.dart';
import '../privacy/application/privacy_settings_service.dart';
import 'game_history.dart';
import 'game_icon.dart';
import 'game_room.dart';

const _gold = Color(0xffffda92);
const _paper = Color(0xfffff6dc);
const _muted = Color(0xffb6c6c6);

Future<void> showGameHistory(BuildContext context, BuiltInGame game) async {
  if (!game.supportsHistory) return;
  final owner = GlobalUtil().userName ?? '';
  await showDialog<void>(
    context: context,
    barrierColor: const Color(0xb0060b15),
    builder: (_) => _HistoryDialog(game, owner),
  );
}

class _HistoryDialog extends StatefulWidget {
  const _HistoryDialog(this.game, this.owner);
  final BuiltInGame game;
  final String owner;

  @override
  State<_HistoryDialog> createState() => _HistoryDialogState();
}

class _HistoryDialogState extends State<_HistoryDialog> {
  final history = GameHistory.instance;
  MatchMode? filter;
  bool get arena => widget.game.id == 'arena';
  Color get background =>
      arena ? const Color(0xff111d34) : const Color(0xff122e27);

  HistorySyncStatus get _syncStatus =>
      history.status(widget.owner, widget.game);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  void _sync() => unawaited(history.sync(widget.owner, widget.game));

  Future<void> _clear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: background,
        title: const Text('清空对战记录？', style: TextStyle(color: _paper)),
        content: Text(
          '将清空当前账号下《${widget.game.name}》的所有本机记录，同步时也会删除云端对应记录。此操作无法撤销，不影响对手的战绩。',
          style: const TextStyle(color: _muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消', style: TextStyle(color: _paper)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清空', style: TextStyle(color: Color(0xffffa293))),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !mounted ||
        widget.owner != GlobalUtil().userName) {
      return;
    }
    final saved = await history.clear(widget.owner, widget.game);
    if (!mounted) return;
    if (saved) {
      setState(() => filter = null);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('清空失败，请重试')));
    }
  }

  String _summary(List<GameRecord> rows) {
    final local = filter == MatchMode.local;
    final counted = rows.where((r) => (r.mode == MatchMode.local) == local);
    int count(MatchOutcome result) =>
        counted.where((r) => r.outcome == result).length;
    final first = widget.game.id == 'gomoku' ? '黑' : '红';
    final second = widget.game.id == 'gomoku' ? '白' : '黑';
    final extras = rows.length - counted.length;
    final interrupted = count(MatchOutcome.interrupted);
    return [
      '共 ${rows.length} 场',
      '${local ? first : ""}${count(MatchOutcome.win)} 胜',
      '${local ? second : ""}${count(MatchOutcome.loss)} ${local ? "胜" : "负"}',
      '${count(MatchOutcome.draw)} 平',
      if (interrupted > 0) '$interrupted 中断',
      if (extras > 0) '$extras 同机',
    ].join('   ');
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    backgroundColor: background,
    elevation: 0,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
      side: const BorderSide(color: Color(0x779fc1ae)),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760, maxHeight: 680),
      child: ListenableBuilder(
        listenable: history,
        builder: (_, _) {
          final all = widget.owner == GlobalUtil().userName
              ? history.read(widget.owner, widget.game)
              : const <GameRecord>[];
          final rows = all
              .where((r) => filter == null || r.mode == filter)
              .toList();
          return Column(
            children: [_header(all.isNotEmpty), _filters(), _results(rows)],
          );
        },
      ),
    ),
  );

  Widget _header(bool canClear) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 4, 4),
    child: Row(
      children: [
        GameIcon(widget.game, size: 32),
        const SizedBox(width: 10),
        const Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '对战记录',
              style: TextStyle(
                color: _paper,
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
          ),
        ),
        _syncButton(),
        if (canClear)
          IconButton(
            tooltip: '清空对战记录',
            onPressed: _clear,
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: _muted,
              size: 21,
            ),
          ),
        IconButton(
          tooltip: '关闭',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded, color: _paper),
        ),
      ],
    ),
  );

  Widget _syncButton() {
    final (label, icon, hint) = switch (_syncStatus) {
      HistorySyncStatus.pending => ('待同步', Icons.cloud_outlined, '同步战绩'),
      HistorySyncStatus.syncing => ('同步中', Icons.sync_rounded, '正在同步战绩'),
      HistorySyncStatus.synced => ('已同步', Icons.cloud_done_outlined, '刷新云端战绩'),
      HistorySyncStatus.failed => (
        '重试同步',
        Icons.cloud_off_outlined,
        '同步失败，点击重试',
      ),
    };
    final color = _syncStatus == HistorySyncStatus.failed
        ? _gold
        : _syncStatus == HistorySyncStatus.synced
        ? const Color(0xff83e8bc)
        : _muted;
    return Tooltip(
      message: hint,
      child: TextButton(
        onPressed: _syncStatus == HistorySyncStatus.syncing ? null : _sync,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          foregroundColor: color,
          disabledForegroundColor: color,
        ),
        child: SizedBox(
          width: 68,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                Icon(icon, size: 16),
                const SizedBox(width: 4),
                Text(label, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _filters() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: Row(
      children: [
        for (final mode in <MatchMode?>[
          null,
          MatchMode.online,
          MatchMode.solo,
          if (!arena) MatchMode.local,
        ])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: TextButton(
                onPressed: () => setState(() => filter = mode),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(0, 38),
                  foregroundColor: mode == filter ? background : _muted,
                  backgroundColor: mode == filter
                      ? _gold
                      : Colors.white.withValues(alpha: .055),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: FittedBox(
                  child: Text(
                    mode?.label ?? '全部',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _results(List<GameRecord> rows) => Expanded(
    child: ListView.builder(
      key: ValueKey(filter),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      itemCount: rows.length + 2,
      itemBuilder: (_, i) {
        if (i == 0) {
          if (rows.isEmpty) {
            final syncing = _syncStatus == HistorySyncStatus.syncing;
            final failed = _syncStatus == HistorySyncStatus.failed;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Column(
                children: [
                  const Icon(Icons.history_rounded, size: 44, color: _gold),
                  const SizedBox(height: 10),
                  Text(
                    syncing
                        ? '正在同步战绩'
                        : failed
                        ? '暂时无法同步战绩'
                        : '暂无${filter?.label ?? ""}对战记录',
                    style: const TextStyle(color: _paper, fontSize: 17),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    syncing
                        ? '正在获取云端记录'
                        : failed
                        ? '请在联网后点击上方的“重试同步”'
                        : '完成一场《${widget.game.name}》后可在这里查看',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _muted),
                  ),
                ],
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _summary(rows),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _gold,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          );
        }
        if (i > rows.length) {
          return Padding(
            padding: const EdgeInsets.all(6),
            child: Text(
              PrivacySettingsService.instance.enabled
                  ? '隐私模式下不保存新战绩'
                  : '仅保留最近 ${GameHistory.limit} 场 · 已同步的记录可换机恢复',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          );
        }
        return _MatchTile(widget.game, rows[i - 1]);
      },
    ),
  );
}

class _MatchTile extends StatelessWidget {
  const _MatchTile(this.game, this.record);
  final BuiltInGame game;
  final GameRecord record;
  static final _date = DateFormat('yyyy.MM.dd  HH:mm:ss');

  @override
  Widget build(BuildContext context) {
    final local = record.mode == MatchMode.local;
    final accent = local
        ? _gold
        : switch (record.outcome) {
            MatchOutcome.win => const Color(0xff83e8bc),
            MatchOutcome.loss => const Color(0xffffa595),
            MatchOutcome.draw => _gold,
            MatchOutcome.interrupted => _muted,
          };
    final meta = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              record.verdict,
              style: TextStyle(
                color: accent,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 8),
            if (!local)
              Text(
                '${record.mode.label} · ',
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
            Expanded(
              child: Text(
                record.opponent,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _paper,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          _date.format(record.endedAt),
          style: const TextStyle(
            color: _muted,
            fontSize: 12,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    final matchup = Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Expanded(child: _side(record.mine, first: true, local: local)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                record.score.isEmpty ? 'VS' : record.score,
                style: const TextStyle(
                  color: _gold,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
            Expanded(child: _side(record.rival, first: false, local: local)),
          ],
        ),
        if (record.detail.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              record.detail,
              style: const TextStyle(color: _muted, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: game.landscape ? 7 : 11,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: .21)),
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: .10),
            Colors.white.withValues(alpha: .045),
          ],
        ),
      ),
      child: LayoutBuilder(
        builder: (_, box) => box.maxWidth >= 478
            ? Row(
                children: [
                  Expanded(flex: 4, child: meta),
                  const SizedBox(width: 12),
                  Expanded(flex: 5, child: matchup),
                ],
              )
            : Column(
                children: [
                  meta,
                  const Divider(height: 18, color: Colors.white12),
                  matchup,
                ],
              ),
      ),
    );
  }

  Widget _side(String role, {required bool first, required bool local}) {
    final icon = switch (game.id) {
      'arena' => _portrait(role),
      'xiangqi' => XiangqiToken(
        size: 30,
        label: role == '红方' ? '帥' : '將',
        red: role == '红方',
      ),
      _ => Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white30),
          gradient: RadialGradient(
            center: const Alignment(-.35, -.45),
            radius: .95,
            colors: role == '黑方'
                ? const [Color(0xff53626e), Color(0xff090e17)]
                : const [_paper, Color(0xffb5b6ac)],
          ),
        ),
      ),
    };
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        textDirection: first ? TextDirection.ltr : TextDirection.rtl,
        children: [
          icon,
          const SizedBox(width: 6),
          Column(
            children: [
              if (!local)
                Text(
                  first ? '我方' : '对方',
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
              Text(
                role,
                style: const TextStyle(
                  color: _paper,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _portrait(String hero) {
    final fighter = ArenaFighter.values
        .where((f) => f.title == hero)
        .firstOrNull;
    if (fighter == null) return const Icon(Icons.person, color: _muted);
    // Same first-frame crop as the arena HUD, without loading full-size sprites.
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox.square(
        dimension: 40,
        child: ColoredBox(
          color: Colors.black26,
          child: OverflowBox(
            alignment: const Alignment(-.864, -1),
            minWidth: 340,
            maxWidth: 340,
            minHeight: 0,
            maxHeight: double.infinity,
            child: Image.asset(
              'assets/games/arena/${fighter.name}.webp',
              cacheWidth: 640,
            ),
          ),
        ),
      ),
    );
  }
}
