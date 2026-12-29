import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../shared/widgets/app_modal.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/config/app_config.dart';
import 'release.dart';

class AndroidUpdates {
  static bool get enabled =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      appFlavor == 'official';
  static Future<List<AndroidRelease>>? _request;
  static bool _showing = false;
  static final available = ValueNotifier<AndroidRelease?>(null);

  static Future<List<AndroidRelease>> _fetch() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    final deadline = Timer(
      const Duration(seconds: 12),
      () => client.close(force: true),
    );
    try {
      final req = await client.getUrl(
        Uri.parse('${AppConfig.website}/version'),
      );
      req.followRedirects = false;
      final res = await req.close();
      if (res.statusCode != 200) throw const FormatException();
      final bytes = <int>[];
      await for (final chunk in res) {
        if (bytes.length + chunk.length > 262144) throw const FormatException();
        bytes.addAll(chunk);
      }
      return parseHistory(jsonDecode(utf8.decode(bytes)));
    } finally {
      deadline.cancel();
      client.close(force: true);
    }
  }

  static Future<void> check(
    BuildContext context, {
    bool history = false,
    bool Function()? automatic,
  }) async {
    if (!enabled || _showing) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    void notify(String message) {
      if (automatic == null && context.mounted) {
        messenger?.showSnackBar(SnackBar(content: Text(message)));
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      const key = 'official_update_check_ms';
      final age = now - (prefs.getInt(key) ?? 0);
      if (automatic != null &&
          age >= 0 &&
          age < const Duration(hours: 12).inMilliseconds) {
        return;
      }
      final info = await PackageInfo.fromPlatform();
      if (info.packageName != 'com.yxcod.bigchat') return;
      final current = int.parse(info.buildNumber);
      if (automatic != null) await prefs.setInt(key, now);
      final releases = await (_request ??= _fetch()
          .timeout(const Duration(seconds: 12))
          .whenComplete(() => _request = null));
      final latest = releases.first;
      available.value = latest.newerThan(current) ? latest : null;
      if (!context.mounted || _showing || automatic?.call() == false) return;
      if (!history && available.value == null) {
        notify('当前已是最新版本');
        return;
      }
      _showing = true;
      try {
        if (history) {
          await showAppSheet<void>(
            useRootNavigator: true,
            context: context,
            builder: (ctx) => AppSheet(
              title: const Text('版本记录'),
              list: SliverList.separated(
                itemCount: releases.length,
                separatorBuilder: (_, _) => const Divider(height: 28),
                itemBuilder: (_, index) {
                  final r = releases[index];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${r.version} (${r.code})${current == r.code ? " · 当前版本" : ""}',
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                      Text(r.date, style: Theme.of(ctx).textTheme.bodySmall),
                      const SizedBox(height: 8),
                      for (final line in r.changes) _ChangeLine(line),
                    ],
                  );
                },
              ),
              actions: [
                AppModalAction(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('关闭'),
                ),
              ],
            ),
          );
        } else {
          await showAppSheet<void>(
            useRootNavigator: true,
            context: context,
            builder: (_) => _Upgrade(
              latest,
              latest.requiredFor(current),
              latest.patchFor(current),
            ),
          );
        }
      } finally {
        _showing = false;
      }
    } catch (_) {
      notify('暂时无法获取版本信息，请稍后重试');
    }
  }
}

class _Upgrade extends StatefulWidget {
  final AndroidRelease release;
  final bool urgent;
  final Map<String, Object>? patch;
  const _Upgrade(this.release, this.urgent, this.patch);
  @override
  State<_Upgrade> createState() => _UpgradeState();
}

class _UpgradeState extends State<_Upgrade> {
  static const channel = MethodChannel('com.yxcod.bigchat/update');
  Timer? timer;
  bool busy = false, running = false, ready = false;
  int received = 0;
  String hint = '', stage = '';
  Map<String, Object>? patch;
  int get total => (patch?['bytes'] as int?) ?? r.size;
  AndroidRelease get r => widget.release;
  Map<String, Object> get args => {
    ...?patch,
    'code': r.code,
    'size': r.size,
    'sha': r.sha256,
  };
  @override
  void initState() {
    super.initState();
    busy = true;
    _probe();
  }

  Future<void> _probe() async {
    try {
      if (widget.patch != null &&
          await channel.invokeMethod<bool>('probe', {
                ...args,
                ...widget.patch!,
              }) ==
              true) {
        patch = widget.patch;
      }
    } on PlatformException {
      patch = null;
    }
    if (mounted) await _refresh();
    if (mounted) setState(() => busy = false);
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    timer?.cancel();
    try {
      final status = (await channel.invokeMapMethod<String, dynamic>(
        'status',
        args,
      ))!;
      if (!mounted) return;
      setState(() {
        received = status['received'];
        running = status['running'];
        ready = status['ready'];
        stage = status['stage'];
        if (status['full'] == true || ready) patch = null;
        hint = status['error'];
        if (status['full'] == true && !running && !ready && hint.isEmpty) {
          hint = '已切换到完整包，请确认流量后下载';
        }
      });
      if (running) timer = Timer(const Duration(seconds: 1), _refresh);
    } catch (_) {
      if (mounted) setState(() => hint = '无法获取更新状态');
    }
  }

  Future<void> _action() async {
    setState(() {
      busy = true;
      hint = '';
    });
    try {
      if (ready) {
        final ok = await channel.invokeMethod<bool>('install', args);
        if (mounted && ok != true) setState(() => hint = '允许全信安装应用后，请返回再次点击安装');
      } else {
        await channel.invokeMethod<void>(running ? 'pause' : 'start', args);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        if (mounted) await _refresh();
      }
    } on PlatformException catch (e) {
      if (mounted) await _refresh();
      if (mounted) setState(() => hint = e.message ?? '请稍后重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String mb(int n) => (n / 1000000).toStringAsFixed(2);
  @override
  Widget build(BuildContext context) {
    final progress = (received / total).clamp(0.0, 1.0);
    return AppSheet(
      title: Text('全信 ${r.version}'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${r.date}  ·  完整安装包 ${mb(r.size)} MB',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (patch != null)
            Text(
              '增量更新 ${mb(total)} MB · 节省 ${((1 - total / r.size) * 100).toStringAsFixed(1)}% 流量',
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
          if (widget.urgent) const Text('当前版本已停止支持，建议立即更新。'),
          const SizedBox(height: 16),
          for (final line in r.changes) _ChangeLine(line),
          if (running || received > 0) ...[
            const SizedBox(height: 18),
            LinearProgressIndicator(
              value: running && stage != '正在下载更新包' ? null : progress,
            ),
            const SizedBox(height: 8),
            Text(
              ready
                  ? '准备安装'
                  : running && stage != '正在下载更新包'
                  ? stage
                  : '${running ? '正在下载更新包 ' : ''}${mb(received)} / ${mb(total)} MB · ${(progress * 100).floor()}%',
            ),
          ],
          if (hint.isNotEmpty) Text(hint),
        ],
      ),
      actions: [
        AppModalAction(
          onPressed: () => Navigator.pop(context),
          child: Text(running ? '后台下载' : '稍后再说'),
        ),
        if (!busy && (running || received > 0))
          AppModalAction(
            destructive: true,
            onPressed: () async {
              await channel.invokeMethod<void>('cancel', args);
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('取消更新'),
          ),
        AppModalAction(
          onPressed: busy ? null : _action,
          child: Text(
            busy
                ? '请稍候'
                : ready
                ? '安装更新'
                : running
                ? '暂停'
                : received > 0
                ? '继续下载'
                : '下载更新',
          ),
        ),
      ],
    );
  }
}

class _ChangeLine extends StatelessWidget {
  const _ChangeLine(this.line);
  final String line;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('•  '),
        Expanded(
          child: Text(line, style: const TextStyle(fontSize: 15, height: 1.55)),
        ),
      ],
    ),
  );
}
