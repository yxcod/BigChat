import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

class GamesPage extends StatelessWidget {
  const GamesPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('游戏')),
    body: SafeArea(
      child: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.grid_on_rounded),
            title: const Text('五子棋'),
            subtitle: const Text('同机双人 · 自由五子棋'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const _GomokuPage()),
            ),
          ),
        ],
      ),
    ),
  );
}

class _GomokuPage extends StatefulWidget {
  const _GomokuPage();
  @override
  State<_GomokuPage> createState() => _GomokuState();
}

class _GomokuState extends State<_GomokuPage> {
  HttpServer? _server;
  WebViewController? _controller;
  bool _failed = false;
  static const _files = {
    'game.html': 'text/html; charset=utf-8',
    'game.js': 'application/javascript',
    'game.audio.worklet.js': 'application/javascript',
    'game.audio.position.worklet.js': 'application/javascript',
    'game.wasm': 'application/wasm',
    'game.pck': 'application/octet-stream',
  };

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _serve(HttpRequest req) async {
    final res = req.response;
    try {
      final name = req.uri.pathSegments.join('/');
      final type = _files[name];
      if (req.method != 'GET' || type == null) {
        res.statusCode = HttpStatus.notFound;
        return;
      }
      final packed = name == 'game.wasm';
      final data = await rootBundle.load(
        'assets/games/gomoku/$name${packed ? '.gz' : ''}',
      );
      res.headers.set('Content-Type', type);
      if (packed) res.headers.set('Content-Encoding', 'gzip');
      res.add(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } catch (_) {
      res.statusCode = HttpStatus.internalServerError;
    } finally {
      try {
        await res.close();
      } catch (_) {
        /* Page closed mid-load. */
      }
    }
  }

  Future<void> _open() async {
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      if (!mounted) {
        await server.close(force: true);
        return;
      }
      _server = server;
      server.listen(_serve);
      final url = Uri.parse('http://127.0.0.1:${server.port}/game.html');
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) => r.url == url.toString()
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (e) {
            if (mounted && e.isForMainFrame == true) {
              setState(() => _failed = true);
            }
          },
        ),
      );
      if (!mounted) return;
      await controller.loadRequest(url);
      if (mounted) setState(() => _controller = controller);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _server?.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('五子棋')),
    body: SafeArea(
      child: _failed
          ? const Center(child: Text('无法打开棋盘，请返回重试'))
          : _controller == null
          ? const Center(child: CircularProgressIndicator())
          : WebViewWidget(controller: _controller!),
    ),
  );
}
