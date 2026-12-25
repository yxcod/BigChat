import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../documents/document_source.dart';
import '../documents/preview.dart';
import '../../core/media/chat_file.dart';
import '../../shared/widgets/app_video_player.dart';
import '../../utils/gloabl.dart';
import '../privacy/application/privacy_settings_service.dart';
import 'lan_history.dart';
import 'lan_transfer.dart';

class LanPage extends StatefulWidget {
  const LanPage({super.key, required this.history, required this.title});
  final LanHistory history;
  final String title;
  @override
  State<LanPage> createState() => _LanPageState();
}

class _LanPageState extends State<LanPage> {
  LanTransfer? session;
  String status = '', address = '', code = '', error = '';
  double? progress;
  Completer<bool>? decision;
  bool receiving = false;
  final manual = TextEditingController();
  final watch = Stopwatch();

  @override
  void dispose() {
    cleared.cancel();
    cancel();
    manual.dispose();
    super.dispose();
  }

  void cancel() {
    session?.close();
    if (decision?.isCompleted == false) decision!.complete(false);
  }

  Future<bool> confirm(String pin, Offer f) async {
    if (!mounted) return false;
    decision = Completer<bool>();
    setState(() {
      code = pin;
      status =
          '${receiving ? '接收' : f.name} · ${formatFileSize(f.size)}${f.seconds == 0 ? '' : ' · ${f.seconds} 秒后销毁'}';
    });
    final yes = await decision!.future;
    if (mounted) {
      setState(() {
        code = '';
        status = '等待对方确认';
      });
    }
    return yes;
  }

  void update(int done, int size) {
    if (!mounted || (done < size && watch.elapsedMilliseconds < 120)) return;
    watch
      ..reset()
      ..start();
    setState(() {
      progress = done / size;
      status =
          '${receiving ? '接收中' : '发送中'}  ${formatFileSize(done)} / ${formatFileSize(size)}';
    });
  }

  Future<void> start(String type) async {
    if (session != null || invalid) return;
    final h = widget.history;
    final settings = PrivacySettingsService.instance.settings;
    final s = LanTransfer(
      h.owner,
      h.peer,
      seconds: settings.enabled ? settings.readDestroySeconds : 0,
    );
    receiving = type == 'receive';
    setState(() {
      watch
        ..reset()
        ..start();
      error = address = code = '';
      progress = null;
      session = s;
      status = receiving ? '正在准备接收' : '请选择要发送的内容';
    });
    Directory? stage;
    LanRecord? record;
    Future<LanRecord> save(File source, Offer offer, bool sent) async {
      if (!mounted || GlobalUtil().userName != h.owner || invalid) {
        throw const SocketException('cancelled');
      }
      final saved = await h.save(source, offer, sent);
      if (invalid || GlobalUtil().userName != h.owner) {
        await saved.remove();
        throw const SocketException('cancelled');
      }
      return saved;
    }

    try {
      if (receiving) {
        stage = await (await LanHistory.staging()).createTemp('direct-');
        final temp = File('${stage.path}/partial');
        await s.receive(
          temp,
          confirm,
          update,
          (a) {
            if (mounted) {
              setState(() {
                status = '等待好友发送';
                address = a;
              });
            }
          },
          (offer) async {
            record = await save(temp, offer, false);
          },
        );
      } else {
        XFile? pick;
        if (type == 'media') {
          pick = await ImagePicker().pickMedia();
        } else {
          final result = await FilePicker.pickFiles(withData: false);
          final f = result?.files.first;
          if (f?.path != null) pick = XFile(f!.path!, name: f.name);
        }
        if (pick == null || !mounted) return;
        final file = File(pick.path);
        final size = await file.length();
        if (size == 0 || size > limit) {
          error = '请选择非空且不超过 2 GB 的文件';
          return;
        }
        setState(() {
          status = '正在查找对方，请让好友选择「接收」';
        });
        final input = manual.text.trim();
        late (InternetAddress, int) endpoint;
        if (input.isEmpty) {
          endpoint = await s.discover();
        } else {
          final parts = input.split(':');
          final ip = InternetAddress.tryParse(parts.first);
          final port = int.tryParse(parts.last) ?? 0;
          if (parts.length != 2 ||
              ip == null ||
              !privateAddress(ip) ||
              port < 1 ||
              port > 65535) {
            error = '请输入对方显示的局域网地址和端口';
            return;
          }
          endpoint = (ip, port);
        }
        final offer = await s.send(file, pick.name, endpoint, confirm, update);
        record = await save(file, offer, true);
      }
    } catch (_) {
      error =
          '传输未完成。请确认双方在同一 Wi-Fi 下、已允许本地网络访问并开启接收。若使用 VPN，请检查局域网是否直连，或手动填写地址重试。';
    } finally {
      s.close();
      if (stage != null) {
        try {
          await stage.delete(recursive: true);
        } on FileSystemException {
          /* Cleaned. */
        }
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        if (record != null) {
          Navigator.pop(context, record);
        } else {
          setState(() {
            session = null;
            code = address = '';
            progress = null;
          });
        }
      }
    }
  }

  late final StreamSubscription<String> cleared;
  bool invalid = false;
  @override
  void initState() {
    super.initState();
    cleared = GlobalUtil().clearedConversations.listen((peer) {
      if (peer == widget.history.peer) {
        invalid = true;
        cancel();
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return Scaffold(
      appBar: AppBar(title: const Text('快速传输')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 30),
          children: [
            Center(
              child: CircleAvatar(
                radius: 38,
                backgroundColor: accent.withValues(alpha: .11),
                child: Icon(
                  Icons.wifi_tethering_rounded,
                  size: 42,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              '同一 Wi-Fi · 加密直传 · 仅存本机',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            if (session == null) ...[
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(
                    error,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              FilledButton.icon(
                onPressed: () => start('receive'),
                icon: const Icon(Icons.download_rounded),
                label: const Text('接收'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final media in [true, false])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: OutlinedButton.icon(
                          onPressed: () => start(media ? 'media' : 'file'),
                          icon: Icon(
                            media
                                ? Icons.photo_library_outlined
                                : Icons.folder_outlined,
                          ),
                          label: Text(media ? '照片 / 视频' : '文件'),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              const Text('接收方先点「接收」，发送方再选择文件。请保持页面打开，核对两台手机上的数字一致后再确认。'),
              if (PrivacySettingsService.instance.enabled)
                const Text('隐私模式下，传输完成即开始销毁倒计时。'),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('手动连接'),
                children: [
                  TextField(
                    controller: manual,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: '填写接收方地址后再选文件',
                      hintText: '192.168.1.10:51234',
                    ),
                  ),
                ],
              ),
            ] else ...[
              Text(
                status,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 16),
              if (code.isNotEmpty) ...[
                Text(
                  code,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: accent,
                    fontSize: 36,
                    letterSpacing: 5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Text('请与好友核对，数字不一致请取消', textAlign: TextAlign.center),
                const SizedBox(height: 15),
                FilledButton(
                  onPressed: () {
                    if (decision?.isCompleted == false) {
                      decision!.complete(true);
                    }
                  },
                  child: Text(receiving ? '一致，确认接收' : '一致，确认发送'),
                ),
              ] else ...[
                LinearProgressIndicator(value: progress),
                if (address.isNotEmpty && progress == null)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      '手动连接地址\n$address',
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消传输'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class LanBubble extends StatelessWidget {
  const LanBubble({super.key, required this.record, required this.onRemove});
  final LanRecord record;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ext = record.content.split('.').last.toLowerCase();
    final image = ['jpg', 'jpeg', 'png', 'heic', 'webp', 'gif'].contains(ext);
    final video = ['mp4', 'mov', 'm4v', 'webm'].contains(ext);
    final path = record.file.path;
    final theme = Theme.of(context);
    return Align(
      alignment: record.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 12),
        child: SizedBox(
          width: 264,
          child: ListTile(
            title: Text(
              record.content,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            leading: Icon(
              image
                  ? Icons.photo_outlined
                  : video
                  ? Icons.movie_outlined
                  : Icons.description_outlined,
              color: theme.colorScheme.primary,
            ),
            subtitle: Text(
              '局域网 · ${record.isMe ? '已发送' : '已接收'} · ${formatFileSize(record.size)}${record.expires == 0 ? '' : ' · 定时销毁'}',
              style: TextStyle(fontSize: 12, color: theme.colorScheme.primary),
            ),
            onLongPress: onRemove,
            onTap: () async {
              if (!await record.file.exists() || !context.mounted) return;
              if (image || video) {
                final navigator = Navigator.of(context);
                final route = MaterialPageRoute<void>(
                  builder: (_) => video
                      ? AppVideoPlayerPage(
                          source: path,
                          isLocal: true,
                          allowSave: record.expires == 0,
                        )
                      : Scaffold(
                          appBar: AppBar(),
                          body: Center(
                            child: InteractiveViewer(
                              child: Image.file(
                                record.file,
                                errorBuilder: (_, _, _) => const Text('图片无法预览'),
                              ),
                            ),
                          ),
                        ),
                );
                Timer? expiry;
                if (record.expires > 0) {
                  final duration = DateTime.fromMillisecondsSinceEpoch(
                    record.expires,
                  ).difference(DateTime.now());
                  if (duration <= Duration.zero) return;
                  expiry = Timer(duration, () {
                    if (navigator.mounted && route.isActive) {
                      navigator.removeRoute(route);
                    }
                  });
                }
                try {
                  await navigator.push(route);
                } finally {
                  expiry?.cancel();
                  if (image && record.expires > 0) {
                    await FileImage(record.file).evict();
                  }
                }
              } else {
                await previewDocument(
                  context,
                  DocumentSource(
                    name: record.content,
                    localPath: path,
                    expires: record.expires,
                    size: record.size,
                    account: GlobalUtil().userName ?? '',
                  ),
                );
              }
            },
          ),
        ),
      ),
    );
  }
}
