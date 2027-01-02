import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../features/calls/application/call_coordinator.dart';
import '../features/calls/data/rtc_token_repository.dart';
import '../features/calls/domain/call_signal.dart';
import '../features/calls/presentation/call_suite_backdrop.dart';
import '../features/star_shop/skin.dart';
import '../utils/agoraManager.dart';

class VideoCallPage extends StatefulWidget {
  const VideoCallPage({super.key});

  @override
  State<VideoCallPage> createState() => _VideoCallPageState();
}

class _VideoCallPageState extends State<VideoCallPage> {
  final AgoraManager _agora = AgoraManager();
  final CallCoordinator _coordinator = CallCoordinator.instance;
  final RtcTokenRepository _tokens = RtcTokenRepository();
  Timer? _durationTimer;
  bool _ending = false;

  AppCallSession? get _session => _coordinator.activeSession.value;

  @override
  void initState() {
    super.initState();
    _agora.addListener(_trackConnection);
    unawaited(_initializeCall());
  }

  void _trackConnection() {
    final session = _session;
    if (_ending ||
        session == null ||
        session.signal.channelName != _agora.channelName ||
        _agora.connectionState != AgoraCallConnectionState.joined) {
      return;
    }
    // Joining our own channel is not yet a two-party call. Audio-only
    // participants also appear in remoteUids, independently of camera state.
    if (session.signal.isGroup || _agora.remoteUids.isNotEmpty) {
      _coordinator.markConnected();
    }
  }

  Future<void> _initializeCall() async {
    final session = _session;
    if (session == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final statuses = await <Permission>[
      Permission.camera,
      Permission.microphone,
    ].request();
    if (statuses.values.any((status) => !status.isGranted)) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('需要允许摄像头和麦克风权限才能视频通话')));
      }
      await _endCall();
      return;
    }
    try {
      final credential = await _tokens.issue(session);
      await _agora.initialize(appId: credential.appId);
      await _agora.joinChannel(
        channelName: session.signal.channelName,
        token: credential.token,
        uid: credential.uid,
        onRenewToken: () => _renewToken(session),
      );
      if (!mounted || _ending) return;
      _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted ||
            _agora.connectionState != AgoraCallConnectionState.joined) {
          return;
        }
        setState(() {});
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('无法加入视频通话：$error')));
      }
      await _endCall();
    }
  }

  Future<void> _renewToken(AppCallSession session) async {
    final credential = await _tokens.issue(session);
    await _agora.renewToken(credential.token);
  }

  Future<void> _endCall() async {
    if (_ending) return;
    _ending = true;
    await _coordinator.hangup();
    await _agora.leaveAndRelease();
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _agora.removeListener(_trackConnection);
    _durationTimer?.cancel();
    if (!_ending && _session != null && _session!.phase != AppCallPhase.ended) {
      unawaited(_coordinator.hangup());
    }
    unawaited(_agora.leaveAndRelease());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spec = ShopSkin.of(context).spec;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: spec.darkBg,
        body: AnimatedBuilder(
          animation: _agora,
          builder: (context, _) {
            final session = _session;
            if (session == null) return const CallSuiteBackdrop();
            return Stack(
              fit: StackFit.expand,
              children: [
                const CallSuiteBackdrop(),
                _buildVideoArea(session, spec),
                _buildTopStatus(session, spec),
                _buildControls(spec),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildVideoArea(AppCallSession session, ShopSuiteSpec spec) {
    final engine = _agora.engine;
    if (engine == null) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
          decoration: BoxDecoration(
            color: spec.deep.withValues(alpha: 0.56),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: spec.highlight.withValues(alpha: 0.36),
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  color: spec.highlight,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '正在连接视频画面…',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }
    final remote = _agora.remoteUids.toList(growable: false);
    if (session.signal.isGroup) {
      final tiles = <Widget>[
        _localVideo(engine, spec),
        ...remote.map((uid) => _remoteVideo(engine, uid)),
      ];
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(10, 102, 10, 134),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: tiles.length <= 2 ? 1 : 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: tiles.length <= 2 ? 0.9 : 0.72,
        ),
        itemCount: tiles.length,
        itemBuilder: (_, index) => Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: spec.highlight.withValues(alpha: 0.38),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: tiles[index],
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (remote.isEmpty)
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
              decoration: BoxDecoration(
                color: spec.deep.withValues(alpha: 0.48),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: spec.highlight.withValues(alpha: 0.36),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: spec.highlight,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: spec.highlight.withValues(alpha: 0.7),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    '等待对方进入通话…',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          _remoteVideo(engine, remote.first),
        Positioned(
          right: 16,
          top: 104,
          width: 112,
          height: 158,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: spec.highlight.withValues(alpha: 0.58),
                width: 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: spec.accentLight.withValues(alpha: 0.30),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: _localVideo(engine, spec),
          ),
        ),
      ],
    );
  }

  Widget _localVideo(RtcEngine engine, ShopSuiteSpec spec) {
    if (!_agora.isLocalVideoEnabled) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              spec.deep.withValues(alpha: 0.92),
              spec.darkBg.withValues(alpha: 0.96),
            ],
          ),
        ),
        child: Center(
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: spec.highlight.withValues(alpha: 0.14),
              border: Border.all(
                color: spec.highlight.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.videocam_off_rounded,
              color: spec.highlight.withValues(alpha: 0.85),
              size: 28,
            ),
          ),
        ),
      );
    }
    return AgoraVideoView(
      controller: VideoViewController(
        rtcEngine: engine,
        canvas: const VideoCanvas(uid: 0),
      ),
    );
  }

  Widget _remoteVideo(RtcEngine engine, int uid) {
    return AgoraVideoView(
      controller: VideoViewController.remote(
        rtcEngine: engine,
        canvas: VideoCanvas(uid: uid),
        connection: RtcConnection(channelId: _session!.signal.channelName),
      ),
    );
  }

  Widget _buildTopStatus(AppCallSession session, ShopSuiteSpec spec) {
    final title = session.signal.isGroup
        ? (session.signal.groupName.isEmpty
              ? '群视频通话'
              : session.signal.groupName)
        : '视频通话';
    final connected =
        _agora.connectionState == AgoraCallConnectionState.joined &&
        session.connectedAt != null;
    final stateText = switch (_agora.connectionState) {
      AgoraCallConnectionState.initializing => '正在初始化…',
      AgoraCallConnectionState.joining => '正在连接…',
      AgoraCallConnectionState.joined =>
        session.connectedAt == null
            ? '等待对方加入…'
            : _formatDuration(
                Duration(
                  seconds: session.durationSecondsAt(
                    DateTime.now().millisecondsSinceEpoch,
                  ),
                ),
              ),
      AgoraCallConnectionState.failed => _agora.errorMessage,
      AgoraCallConnectionState.idle => '准备通话…',
    };
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              spec.deep.withValues(alpha: 0.62),
              Colors.transparent,
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    shadows: [
                      Shadow(
                        color: Color(0x66000000),
                        blurRadius: 10,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: spec.deep.withValues(alpha: 0.48),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: spec.highlight.withValues(alpha: 0.32),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (connected) ...[
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: spec.highlight,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          stateText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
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

  Widget _buildControls(ShopSuiteSpec spec) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              spec.darkBg.withValues(alpha: 0),
              spec.darkBg.withValues(alpha: 0.86),
            ],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: spec.deep.withValues(alpha: 0.44),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: spec.highlight.withValues(alpha: 0.30),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ControlButton(
                          icon: _agora.isLocalAudioEnabled
                              ? Icons.mic
                              : Icons.mic_off,
                          label: _agora.isLocalAudioEnabled ? '静音' : '取消静音',
                          active: !_agora.isLocalAudioEnabled,
                          spec: spec,
                          onTap: _agora.toggleLocalAudio,
                        ),
                      ),
                      Expanded(
                        child: _ControlButton(
                          icon: _agora.isLocalVideoEnabled
                              ? Icons.videocam
                              : Icons.videocam_off,
                          label: _agora.isLocalVideoEnabled ? '摄像头' : '开镜头',
                          active: !_agora.isLocalVideoEnabled,
                          spec: spec,
                          onTap: _agora.toggleLocalVideo,
                        ),
                      ),
                      Expanded(
                        child: _ControlButton(
                          icon: Icons.call_end,
                          label: '挂断',
                          destructive: true,
                          spec: spec,
                          onTap: _endCall,
                        ),
                      ),
                      Expanded(
                        child: _ControlButton(
                          icon: Icons.cameraswitch_rounded,
                          label: '翻转',
                          spec: spec,
                          onTap: _agora.switchCamera,
                        ),
                      ),
                      Expanded(
                        child: _ControlButton(
                          icon: _agora.speakerEnabled
                              ? Icons.volume_up
                              : Icons.hearing,
                          label: _agora.speakerEnabled ? '扬声器' : '听筒',
                          active: _agora.speakerEnabled,
                          spec: spec,
                          onTap: _agora.toggleSpeaker,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatDuration(Duration value) {
    final minutes = value.inMinutes.toString().padLeft(2, '0');
    final seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.label,
    required this.spec,
    required this.onTap,
    this.active = false,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final ShopSuiteSpec spec;
  final Future<void> Function() onTap;
  final bool active;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final List<Color>? gradient = destructive
        ? const [Color(0xFFF05252), Color(0xFFD92D20)]
        : active
        ? [spec.accentLight, spec.accentEndLight]
        : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkResponse(
          onTap: onTap,
          radius: 28,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: gradient == null
                  ? Colors.white.withValues(alpha: 0.16)
                  : null,
              gradient: gradient == null
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: gradient,
                    ),
              border: gradient == null
                  ? Border.all(
                      color: spec.highlight.withValues(alpha: 0.28),
                      width: 0.9,
                    )
                  : null,
              boxShadow: gradient == null
                  ? null
                  : [
                      BoxShadow(
                        color: gradient.first.withValues(alpha: 0.42),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Icon(icon, color: Colors.white, size: 23),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
