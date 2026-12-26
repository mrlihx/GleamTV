import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:video_player/video_player.dart';
import 'package:volume_controller/volume_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app_scope.dart';
import '../data/app_state.dart';
import '../data/epg.dart';
import '../data/models.dart';
import '../data/stream_resolver.dart';
import 'channel_style.dart';
import 'orientation_controller.dart';
import 'program_guide.dart';
import 'theme.dart';
import 'widgets.dart';

// 仅用于本地截图 / 验证时延长控制条停留时间；发布包使用默认的 4 秒。
const int _autoHideSeconds = int.fromEnvironment(
  'GLEAMTV_CONTROLS_SECONDS',
  defaultValue: int.fromEnvironment(
    'LIUGUANG_CONTROLS_SECONDS',
    defaultValue: 4,
  ),
);

const int _maxAutoRetries = 3;

enum _SystemGestureKind { none, brightness, volume }

/// 播放页路由（应用内跳转与深链路由共用同一转场）。
/// 转场完全交给主题：Android 走系统预测返回共享元素动画，iOS 走系统 Cupertino
/// 整屏滑动（支持边缘返回手势），其余桌面平台走轻量单层轻推。
class _PlayerRoute extends MaterialPageRoute<void> {
  _PlayerRoute({super.settings, required Channel channel})
    : super(builder: (_) => PlayerPage(channel: channel));

  @override
  Duration get transitionDuration => const Duration(milliseconds: 240);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 200);
}

Route<void> playerRoute(Channel channel, {RouteSettings? settings}) {
  return _PlayerRoute(settings: settings, channel: channel);
}

Future<void> openPlayer(BuildContext context, Channel channel) {
  return Navigator.of(context).push(playerRoute(channel));
}

final Map<LogicalKeyboardKey, String> _digitKeys = {
  LogicalKeyboardKey.digit0: '0',
  LogicalKeyboardKey.digit1: '1',
  LogicalKeyboardKey.digit2: '2',
  LogicalKeyboardKey.digit3: '3',
  LogicalKeyboardKey.digit4: '4',
  LogicalKeyboardKey.digit5: '5',
  LogicalKeyboardKey.digit6: '6',
  LogicalKeyboardKey.digit7: '7',
  LogicalKeyboardKey.digit8: '8',
  LogicalKeyboardKey.digit9: '9',
  LogicalKeyboardKey.numpad0: '0',
  LogicalKeyboardKey.numpad1: '1',
  LogicalKeyboardKey.numpad2: '2',
  LogicalKeyboardKey.numpad3: '3',
  LogicalKeyboardKey.numpad4: '4',
  LogicalKeyboardKey.numpad5: '5',
  LogicalKeyboardKey.numpad6: '6',
  LogicalKeyboardKey.numpad7: '7',
  LogicalKeyboardKey.numpad8: '8',
  LogicalKeyboardKey.numpad9: '9',
};

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required this.channel});

  final Channel channel;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  late final StreamResolver _resolver;
  ResolvedStream? _activeStream;
  final FocusNode _rootFocus = FocusNode(debugLabel: 'player-root');
  final FocusNode _channelFocus = FocusNode(debugLabel: 'player-channel');
  final FocusNode _favoriteFocus = FocusNode(debugLabel: 'player-favorite');
  final FocusNode _epgFocus = FocusNode(debugLabel: 'player-epg');
  final FocusNode _retryFocus = FocusNode(debugLabel: 'player-retry');
  FocusNode? _lockFocus;
  final FocusNode _epgCloseFocus = FocusNode(debugLabel: 'player-epg-close');
  final ProgramGuideController _epgController = ProgramGuideController();
  late final AnimationController _epgAnimController;
  late final AnimationController _drawerAnimController;
  late final CurvedAnimation _epgCurved;
  late final CurvedAnimation _drawerCurved;
  FocusNode? _lastTvFocus;

  late Channel _channel;
  VideoPlayerController? _controller;
  int _requestSerial = 0;
  bool _loading = true;
  String? _error;
  String? _errorDetail;
  bool _playing = false;
  bool _controlsVisible = true;
  bool _drawerOpen = false;
  bool _allowPop = false;
  int _autoRetryCount = 0;
  bool _pausedByLifecycle = false;
  String _digitBuffer = '';
  bool _showErrorDetails = false;
  bool _playerModeInitialized = false;
  bool _largeScreen = false;
  DeviceOrientation _returnOrientation = DeviceOrientation.portraitUp;
  bool _exiting = false;
  bool _orientationRestoreQueued = false;
  bool _fullscreen = false;
  bool _isTvLayout = false;
  bool _pendingPortrait = false;
  int _portraitTab = 0;
  bool _epgOpen = false;
  EpgPlaybackRequest? _replayRequest;
  bool _locked = false;
  bool _muted = false;
  double _volume = 1.0;
  double _volumeBeforeMute = 1.0;
  double _brightness = 0.5;
  bool _brightnessChanged = false;
  _SystemGestureKind _gestureKind = _SystemGestureKind.none;
  _SystemGestureKind _pendingGestureKind = _SystemGestureKind.none;
  double _dragStartX = 0;
  double _dragStartY = 0;
  double _dragStartValue = 0.5;
  bool _dragGestureActive = false;

  int? get _replayStart => _replayRequest?.start;
  String get _replayModeLabel =>
      _replayRequest?.isProgram == true ? '回看中' : '时移中';

  Timer? _hideTimer;
  Timer? _digitTimer;
  Timer? _retryTimer;
  Timer? _gestureHintTimer;

  @override
  void initState() {
    super.initState();
    _channel = widget.channel;
    _resolver = StreamResolver();
    _epgAnimController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 240),
          reverseDuration: const Duration(milliseconds: 190),
        )..addStatusListener((status) {
          if (status == AnimationStatus.dismissed && mounted && !_epgOpen) {
            setState(() {});
          }
        });
    _drawerAnimController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 240),
          reverseDuration: const Duration(milliseconds: 190),
        )..addStatusListener((status) {
          if (status == AnimationStatus.dismissed && mounted && !_drawerOpen) {
            setState(() {});
          }
        });
    _epgCurved = CurvedAnimation(
      parent: _epgAnimController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _drawerCurved = CurvedAnimation(
      parent: _drawerAnimController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    WidgetsBinding.instance.addObserver(this);
    // 早于焦点遍历处理遥控器按键：HardwareKeyboard 的返回值不会阻止默认方向键遍历，
    // 导致底部按钮默认落到“节目单”。早级处理器可明确接管方向键并阻止遍历。
    FocusManager.instance.addEarlyKeyEventHandler(_onEarlyKey);
    // 记住电视端底部控制条上次聚焦的按钮。
    for (final node in [_channelFocus, _epgFocus, _favoriteFocus]) {
      node.addListener(() {
        if (node.hasFocus) _lastTvFocus = node;
      });
    }
    VolumeController.instance.showSystemUI = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_initSystemValues());
        unawaited(_load(_channel));
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_playerModeInitialized) return;
    _playerModeInitialized = true;
    final size = MediaQuery.sizeOf(context);
    _isTvLayout = AppStateScope.read(context).isTvDevice;
    _largeScreen = AppOrientation.isLargeScreen(size) || _isTvLayout;
    _returnOrientation =
        MediaQuery.orientationOf(context) == Orientation.landscape
        ? DeviceOrientation.landscapeLeft
        : DeviceOrientation.portraitUp;
    // 手机 / 平板默认竖屏进入，电视盒子直接全屏（电视家式入口）。
    _fullscreen = _isTvLayout;
    // 电视端没有锁定入口，不创建锁定按钮的焦点节点。
    if (!_isTvLayout) _lockFocus = FocusNode(debugLabel: 'player-lock');
    unawaited(_enterPlayerMode());
  }

  @override
  void dispose() {
    _requestSerial++;
    _hideTimer?.cancel();
    _digitTimer?.cancel();
    _retryTimer?.cancel();
    _gestureHintTimer?.cancel();
    _epgCurved.dispose();
    _drawerCurved.dispose();
    _epgAnimController.dispose();
    _drawerAnimController.dispose();
    FocusManager.instance.removeEarlyKeyEventHandler(_onEarlyKey);
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerUpdate);
      unawaited(controller.dispose());
    }
    _dropActiveStream();
    _resolver.close();
    // 路由退场动画完成后才会 dispose：此时恢复系统栏与方向，
    // 不会打断页面切换动画。
    unawaited(_restoreOrientation());
    unawaited(_disableWakelock());
    if (_brightnessChanged) unawaited(_resetBrightness());
    _rootFocus.dispose();
    _channelFocus.dispose();
    _favoriteFocus.dispose();
    _epgFocus.dispose();
    _retryFocus.dispose();
    _lockFocus?.dispose();
    _epgCloseFocus.dispose();
    super.dispose();
  }

  Future<void> _enterPlayerMode() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {
      // 平台不支持时忽略，播放本身不受影响。
    }
    try {
      if (_fullscreen) {
        await AppOrientation.enterPlayer();
      } else {
        await AppOrientation.applyBase(largeScreen: false);
      }
    } catch (_) {}
  }

  Future<void> _disableWakelock() async {
    try {
      await WakelockPlus.disable();
    } catch (_) {
      // 测试环境可能没有 Wakelock 插件。
    }
  }

  Future<void> _initSystemValues() async {
    try {
      final brightness = await ScreenBrightness.instance.application;
      if (mounted && brightness.isFinite) {
        setState(() => _brightness = brightness.clamp(0.02, 1.0).toDouble());
      }
    } catch (_) {}
    // 电视端音量完全跟随系统，不读取也不改写系统音量。
    if (_isTvLayout) return;
    try {
      final volume = await VolumeController.instance.getVolume();
      if (mounted && volume.isFinite) {
        setState(() {
          _volume = volume.clamp(0.0, 1.0).toDouble();
          _muted = _volume <= 0.005;
        });
        if (_volume > 0.005) _volumeBeforeMute = _volume;
      }
    } catch (_) {}
  }

  Future<void> _writeBrightness(double value) async {
    try {
      await ScreenBrightness.instance.setApplicationScreenBrightness(value);
    } catch (_) {}
  }

  Future<void> _resetBrightness() async {
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } catch (_) {}
  }

  Future<void> _writeVolume(double value) async {
    if (_isTvLayout) return;
    try {
      await VolumeController.instance.setVolume(value);
    } catch (_) {}
  }

  void _applyBrightness(double value) {
    final next = value.clamp(0.02, 1.0).toDouble();
    setState(() {
      _brightness = next;
      _brightnessChanged = true;
    });
    unawaited(_writeBrightness(next));
  }

  void _applyVolume(double value) {
    if (_isTvLayout) return;
    final next = value.clamp(0.0, 1.0).toDouble();
    setState(() {
      _volume = next;
      _muted = next <= 0.005;
    });
    if (next > 0.005) _volumeBeforeMute = next;
    unawaited(_writeVolume(next));
  }

  void _toggleMute() {
    final shouldMute = !_muted && _volume > 0.005;
    if (shouldMute) {
      _volumeBeforeMute = _volume.clamp(0.08, 1.0).toDouble();
      _applyVolume(0);
    } else {
      _applyVolume(_volumeBeforeMute.clamp(0.08, 1.0).toDouble());
    }
    _bumpHideTimer();
  }

  void _toggleLock() {
    _hideTimer?.cancel();
    _digitTimer?.cancel();
    _gestureHintTimer?.cancel();
    final locking = !_locked;
    _resetOverlaysInstantly();
    setState(() {
      _locked = locking;
      _controlsVisible = !locking;
      _drawerOpen = false;
      _digitBuffer = '';
      _gestureKind = _SystemGestureKind.none;
      _pendingGestureKind = _SystemGestureKind.none;
      _dragGestureActive = false;
    });
    if (locking) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _lockFocus?.requestFocus();
      });
    } else {
      _showControls();
    }
  }

  void _onVerticalDragStart(DragStartDetails details) {
    if (_locked || _drawerOpen || _loading || _error != null) return;
    _hideTimer?.cancel();
    _gestureHintTimer?.cancel();
    final width = MediaQuery.sizeOf(context).width;
    final kind = details.localPosition.dx < width / 2
        ? _SystemGestureKind.brightness
        : _SystemGestureKind.volume;
    if (kind == _SystemGestureKind.volume && _isTvLayout) return;
    // 先记录待触发手势，只有确认是纵向滑动且超过阈值后才显示 HUD 并生效；
    // 点击抖动和横向滑动都不应调节亮度 / 音量。
    _pendingGestureKind = kind;
    _dragGestureActive = false;
    _gestureKind = _SystemGestureKind.none;
    _dragStartX = details.localPosition.dx;
    _dragStartY = details.localPosition.dy;
    _dragStartValue = kind == _SystemGestureKind.brightness
        ? _brightness
        : _volume;
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_pendingGestureKind == _SystemGestureKind.none) return;
    final dx = details.localPosition.dx - _dragStartX;
    final dy = details.localPosition.dy - _dragStartY;
    if (!_dragGestureActive) {
      if (dx.abs() > 14 && dx.abs() >= dy.abs()) {
        _cancelVerticalGesture();
        return;
      }
      if (dy.abs() < 12 || dy.abs() < dx.abs() * 1.2) return;
      _dragGestureActive = true;
      _gestureKind = _pendingGestureKind;
      _dragStartY = details.localPosition.dy;
    }
    if (dx.abs() > 18 &&
        dx.abs() > (details.localPosition.dy - _dragStartY).abs()) {
      _cancelVerticalGesture();
      return;
    }
    final screenHeight = MediaQuery.sizeOf(context).height;
    final change =
        (_dragStartY - details.localPosition.dy) / (screenHeight * 0.62);
    final value = (_dragStartValue + change).clamp(0.0, 1.0).toDouble();
    if (_gestureKind == _SystemGestureKind.brightness) {
      _applyBrightness(value);
    } else {
      _applyVolume(value);
    }
  }

  void _cancelVerticalGesture() {
    _pendingGestureKind = _SystemGestureKind.none;
    _dragGestureActive = false;
    _gestureKind = _SystemGestureKind.none;
    _gestureHintTimer?.cancel();
  }

  void _onVerticalDragEnd([DragEndDetails? _]) {
    _pendingGestureKind = _SystemGestureKind.none;
    _dragGestureActive = false;
    if (_gestureKind == _SystemGestureKind.none) return;
    _gestureHintTimer?.cancel();
    _gestureHintTimer = Timer(const Duration(milliseconds: 750), () {
      if (mounted) {
        setState(() => _gestureKind = _SystemGestureKind.none);
      }
    });
    if (_fullscreen && _controlsVisible) _bumpHideTimer();
  }

  Future<void> _restoreOrientation() async {
    if (_orientationRestoreQueued) return;
    _orientationRestoreQueued = true;
    try {
      if (_isTvLayout) {
        await AppOrientation.restoreTv();
      } else {
        await AppOrientation.exitPlayer(
          largeScreen: _largeScreen,
          returnOrientation: _returnOrientation,
        );
      }
    } catch (_) {
      // 平台不支持方向控制时忽略，不影响返回。
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      final controller = _controller;
      if (!_pausedByLifecycle &&
          controller != null &&
          controller.value.isPlaying) {
        _pausedByLifecycle = true;
        _hideTimer?.cancel();
        unawaited(controller.pause());
      }
      return;
    }
    if (state == AppLifecycleState.resumed && _pausedByLifecycle) {
      _pausedByLifecycle = false;
      if (mounted) unawaited(_load(_channel));
    }
  }

  Future<void> _load(
    Channel channel, {
    bool automaticRetry = false,
    EpgPlaybackRequest? replayRequest,
    bool resetReplay = false,
  }) async {
    if (!mounted) return;
    if (!automaticRetry) _autoRetryCount = 0;
    final targetReplay = resetReplay ? null : (replayRequest ?? _replayRequest);
    final serial = ++_requestSerial;
    _hideTimer?.cancel();
    _digitTimer?.cancel();
    _retryTimer?.cancel();
    _dropActiveStream();
    final previous = _controller;
    _controller = null;
    if (previous != null) {
      previous.removeListener(_onControllerUpdate);
      unawaited(previous.dispose());
    }

    _resetOverlaysInstantly();
    setState(() {
      _channel = channel;
      _replayRequest = targetReplay;
      _loading = true;
      _error = null;
      _errorDetail = null;
      _playing = false;
      _controlsVisible = !_locked;
      _drawerOpen = false;
      _digitBuffer = '';
      _showErrorDetails = false;
    });
    _focusRootAfterFrame();

    try {
      final stream = await _resolver.resolve(
        channel,
        playbackTime: targetReplay?.start,
        endTime: targetReplay?.end,
      );
      if (!mounted || serial != _requestSerial) {
        final dispose = stream.dispose;
        if (dispose != null) unawaited(dispose());
        return;
      }
      _activeStream = stream;

      final controller = VideoPlayerController.networkUrl(
        Uri.parse(stream.url),
        httpHeaders: stream.headers,
        videoPlayerOptions: VideoPlayerOptions(
          allowBackgroundPlayback: false,
          mixWithOthers: true,
        ),
      );
      if (!mounted || serial != _requestSerial) {
        unawaited(controller.dispose());
        return;
      }
      _controller = controller;
      controller.addListener(_onControllerUpdate);
      await controller.initialize();
      if (!mounted || serial != _requestSerial) {
        controller.removeListener(_onControllerUpdate);
        if (identical(_controller, controller)) _controller = null;
        unawaited(controller.dispose());
        return;
      }
      await controller.play();
      if (!mounted || serial != _requestSerial) return;

      _autoRetryCount = 0;
      _retryTimer?.cancel();
      AppStateScope.read(context).recordRecent(channel.id);
      setState(() {
        _loading = false;
        _error = null;
        _errorDetail = null;
        _playing = true;
        _controlsVisible = !_locked;
      });
      _scheduleHide();
      _focusPlayAfterFrame();
    } catch (error) {
      if (!mounted || serial != _requestSerial) return;
      _handleFailure(
        error is StreamException ? error.message : '播放失败，请检查网络后重试',
        error is StreamException ? error.details : error.toString(),
      );
    }
  }

  void _onControllerUpdate() {
    if (!mounted) return;
    final controller = _controller;
    if (controller == null) return;
    final value = controller.value;

    if (value.hasError && !_loading && _error == null) {
      _handleFailure('播放中断了，可能是线路暂时不稳定', value.errorDescription);
      return;
    }

    if (!_loading &&
        _error == null &&
        value.isInitialized &&
        _playing != value.isPlaying) {
      setState(() => _playing = value.isPlaying);
      if (_playing) {
        _scheduleHide();
      } else {
        _hideTimer?.cancel();
      }
    }
  }

  /// 播放失败的统一入口：前三次隐式自动重新取流，全部失败后才展示错误面板。
  void _handleFailure(String message, String? detail) {
    if (!mounted) return;
    _hideTimer?.cancel();
    _digitTimer?.cancel();
    _retryTimer?.cancel();
    _dropActiveStream();
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerUpdate);
      unawaited(controller.dispose());
    }

    if (_autoRetryCount < _maxAutoRetries) {
      _autoRetryCount++;
      final delay = Duration(milliseconds: 650 * _autoRetryCount);
      _resetOverlaysInstantly();
      setState(() {
        _loading = true;
        _error = null;
        _errorDetail = null;
        _playing = false;
        _controlsVisible = !_locked;
        _drawerOpen = false;
        _showErrorDetails = false;
      });
      _focusRootAfterFrame();
      _retryTimer = Timer(delay, () {
        if (mounted && _loading && _error == null) {
          unawaited(_load(_channel, automaticRetry: true));
        }
      });
      return;
    }

    _showError(message, detail);
  }

  void _showError(String message, String? detail) {
    if (!mounted) return;
    _hideTimer?.cancel();
    _retryTimer?.cancel();
    _dropActiveStream();
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerUpdate);
      unawaited(controller.dispose());
    }
    _resetOverlaysInstantly();
    setState(() {
      _loading = false;
      _error = message;
      _errorDetail = detail;
      _playing = false;
      _locked = false;
      _controlsVisible = true;
      _drawerOpen = false;
      _showErrorDetails = false;
    });
    _focusRetryAfterFrame();
  }

  void _dropActiveStream() {
    final stream = _activeStream;
    _activeStream = null;
    final dispose = stream?.dispose;
    if (dispose != null) unawaited(dispose());
  }

  void _retry() {
    if (_loading) return;
    _autoRetryCount = 0;
    unawaited(_load(_channel));
  }

  void _switchTo(Channel channel) {
    if (channel.id == _channel.id &&
        !_loading &&
        _error == null &&
        _replayStart == null) {
      return;
    }
    _autoRetryCount = 0;
    if (_drawerOpen) _closeDrawer();
    if (_epgOpen) _closeEpg();
    unawaited(_load(channel, resetReplay: true));
  }

  void _startReplay(EpgPlaybackRequest request) {
    if (_replayRequest != null &&
        _replayRequest!.start == request.start &&
        _replayRequest!.end == request.end &&
        _replayRequest!.isProgram == request.isProgram) {
      return;
    }
    _hideTimer?.cancel();
    _digitTimer?.cancel();
    _resetOverlaysInstantly();
    setState(() {
      _epgOpen = false;
      _drawerOpen = false;
      _controlsVisible = !_locked;
    });
    unawaited(_load(_channel, replayRequest: request));
  }

  /// 播放重载、方向切换、退出等场景需要立即收起抽屉，不保留残留的入场动画。
  void _resetOverlaysInstantly() {
    for (final controller in [_epgAnimController, _drawerAnimController]) {
      // 正在播放收起动画时不要打断（例如点频道后平滑收起抽屉再加载）。
      if (controller.status == AnimationStatus.reverse) continue;
      controller.stop();
      controller.value = 0;
    }
  }

  void _backToLive() {
    if (_replayStart == null) return;
    unawaited(_load(_channel, resetReplay: true));
  }

  String _replayTimeLabel(int seconds) {
    final dt = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    final now = DateTime.now();
    final hm =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    if (DateUtils.isSameDay(dt, now)) return hm;
    return '${dt.month}/${dt.day} $hm';
  }

  void _zap(int delta) {
    final channels = AppStateScope.read(context).allChannels;
    if (channels.isEmpty) return;
    var index = channels.indexWhere((c) => c.id == _channel.id);
    if (index < 0) index = 0;
    final next = channels[(index + delta + channels.length) % channels.length];
    _switchTo(next);
  }

  Future<void> _togglePlay() async {
    final controller = _controller;
    if (controller == null || _loading || _error != null) return;
    if (controller.value.hasError) {
      _retry();
      return;
    }
    if (controller.value.isPlaying) {
      await controller.pause();
      _hideTimer?.cancel();
      if (mounted) setState(() => _playing = false);
    } else {
      await controller.play();
      if (!mounted) return;
      setState(() => _playing = true);
      _scheduleHide();
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (!_playing ||
        _loading ||
        _error != null ||
        _locked ||
        _drawerOpen ||
        !_controlsVisible) {
      return;
    }
    _hideTimer = Timer(
      const Duration(seconds: _autoHideSeconds),
      _hideControls,
    );
  }

  void _bumpHideTimer() {
    if (_controlsVisible &&
        !_drawerOpen &&
        !_loading &&
        !_locked &&
        _error == null) {
      _scheduleHide();
    }
  }

  void _showControls() {
    if (!mounted || _locked || _epgOpen) return;
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    if (_error != null) {
      _focusRetryAfterFrame();
    } else if (!_loading) {
      _focusPlayAfterFrame();
      _scheduleHide();
    } else {
      _focusRootAfterFrame();
    }
  }

  void _hideControls() {
    _hideTimer?.cancel();
    if (!_controlsVisible || _drawerOpen || _loading || _error != null) return;
    setState(() => _controlsVisible = false);
    _focusRootAfterFrame();
  }

  void _openDrawer() {
    if (_drawerOpen || _locked || _epgOpen) return;
    _hideTimer?.cancel();
    _digitTimer?.cancel();
    _pendingGestureKind = _SystemGestureKind.none;
    _dragGestureActive = false;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _drawerOpen = true;
      _controlsVisible = true;
      _digitBuffer = '';
    });
    unawaited(_drawerAnimController.forward());
  }

  void _closeDrawer() {
    if (!_drawerOpen) return;
    setState(() => _drawerOpen = false);
    unawaited(_drawerAnimController.reverse());
    if (_error != null) {
      _focusRetryAfterFrame();
    } else if (!_loading) {
      _focusPlayAfterFrame();
      _scheduleHide();
    } else {
      _focusRootAfterFrame();
    }
  }

  void _focusRootAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_drawerOpen) _rootFocus.requestFocus();
    });
  }

  void _focusPlayAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _controlsVisible &&
          !_drawerOpen &&
          _error == null &&
          _controller?.value.isInitialized == true) {
        if (_isTvLayout) {
          // 默认不选中任何底部按钮；只有用户实际聚焦过某个按钮后才记住它。
          final last = _lastTvFocus;
          if (last != null && last.context != null) {
            last.requestFocus();
          } else {
            _rootFocus.requestFocus();
          }
        } else {
          // 手机全屏已移除暂停/播放按钮，焦点回到根节点。
          _rootFocus.requestFocus();
        }
      }
    });
  }

  void _focusRetryAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controlsVisible && !_drawerOpen && _error != null) {
        _retryFocus.requestFocus();
      }
    });
  }

  void _typeDigit(String digit) {
    _digitTimer?.cancel();
    final next = '$_digitBuffer$digit';
    setState(() => _digitBuffer = next);
    if (next.length >= 2) {
      _commitDigits();
    } else {
      _digitTimer = Timer(const Duration(milliseconds: 1400), _commitDigits);
    }
  }

  void _commitDigits() {
    _digitTimer?.cancel();
    final buffer = _digitBuffer;
    if (!mounted || buffer.isEmpty) return;
    setState(() => _digitBuffer = '');
    final number = int.tryParse(buffer);
    if (number == null || number < 1) return;
    final channels = AppStateScope.read(context).allChannels;
    if (number > channels.length) return;
    _switchTo(channels[number - 1]);
  }

  KeyEventResult _onEarlyKey(KeyEvent event) =>
      _onHardwareKey(event) ? KeyEventResult.handled : KeyEventResult.ignored;

  bool _onHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    final key = event.logicalKey;
    final isOk =
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.gameButtonA;
    final isMenu = key == LogicalKeyboardKey.contextMenu;
    final isMedia =
        key == LogicalKeyboardKey.mediaPlayPause ||
        key == LogicalKeyboardKey.mediaPlay ||
        key == LogicalKeyboardKey.mediaPause;
    final repeat = event is KeyRepeatEvent;

    // 节目单打开时不拦截 OK（交给面板里的焦点项选日期 / 选节目回看），
    // 左右键切换日期；关闭由返回键或关闭按钮完成。
    if (_epgOpen) {
      if (!repeat && key == LogicalKeyboardKey.arrowLeft) {
        _epgController.previousDay();
        return true;
      }
      if (!repeat && key == LogicalKeyboardKey.arrowRight) {
        _epgController.nextDay();
        return true;
      }
      return false;
    }
    if (_locked) {
      if (isOk) {
        _toggleLock();
        return true;
      }
      return false;
    }
    if (!_fullscreen) {
      if (isMedia && !_loading && _error == null) unawaited(_togglePlay());
      return isMedia;
    }

    if (isMenu) {
      if (_drawerOpen) {
        _closeDrawer();
      } else {
        _openDrawer();
      }
      return true;
    }
    if (repeat) {
      if (_controlsVisible || _drawerOpen) _bumpHideTimer();
      return false;
    }
    if (_drawerOpen) return false;

    if (isMedia) {
      if (!_loading && _error == null) unawaited(_togglePlay());
      return true;
    }
    if (key == LogicalKeyboardKey.channelUp) {
      _zap(-1);
      return true;
    }
    if (key == LogicalKeyboardKey.channelDown) {
      _zap(1);
      return true;
    }
    final digit = _digitKeys[key];
    if (digit != null) {
      _typeDigit(digit);
      return true;
    }

    // 电视端遥控器上下键随时换台（控制条显示时也一样）。
    if (_isTvLayout) {
      if (key == LogicalKeyboardKey.arrowUp) {
        _zap(-1);
        return true;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        _zap(1);
        return true;
      }
      // 底部按钮行由本处理器接管，阻止默认焦点遍历抢走焦点。
      // 首次按左/右均先进入“频道”，之后按左/右在 频道 → 节目单 → 收藏 间移动。
      if (_controlsVisible && !_loading && _error == null) {
        const bottomOrder = ['channel', 'epg', 'favorite'];
        final focused = _channelFocus.hasFocus
            ? 'channel'
            : (_epgFocus.hasFocus
                  ? 'epg'
                  : (_favoriteFocus.hasFocus ? 'favorite' : null));
        if (key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.arrowLeft) {
          final step = key == LogicalKeyboardKey.arrowRight ? 1 : -1;
          final index = focused == null
              ? 0
              : bottomOrder.indexOf(focused) + step;
          final clamped = index.clamp(0, bottomOrder.length - 1);
          switch (bottomOrder[clamped]) {
            case 'channel':
              _channelFocus.requestFocus();
            case 'epg':
              _epgFocus.requestFocus();
            case 'favorite':
              _favoriteFocus.requestFocus();
          }
          return true;
        }
      }
    }

    if (!_controlsVisible) {
      if (key == LogicalKeyboardKey.arrowUp) {
        _zap(-1);
        return true;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        _zap(1);
        return true;
      }
      // 电视端控制条隐藏时，左右键与 OK 一样可直接唤出控制条。
      if (_isTvLayout &&
          (key == LogicalKeyboardKey.arrowLeft ||
              key == LogicalKeyboardKey.arrowRight)) {
        _showControls();
        return true;
      }
      if (isOk) {
        _showControls();
        return true;
      }
      return false;
    }

    _bumpHideTimer();
    return false;
  }

  void _onSystemBack() {
    if (_epgOpen) {
      _closeEpg();
      return;
    }
    if (_drawerOpen) {
      _closeDrawer();
      return;
    }
    if (_fullscreen) {
      // 错误 / 加载态下控制条不会隐藏，不能靠“先隐藏控制条”做两级返回。
      if (_controlsVisible && _error == null && !_loading) {
        _hideControls();
        return;
      }
      if (_isTvLayout) {
        unawaited(_exitPlayer());
      } else {
        unawaited(_exitFullscreen());
      }
      return;
    }
    unawaited(_exitPlayer());
  }

  void _handleTopBack() {
    if (_fullscreen && !_isTvLayout) {
      unawaited(_exitFullscreen());
    } else {
      unawaited(_exitPlayer());
    }
  }

  Future<void> _enterFullscreen() async {
    if (_fullscreen) return;
    _hideTimer?.cancel();
    _digitTimer?.cancel();
    _gestureHintTimer?.cancel();
    _resetOverlaysInstantly();
    setState(() {
      _fullscreen = true;
      _epgOpen = false;
      _controlsVisible = true;
      _digitBuffer = '';
      _gestureKind = _SystemGestureKind.none;
      _pendingGestureKind = _SystemGestureKind.none;
      _dragGestureActive = false;
    });
    await AppOrientation.enterPlayer();
    if (!mounted) return;
    _showControls();
  }

  Future<void> _exitFullscreen() async {
    if (!_fullscreen || _isTvLayout) {
      unawaited(_exitPlayer());
      return;
    }
    if (_pendingPortrait) return;
    _hideTimer?.cancel();
    _digitTimer?.cancel();
    _gestureHintTimer?.cancel();
    final view = View.of(context);
    _resetOverlaysInstantly();
    setState(() {
      _epgOpen = false;
      _drawerOpen = false;
      _pendingPortrait = true;
      _controlsVisible = true;
      _digitBuffer = '';
      _gestureKind = _SystemGestureKind.none;
      _pendingGestureKind = _SystemGestureKind.none;
      _dragGestureActive = false;
    });
    await AppOrientation.applyBase(largeScreen: false);
    // 等系统完成旋转后再切到竖屏页面，避免在横屏尺寸下为竖屏布局计算高度。
    // 每帧检查一次，减少退出全屏时的等待感。
    for (var i = 0; i < 90; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
      if (!mounted) return;
      final size = view.physicalSize;
      if (size.height > size.width) break;
    }
    if (!mounted) return;
    setState(() {
      _fullscreen = false;
      _pendingPortrait = false;
      _controlsVisible = true;
    });
  }

  void _openEpg() {
    if (_epgOpen || _locked) return;
    _hideTimer?.cancel();
    _digitTimer?.cancel();
    _gestureHintTimer?.cancel();
    _pendingGestureKind = _SystemGestureKind.none;
    _dragGestureActive = false;
    setState(() {
      _epgOpen = true;
      _drawerOpen = false;
      _controlsVisible = false;
      _digitBuffer = '';
      _gestureKind = _SystemGestureKind.none;
    });
    if (_drawerAnimController.value > 0) {
      unawaited(_drawerAnimController.reverse());
    }
    unawaited(_epgAnimController.forward());
    _focusRootAfterFrame();
  }

  void _closeEpg() {
    if (!_epgOpen) return;
    setState(() {
      _epgOpen = false;
      _controlsVisible = true;
    });
    unawaited(_epgAnimController.reverse());
    _showControls();
  }

  void _onSurfaceTap() {
    if (_drawerOpen || _epgOpen || _locked) return;
    if (_controlsVisible) {
      if (_loading || _error != null) return;
      _hideControls();
    } else {
      _showControls();
    }
  }

  /// 系统返回键 / 手势是否会直接退出播放路由。
  /// 只有这种情况才允许预测返回手势（canPop: true）；
  /// 其余情况需先消费返回，关闭抽屉、节目单或全屏控制条。
  bool get _backExitsPlayer {
    if (_epgOpen || _drawerOpen) return false;
    if (!_fullscreen) return true;
    if (_controlsVisible && _error == null && !_loading) return false;
    return _isTvLayout;
  }

  void _cleanupOnPop() {
    _requestSerial++;
    _hideTimer?.cancel();
    _digitTimer?.cancel();
    _retryTimer?.cancel();
    _gestureHintTimer?.cancel();
  }

  Future<void> _exitPlayer() async {
    if (_exiting || _allowPop) return;
    _exiting = true;
    // 让仍在解析 / 初始化中的旧请求失效，避免返回过程中又启动一次播放。
    _requestSerial++;
    _hideTimer?.cancel();
    _digitTimer?.cancel();
    _retryTimer?.cancel();
    // 屏幕方向恢复推迟到 dispose（返回转场结束后）执行，
    // 避免横竖屏切换与退场动画同时发生导致整帧卡顿。
    _resetOverlaysInstantly();
    if (!mounted) return;
    setState(() {
      _allowPop = true;
      _drawerOpen = false;
      _controlsVisible = false;
      _showErrorDetails = false;
    });
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppStateScope.of(context);
    final controller = _controller;
    final initialized = controller?.value.isInitialized ?? false;
    final aspectRatio = initialized && controller!.value.aspectRatio > 0.1
        ? controller.value.aspectRatio
        : 16 / 9;
    final favorite = app.isFavorite(_channel.id);
    final width = MediaQuery.sizeOf(context).width;
    final height = MediaQuery.sizeOf(context).height;
    final compact = width < 700 || height < 420;
    // 电视端不提供锁定按钮（遥控器操作无需锁屏）。
    final lockVisible =
        !_isTvLayout &&
        (_locked || (_controlsVisible && !_drawerOpen && !_epgOpen));
    if (!_fullscreen) {
      return PopScope(
        canPop: _allowPop || _backExitsPlayer,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) {
            _cleanupOnPop();
          } else {
            _onSystemBack();
          }
        },
        child: _buildPortraitScaffold(
          context,
          app,
          controller,
          initialized,
          aspectRatio,
          favorite,
        ),
      );
    }

    return PopScope(
      canPop: _allowPop || _backExitsPlayer,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _cleanupOnPop();
        } else {
          _onSystemBack();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: _rootFocus,
          autofocus: true,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _onSurfaceTap,
                onVerticalDragStart: _onVerticalDragStart,
                onVerticalDragUpdate: _onVerticalDragUpdate,
                onVerticalDragEnd: _onVerticalDragEnd,
                onVerticalDragCancel: _onVerticalDragEnd,
                child: Center(
                  child: initialized
                      ? AspectRatio(
                          aspectRatio: aspectRatio,
                          child: VideoPlayer(controller!),
                        )
                      : const SizedBox.expand(),
                ),
              ),

              if (_loading) _buildLoading(compact),
              if (_error != null && !_loading) _buildError(compact),

              // 顶部渐变与控制条。
              IgnorePointer(
                ignoring: !_controlsVisible || _drawerOpen,
                child: AnimatedOpacity(
                  opacity: _controlsVisible && !_drawerOpen ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: _buildTopControls(app, favorite, compact),
                ),
              ),
              if (!_loading && _error == null)
                IgnorePointer(
                  ignoring: !_controlsVisible || _drawerOpen,
                  child: AnimatedOpacity(
                    opacity: _controlsVisible && !_drawerOpen ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: _buildBottomControls(app, favorite, compact),
                  ),
                ),

              // 右侧透明的上下换台按钮（仅手机 / 触屏横屏保留，电视端用遥控器换台）。
              if (!_isTvLayout && !_loading && _error == null)
                IgnorePointer(
                  ignoring: !_controlsVisible || _drawerOpen || _locked,
                  child: AnimatedOpacity(
                    opacity: _controlsVisible && !_drawerOpen && !_locked
                        ? 1
                        : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: EdgeInsets.only(right: compact ? 10 : 18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _GlassIconButton(
                              icon: Icons.keyboard_arrow_up_rounded,
                              size: compact ? 36 : 40,
                              iconSize: 24,
                              tooltip: '上一频道',
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.04,
                              ),
                              onPressed: () => _zap(-1),
                            ),
                            const SizedBox(height: 10),
                            _GlassIconButton(
                              icon: Icons.keyboard_arrow_down_rounded,
                              size: compact ? 36 : 40,
                              iconSize: 24,
                              tooltip: '下一频道',
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.04,
                              ),
                              onPressed: () => _zap(1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // 左侧锁定按钮：锁定后控制条隐藏，只保留这一个按钮；OK 键也可解锁。
              if (lockVisible)
                Positioned(
                  left: compact ? 10 : 18,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _GlassIconButton(
                      focusNode: _lockFocus,
                      icon: _locked
                          ? Icons.lock_rounded
                          : Icons.lock_open_rounded,
                      size: compact ? 36 : 38,
                      iconSize: 18,
                      tooltip: _locked ? '解锁' : '锁定',
                      backgroundColor: _locked
                          ? Colors.black.withValues(alpha: 0.38)
                          : null,
                      onPressed: _toggleLock,
                    ),
                  ),
                ),

              // 手势调节亮度 / 音量时显示的 HUD。
              if (_gestureKind != _SystemGestureKind.none)
                Positioned(
                  top: compact ? 58 : 76,
                  left: 0,
                  right: 0,
                  child: Center(child: _buildGestureHud(compact)),
                ),

              if (_digitBuffer.isNotEmpty)
                Positioned(
                  top: compact ? 62 : 76,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.82),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Text(
                        '输入频道  $_digitBuffer',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),

              if (_epgOpen || _epgAnimController.isAnimating)
                _EpgOverlay(
                  animation: _epgCurved,
                  channel: _channel,
                  fromLeft: app.isTvDevice,
                  closeFocusNode: _epgCloseFocus,
                  controller: _epgController,
                  onClose: _closeEpg,
                  onReplay: _startReplay,
                  replayStart: _replayStart,
                ),

              if (_drawerOpen || _drawerAnimController.isAnimating)
                _ChannelDrawer(
                  animation: _drawerCurved,
                  channels: app.allChannels,
                  currentChannelId: _channel.id,
                  favoriteIds: app.favoriteChannels
                      .map((channel) => channel.id)
                      .toSet(),
                  showRemoteHints: app.isTvDevice,
                  fromLeft: app.isTvDevice,
                  onClose: _closeDrawer,
                  onSelect: _switchTo,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGestureHud(bool compact) {
    final value = _gestureKind == _SystemGestureKind.brightness
        ? _brightness
        : _volume;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 14,
        vertical: compact ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.56),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _gestureKind == _SystemGestureKind.brightness
                ? Icons.brightness_6_rounded
                : (_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
            size: compact ? 18 : 21,
            color: Colors.white,
          ),
          const SizedBox(width: 8),
          Text(
            _gestureKind == _SystemGestureKind.brightness ? '亮度' : '音量',
            style: TextStyle(
              fontSize: compact ? 12 : 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: compact ? 70 : 96,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 4,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 34,
            child: Text(
              '${(value * 100).round()}%',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: compact ? 12 : 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPortraitScaffold(
    BuildContext context,
    AppState app,
    VideoPlayerController? controller,
    bool initialized,
    double aspectRatio,
    bool favorite,
  ) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  SoftIconButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    iconSize: 17,
                    size: 38,
                    tooltip: '返回',
                    onPressed: _exitPlayer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _channel.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_channel.sourceLabel} · ${_channel.qualityLabel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SoftIconButton(
                    icon: favorite
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    foregroundColor: favorite ? AppColors.gold : Colors.white,
                    size: 38,
                    iconSize: 19,
                    tooltip: favorite ? '取消收藏' : '收藏频道',
                    onPressed: () => app.toggleFavorite(_channel.id),
                  ),
                  const SizedBox(width: 8),
                  SoftIconButton(
                    icon: Icons.refresh_rounded,
                    size: 38,
                    iconSize: 19,
                    tooltip: '重新连接',
                    onPressed: _loading ? null : _retry,
                  ),
                ],
              ),
            ),
            if (_replayStart != null)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.history_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '$_replayModeLabel · ${_replayTimeLabel(_replayStart!)} 起',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _backToLive,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 30),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('看直播'),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.4,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: ColoredBox(
                        color: Colors.black,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onVerticalDragStart: _onVerticalDragStart,
                              onVerticalDragUpdate: _onVerticalDragUpdate,
                              onVerticalDragEnd: _onVerticalDragEnd,
                              onVerticalDragCancel: _onVerticalDragEnd,
                              child: Center(
                                child: initialized
                                    ? AspectRatio(
                                        aspectRatio: aspectRatio,
                                        child: VideoPlayer(controller!),
                                      )
                                    : const SizedBox.expand(),
                              ),
                            ),
                            if (_loading)
                              Positioned.fill(child: _buildLoading(true))
                            else if (_error != null)
                              Positioned.fill(child: _buildError(true)),
                            if (!_loading && _error == null)
                              Positioned(
                                right: 8,
                                bottom: 8,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _MinimalIconButton(
                                      icon: _muted || _volume <= 0.005
                                          ? Icons.volume_off_rounded
                                          : (_volume < 0.5
                                                ? Icons.volume_down_rounded
                                                : Icons.volume_up_rounded),
                                      size: 34,
                                      iconSize: 21,
                                      tooltip: _muted || _volume <= 0.005
                                          ? '解除静音'
                                          : '静音',
                                      onPressed: _toggleMute,
                                    ),
                                    const SizedBox(width: 2),
                                    _MinimalIconButton(
                                      icon: Icons.fullscreen_rounded,
                                      size: 34,
                                      iconSize: 22,
                                      tooltip: '全屏播放',
                                      onPressed: _enterFullscreen,
                                    ),
                                  ],
                                ),
                              ),
                            if (_gestureKind != _SystemGestureKind.none)
                              Positioned(
                                top: 8,
                                left: 0,
                                right: 0,
                                child: Center(child: _buildGestureHud(true)),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: Row(
                children: [
                  Expanded(
                    child: _PortraitTab(
                      icon: Icons.calendar_month_rounded,
                      label: '节目单',
                      selected: _portraitTab == 0,
                      onTap: () => setState(() => _portraitTab = 0),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PortraitTab(
                      icon: Icons.playlist_play_rounded,
                      label: '频道列表',
                      selected: _portraitTab == 1,
                      onTap: () => setState(() => _portraitTab = 1),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                reverseDuration: const Duration(milliseconds: 160),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topCenter,
                  children: [...previousChildren, ?currentChild],
                ),
                transitionBuilder: (child, animation) {
                  final incoming = child.key == ValueKey(_portraitTab);
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: Offset(incoming ? 0.12 : -0.08, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey(_portraitTab),
                  child: _portraitTab == 0
                      ? ProgramGuidePanel(
                          channel: _channel,
                          showHeader: false,
                          dense: true,
                          onReplay: _startReplay,
                          replayStart: _replayStart,
                        )
                      : _PortraitChannelList(
                          currentChannelId: _channel.id,
                          onSelect: _switchTo,
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopControls(AppState app, bool favorite, bool compact) {
    final edge = compact ? 10.0 : 20.0;
    // 电视端不显示左上角返回按钮，标题移到左下角“直播中”标签上方。
    if (_isTvLayout) {
      if (_replayStart == null) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.topRight,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(edge, compact ? 6 : 9, edge, 0),
            child: _GlassPillButton(
              icon: Icons.live_tv_rounded,
              label: '看直播',
              compact: true,
              onPressed: _backToLive,
            ),
          ),
        ),
      );
    }
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: 0.70),
              Colors.black.withValues(alpha: 0.30),
              Colors.transparent,
            ],
            stops: const [0, 0.55, 1],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              edge,
              compact ? 6 : 9,
              edge,
              compact ? 22 : 30,
            ),
            child: Row(
              children: [
                _GlassIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  size: compact ? 36 : 38,
                  iconSize: 16,
                  tooltip: '返回',
                  onPressed: _handleTopBack,
                ),
                SizedBox(width: compact ? 10 : 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _channel.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 15.5 : 19.5,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                          letterSpacing: -0.2,
                          shadows: const [
                            Shadow(
                              color: Colors.black54,
                              blurRadius: 10,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _replayStart != null
                            ? '$_replayModeLabel · ${_replayTimeLabel(_replayStart!)} 起'
                            : '${_channel.sourceLabel} · ${_channel.qualityLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 10.5 : 12,
                          color: Colors.white.withValues(alpha: 0.76),
                          fontWeight: FontWeight.w500,
                          shadows: const [
                            Shadow(color: Colors.black54, blurRadius: 7),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (_replayStart != null) ...[
                  _GlassPillButton(
                    icon: Icons.live_tv_rounded,
                    label: '看直播',
                    compact: true,
                    onPressed: _backToLive,
                  ),
                  SizedBox(width: compact ? 6 : 9),
                ],
                _GlassIconButton(
                  icon: favorite
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  size: compact ? 36 : 38,
                  iconSize: 19,
                  foregroundColor: favorite ? AppColors.gold : Colors.white,
                  tooltip: favorite ? '取消收藏' : '收藏频道',
                  onPressed: () => app.toggleFavorite(_channel.id),
                ),
                SizedBox(width: compact ? 6 : 9),
                _GlassIconButton(
                  icon: Icons.refresh_rounded,
                  size: compact ? 36 : 38,
                  iconSize: 19,
                  tooltip: '重新连接',
                  onPressed: _loading ? null : _retry,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomControls(AppState app, bool favorite, bool compact) {
    final edge = compact ? 14.0 : 24.0;
    final quality = _channel.quality == '4K' ? '4K 超清' : '高清';
    final statusPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: _playing ? AppColors.primary : Colors.white60,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            _replayStart != null
                ? _replayModeLabel
                : (_playing ? '直播中' : '已暂停'),
            style: TextStyle(
              fontSize: 11,
              height: 1.1,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
    final metaPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            quality,
            style: TextStyle(
              fontSize: 11,
              height: 1.1,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.82),
            ),
          ),
          Container(
            width: 1,
            height: 10,
            margin: const EdgeInsets.symmetric(horizontal: 7),
            color: Colors.white.withValues(alpha: 0.20),
          ),
          const _LiveClock(),
        ],
      ),
    );
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.black.withValues(alpha: 0.88),
              Colors.black.withValues(alpha: 0.52),
              Colors.transparent,
            ],
            stops: const [0, 0.58, 1],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              edge,
              compact ? 30 : 42,
              edge,
              compact ? 8 : 16,
            ),
            child: _isTvLayout
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 电视端：频道标题放在“直播中”标签上方。
                      Text(
                        _channel.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 15.5 : 19.5,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                          letterSpacing: -0.2,
                          shadows: const [
                            Shadow(
                              color: Colors.black54,
                              blurRadius: 10,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _replayStart != null
                            ? '$_replayModeLabel · ${_replayTimeLabel(_replayStart!)} 起'
                            : '${_channel.sourceLabel} · ${_channel.qualityLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 10.5 : 12,
                          color: Colors.white.withValues(alpha: 0.76),
                          fontWeight: FontWeight.w500,
                          shadows: const [
                            Shadow(color: Colors.black54, blurRadius: 7),
                          ],
                        ),
                      ),
                      SizedBox(height: compact ? 8 : 10),
                      Row(
                        children: [
                          // 直播中 + 清晰度/时间，后面依次为频道、节目单、收藏。
                          statusPill,
                          SizedBox(width: compact ? 6 : 8),
                          metaPill,
                          SizedBox(width: compact ? 12 : 16),
                          _GlassPillButton(
                            focusNode: _channelFocus,
                            icon: Icons.playlist_play_rounded,
                            label: '频道',
                            compact: compact,
                            onPressed: _openDrawer,
                          ),
                          SizedBox(width: compact ? 8 : 10),
                          _GlassPillButton(
                            focusNode: _epgFocus,
                            icon: Icons.calendar_month_rounded,
                            label: '节目单',
                            compact: compact,
                            onPressed: _openEpg,
                          ),
                          SizedBox(width: compact ? 8 : 10),
                          _GlassIconButton(
                            focusNode: _favoriteFocus,
                            icon: favorite
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            size: compact ? 38 : 42,
                            iconSize: compact ? 21 : 23,
                            foregroundColor: favorite
                                ? AppColors.gold
                                : Colors.white,
                            tooltip: favorite ? '取消收藏' : '收藏频道',
                            onPressed: () => app.toggleFavorite(_channel.id),
                          ),
                          const Spacer(),
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      // 手机全屏：直播中 + 清晰度/时间与节目单按钮同一行。
                      statusPill,
                      SizedBox(width: compact ? 6 : 8),
                      metaPill,
                      const Spacer(),
                      _GlassPillButton(
                        icon: Icons.calendar_month_rounded,
                        label: '节目单',
                        compact: compact,
                        onPressed: _openEpg,
                      ),
                      SizedBox(width: compact ? 8 : 10),
                      _GlassPillButton(
                        icon: Icons.playlist_play_rounded,
                        label: '频道',
                        compact: compact,
                        onPressed: _openDrawer,
                      ),
                      SizedBox(width: compact ? 8 : 10),
                      _GlassIconButton(
                        icon: _muted || _volume <= 0.005
                            ? Icons.volume_off_rounded
                            : (_volume < 0.5
                                  ? Icons.volume_down_rounded
                                  : Icons.volume_up_rounded),
                        size: compact ? 34 : 38,
                        iconSize: compact ? 20 : 22,
                        tooltip: _muted || _volume <= 0.005 ? '解除静音' : '静音',
                        onPressed: _toggleMute,
                      ),
                      SizedBox(width: compact ? 8 : 10),
                      _GlassIconButton(
                        icon: Icons.fullscreen_exit_rounded,
                        size: compact ? 34 : 38,
                        iconSize: compact ? 20 : 22,
                        tooltip: '切换竖屏',
                        onPressed: _exitFullscreen,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoading(bool compact) {
    final recovering = _autoRetryCount > 0;
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 22 : 28,
          vertical: compact ? 16 : 22,
        ),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.38),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: compact ? 28 : 32,
              height: compact ? 28 : 32,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.white.withValues(alpha: 0.95),
                backgroundColor: Colors.white.withValues(alpha: 0.14),
              ),
            ),
            SizedBox(height: compact ? 11 : 15),
            Text(
              recovering ? '正在恢复 ${_channel.name}' : '正在连接 ${_channel.name}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: compact ? 13.5 : 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              recovering
                  ? '正在重新连接 · 第 $_autoRetryCount / $_maxAutoRetries 次'
                  : '正在获取最新直播线路…',
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError(bool compact) {
    final detail = _errorDetail;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: EdgeInsets.fromLTRB(22, 22, 22, compact ? 16 : 20),
            decoration: BoxDecoration(
              color: const Color(0xFF141622).withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.wifi_tethering_error_rounded,
                    color: AppColors.danger,
                    size: 25,
                  ),
                ),
                const SizedBox(height: 13),
                const Text(
                  '信号暂时不可用',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  _error ?? '',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.muted,
                    height: 1.5,
                  ),
                ),
                if (_autoRetryCount >= _maxAutoRetries) ...[
                  const SizedBox(height: 8),
                  Text(
                    '已自动重试 $_maxAutoRetries 次，仍未能恢复播放',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.48),
                    ),
                  ),
                ],
                if (detail != null && detail.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: () =>
                        setState(() => _showErrorDetails = !_showErrorDetails),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.muted,
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(_showErrorDetails ? '收起错误详情' : '查看错误详情'),
                  ),
                  if (_showErrorDetails)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        detail,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.faint.withValues(alpha: 0.95),
                          height: 1.45,
                        ),
                      ),
                    ),
                ] else ...[
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FilledButton.icon(
                      focusNode: _retryFocus,
                      onPressed: _retry,
                      icon: Icon(
                        (_isTvLayout || _fullscreen)
                            ? Icons.play_arrow_rounded
                            : Icons.refresh_rounded,
                        size: 19,
                      ),
                      label: Text((_isTvLayout || _fullscreen) ? '播放' : '重试'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () => _zap(1),
                      icon: const Icon(Icons.skip_next_rounded, size: 19),
                      label: const Text('下一频道'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EpgOverlay extends StatelessWidget {
  const _EpgOverlay({
    required this.animation,
    required this.channel,
    required this.onClose,
    required this.closeFocusNode,
    required this.fromLeft,
    required this.onReplay,
    required this.controller,
    this.replayStart,
  });

  final Animation<double> animation;
  final Channel channel;
  final VoidCallback onClose;
  final FocusNode closeFocusNode;
  final bool fromLeft;
  final ValueChanged<EpgPlaybackRequest> onReplay;
  final ProgramGuideController controller;
  final int? replayStart;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final panelWidth = width < 560
        ? width * 0.94
        : (width * 0.64).clamp(440.0, 640.0).toDouble();
    return _SidePanelOverlay(
      animation: animation,
      fromLeft: fromLeft,
      width: panelWidth,
      barrierAlpha: 0.52,
      onClose: onClose,
      child: SafeArea(
        child: ProgramGuidePanel(
          channel: channel,
          onClose: onClose,
          closeFocusNode: closeFocusNode,
          dense: true,
          onReplay: onReplay,
          replayStart: replayStart,
          autofocusAction: fromLeft,
          controller: controller,
        ),
      ),
    );
  }
}

/// 播放页从左右滑出的半透明侧栏容器（节目单面板与频道列表共用）。
class _SidePanelOverlay extends StatelessWidget {
  const _SidePanelOverlay({
    required this.animation,
    required this.fromLeft,
    required this.width,
    required this.barrierAlpha,
    required this.onClose,
    required this.child,
  });

  final Animation<double> animation;
  final bool fromLeft;
  final double width;
  final double barrierAlpha;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(
        children: [
          // 遮罩必须占满整个 Stack：ColoredBox 没有子节点，在 loose 约束下
          // 尺寸会退化为 0，导致点击抽屉外部落到下层视频而关不掉抽屉。
          Positioned.fill(
            child: FadeTransition(
              opacity: animation,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => onClose(),
                onTap: onClose,
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: barrierAlpha),
                ),
              ),
            ),
          ),
          Align(
            alignment: fromLeft ? Alignment.centerLeft : Alignment.centerRight,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: Offset(fromLeft ? -1 : 1, 0),
                end: Offset.zero,
              ).animate(animation),
              child: Container(
                width: width,
                height: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xCC0C0F18),
                  border: Border(
                    left: fromLeft
                        ? BorderSide.none
                        : BorderSide(
                            color: Colors.white.withValues(alpha: 0.11),
                          ),
                    right: fromLeft
                        ? BorderSide(
                            color: Colors.white.withValues(alpha: 0.11),
                          )
                        : BorderSide.none,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 40,
                      offset: Offset(fromLeft ? 14 : -14, 0),
                    ),
                  ],
                ),
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PortraitTab extends StatefulWidget {
  const _PortraitTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_PortraitTab> createState() => _PortraitTabState();
}

class _PortraitTabState extends State<_PortraitTab> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      decoration: BoxDecoration(
        color: widget.selected
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.white.withValues(alpha: 0.045),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _focused
              ? Colors.white
              : (widget.selected
                    ? AppColors.primary.withValues(alpha: 0.6)
                    : Colors.white.withValues(alpha: 0.08)),
          width: _focused ? 1.6 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (value) => setState(() => _focused = value),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  widget.icon,
                  size: 19,
                  color: widget.selected ? AppColors.primary : AppColors.muted,
                ),
                const SizedBox(width: 7),
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: widget.selected
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: widget.selected ? Colors.white : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PortraitChannelList extends StatefulWidget {
  const _PortraitChannelList({
    required this.currentChannelId,
    required this.onSelect,
  });

  final String currentChannelId;
  final ValueChanged<Channel> onSelect;

  @override
  State<_PortraitChannelList> createState() => _PortraitChannelListState();
}

class _PortraitChannelListState extends State<_PortraitChannelList> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _currentKey = GlobalKey();
  _ChannelCategory? _category;

  static const double _categoryBarExtent = 46;
  static const double _rowExtent = 64;

  @override
  void initState() {
    super.initState();
    _scrollToCurrent();
  }

  @override
  void didUpdateWidget(covariant _PortraitChannelList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentChannelId != widget.currentChannelId) {
      _scrollToCurrent();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  int? _currentRowIndex() {
    final app = AppStateScope.read(context);
    final channels = app.allChannels;
    final favoriteIds = app.favoriteChannels.map((c) => c.id).toSet();
    final categories = _channelCategories(channels, favoriteIds);
    final category =
        _category ??
        _defaultChannelCategory(channels, widget.currentChannelId, favoriteIds);
    final active = categories.contains(category) ? category : categories.first;
    final visible = _channelsInCategory(channels, favoriteIds, active);
    final index = visible.indexWhere((c) => c.id == widget.currentChannelId);
    return index < 0 ? null : index;
  }

  void _scrollToCurrent() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final context = _currentKey.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(
          context,
          alignment: 0.28,
          duration: const Duration(milliseconds: 120),
        );
        return;
      }
      // 当前频道还在懒加载视口之外：先按行高估算位置跳过去，等该行构建后再精确对齐。
      final index = _currentRowIndex();
      if (index == null || !_scrollController.hasClients) return;
      final target = (_categoryBarExtent + index * _rowExtent - 40).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.jumpTo(target);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final builtContext = _currentKey.currentContext;
        if (builtContext == null) return;
        Scrollable.ensureVisible(
          builtContext,
          alignment: 0.28,
          duration: const Duration(milliseconds: 120),
        );
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppStateScope.of(context);
    final channels = app.allChannels;
    final favoriteIds = app.favoriteChannels.map((c) => c.id).toSet();
    final categories = _channelCategories(channels, favoriteIds);
    final category =
        _category ??
        _defaultChannelCategory(channels, widget.currentChannelId, favoriteIds);
    final active = categories.contains(category) ? category : categories.first;
    final visible = _channelsInCategory(channels, favoriteIds, active);
    final children = <Widget>[
      _ChannelCategoryBar(
        categories: categories,
        selected: active,
        onSelected: (next) {
          if (next == active) return;
          setState(() => _category = next);
          _scrollToCurrent();
        },
      ),
      if (visible.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 26, 8, 8),
          child: Text(
            '这个分类下还没有频道',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: AppColors.faint),
          ),
        ),
    ];
    for (final channel in visible) {
      final row = _ChannelListRow(
        channel: channel,
        current: channel.id == widget.currentChannelId,
        onTap: () => widget.onSelect(channel),
      );
      children.add(
        channel.id == widget.currentChannelId
            ? KeyedSubtree(key: _currentKey, child: row)
            : row,
      );
    }
    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
      children: children,
    );
  }
}

/// 频道列表通用行（竖屏频道列表与全屏 / 电视频道抽屉共用）。
class _ChannelListRow extends StatefulWidget {
  const _ChannelListRow({
    super.key,
    required this.channel,
    required this.current,
    required this.onTap,
    this.focusNode,
  });

  final Channel channel;
  final bool current;
  final VoidCallback onTap;
  final FocusNode? focusNode;

  @override
  State<_ChannelListRow> createState() => _ChannelListRowState();
}

class _ChannelListRowState extends State<_ChannelListRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final channel = widget.channel;
    final current = widget.current;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 130),
        decoration: BoxDecoration(
          color: _focused
              ? AppColors.surfaceHigh
              : (current
                    ? channelGradient(channel).first.withValues(alpha: 0.12)
                    : Colors.transparent),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _focused
                ? Colors.white
                : (current
                      ? AppColors.primary.withValues(alpha: 0.3)
                      : Colors.transparent),
            width: _focused ? 1.5 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            focusNode: widget.focusNode,
            onTap: widget.onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: BorderRadius.circular(13),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
              child: Row(
                children: [
                  ChannelBadge(channel: channel, size: 44),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          channel.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: current
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${channel.sourceLabel} · ${channel.qualityLabel}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (current)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        '播放中',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 竖屏视频角落用的极简按钮：无边框、无底色，只保留带轻微阴影的图标。
class _MinimalIconButton extends StatefulWidget {
  const _MinimalIconButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 34,
    this.iconSize = 21,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double iconSize;

  @override
  State<_MinimalIconButton> createState() => _MinimalIconButtonState();
}

class _MinimalIconButtonState extends State<_MinimalIconButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final button = AnimatedScale(
      scale: _focused ? 1.12 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 130),
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _focused
              ? Colors.white.withValues(alpha: 0.18)
              : Colors.transparent,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onPressed,
            onFocusChange: (value) => setState(() => _focused = value),
            customBorder: const CircleBorder(),
            child: Center(
              child: Icon(
                widget.icon,
                size: widget.iconSize,
                color: Colors.white.withValues(alpha: enabled ? 0.88 : 0.32),
                shadows: const [
                  Shadow(
                    color: Colors.black54,
                    blurRadius: 6,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip == null) return button;
    return Tooltip(message: widget.tooltip!, child: button);
  }
}

class _GlassIconButton extends StatefulWidget {
  const _GlassIconButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 44,
    this.iconSize = 22,
    this.foregroundColor = Colors.white,
    this.backgroundColor,
    this.focusNode,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double iconSize;
  final Color foregroundColor;
  final Color? backgroundColor;
  final FocusNode? focusNode;

  @override
  State<_GlassIconButton> createState() => _GlassIconButtonState();
}

class _GlassIconButtonState extends State<_GlassIconButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final background = widget.backgroundColor ?? const Color(0x3D101422);
    final focusBackground = const Color(0x80232B3D);
    final foreground = enabled
        ? widget.foregroundColor
        : widget.foregroundColor.withValues(alpha: 0.35);

    final button = AnimatedScale(
      scale: _focused ? 1.055 : 1,
      duration: const Duration(milliseconds: 130),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _focused ? focusBackground : background,
          border: Border.all(
            color: _focused
                ? Colors.white.withValues(alpha: 0.85)
                : Colors.white.withValues(alpha: 0.10),
            width: _focused ? 1.5 : 1,
          ),
          boxShadow: [
            if (_focused)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
          ],
        ),
        child: ClipOval(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              focusNode: widget.focusNode,
              onTap: widget.onPressed,
              onFocusChange: (value) => setState(() => _focused = value),
              customBorder: const CircleBorder(),
              child: Center(
                child: Icon(
                  widget.icon,
                  size: widget.iconSize,
                  color: foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip == null) return button;
    return Tooltip(message: widget.tooltip!, child: button);
  }
}

class _GlassPillButton extends StatefulWidget {
  const _GlassPillButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.compact = false,
    this.focusNode,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool compact;
  final FocusNode? focusNode;

  @override
  State<_GlassPillButton> createState() => _GlassPillButtonState();
}

class _GlassPillButtonState extends State<_GlassPillButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _focused ? 1.045 : 1,
      duration: const Duration(milliseconds: 130),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: widget.compact ? 34 : 36,
        decoration: BoxDecoration(
          color: _focused ? const Color(0x80232B3D) : const Color(0x40101422),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _focused
                ? Colors.white
                : Colors.white.withValues(alpha: 0.09),
            width: _focused ? 1.5 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            focusNode: widget.focusNode,
            onTap: widget.onPressed,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 11 : 13,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.icon, size: widget.compact ? 17 : 19),
                  const SizedBox(width: 5),
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: widget.compact ? 11.5 : 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.86),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveClock extends StatefulWidget {
  const _LiveClock();

  @override
  State<_LiveClock> createState() => _LiveClockState();
}

class _LiveClockState extends State<_LiveClock> {
  DateTime _now = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _scheduleNextTick();
  }

  void _scheduleNextTick() {
    _timer?.cancel();
    final now = DateTime.now();
    final nextMinute = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    _timer = Timer(nextMinute.difference(now), () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _scheduleNextTick();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    return Text(
      '$hh:$mm',
      style: TextStyle(
        fontSize: 11,
        height: 1.1,
        fontWeight: FontWeight.w500,
        color: Colors.white.withValues(alpha: 0.72),
      ),
    );
  }
}

class _ChannelDrawer extends StatefulWidget {
  const _ChannelDrawer({
    required this.animation,
    required this.channels,
    required this.currentChannelId,
    required this.favoriteIds,
    required this.showRemoteHints,
    required this.onClose,
    required this.onSelect,
    this.fromLeft = false,
  });

  final Animation<double> animation;
  final List<Channel> channels;
  final String currentChannelId;
  final Set<String> favoriteIds;
  final bool showRemoteHints;
  final VoidCallback onClose;
  final ValueChanged<Channel> onSelect;
  final bool fromLeft;

  @override
  State<_ChannelDrawer> createState() => _ChannelDrawerState();
}

class _ChannelDrawerState extends State<_ChannelDrawer> {
  final ScrollController _scrollController = ScrollController();
  final FocusNode _currentFocus = FocusNode(debugLabel: 'drawer-current');
  final FocusNode _firstFocus = FocusNode(debugLabel: 'drawer-first');
  final GlobalKey _currentKey = GlobalKey();
  _ChannelCategory? _category;

  @override
  void initState() {
    super.initState();
    _category = _defaultChannelCategory(
      widget.channels,
      widget.currentChannelId,
      widget.favoriteIds,
    );
    _revealCurrentAfterFrame(focus: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _currentFocus.dispose();
    _firstFocus.dispose();
    super.dispose();
  }

  int? _currentIndexInActiveCategory() {
    final categories = _channelCategories(widget.channels, widget.favoriteIds);
    final selected =
        _category ??
        _defaultChannelCategory(
          widget.channels,
          widget.currentChannelId,
          widget.favoriteIds,
        );
    final active = categories.contains(selected) ? selected : categories.first;
    final visible = _channelsInCategory(
      widget.channels,
      widget.favoriteIds,
      active,
    );
    final index = visible.indexWhere((c) => c.id == widget.currentChannelId);
    return index < 0 ? null : index;
  }

  void _revealCurrentAfterFrame({bool focus = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final currentContext = _currentKey.currentContext;
      if (currentContext != null) {
        Scrollable.ensureVisible(
          currentContext,
          alignment: 0.35,
          duration: const Duration(milliseconds: 220),
        );
        if (focus) _currentFocus.requestFocus();
        return;
      }
      // 当前频道在懒加载列表视口之外：先跳到对应行位置，等该行构建后再聚焦。
      final index = _currentIndexInActiveCategory();
      if (index != null && _scrollController.hasClients) {
        const rowExtent = 64.0;
        final target = (index * rowExtent - 40).clamp(
          0.0,
          _scrollController.position.maxScrollExtent,
        );
        _scrollController.jumpTo(target);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final builtContext = _currentKey.currentContext;
          if (builtContext != null) {
            Scrollable.ensureVisible(
              builtContext,
              alignment: 0.35,
              duration: const Duration(milliseconds: 180),
            );
            if (focus) _currentFocus.requestFocus();
          } else if (focus) {
            _firstFocus.requestFocus();
          }
        });
        return;
      }
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
      if (focus) _firstFocus.requestFocus();
    });
  }

  void _selectCategory(_ChannelCategory next) {
    if (next == _category) return;
    setState(() => _category = next);
    _revealCurrentAfterFrame(focus: true);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final tvStyle = widget.fromLeft;
    final panelWidth = tvStyle
        ? (width * 0.34).clamp(320.0, 360.0).toDouble()
        : (width < 520 ? width * 0.92 : 424.0);
    final categories = _channelCategories(widget.channels, widget.favoriteIds);
    final selected =
        _category ??
        _defaultChannelCategory(
          widget.channels,
          widget.currentChannelId,
          widget.favoriteIds,
        );
    final active = categories.contains(selected) ? selected : categories.first;
    final visible = _channelsInCategory(
      widget.channels,
      widget.favoriteIds,
      active,
    );
    final children = <Widget>[];
    if (visible.isEmpty) {
      children.add(
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 26, 8, 8),
          child: Text(
            '这个分类下还没有频道',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: AppColors.faint),
          ),
        ),
      );
    }
    for (var i = 0; i < visible.length; i++) {
      final channel = visible[i];
      final current = channel.id == widget.currentChannelId;
      children.add(
        _ChannelListRow(
          key: current ? _currentKey : ValueKey(channel.id),
          channel: channel,
          current: current,
          focusNode: current ? _currentFocus : (i == 0 ? _firstFocus : null),
          onTap: () => widget.onSelect(channel),
        ),
      );
    }

    return _SidePanelOverlay(
      animation: widget.animation,
      fromLeft: widget.fromLeft,
      width: panelWidth,
      barrierAlpha: 0.62,
      onClose: widget.onClose,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '选择频道',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          '央视、卫视、地方、收藏与自定义',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _GlassIconButton(
                    icon: Icons.close_rounded,
                    tooltip: '关闭频道列表',
                    onPressed: widget.onClose,
                  ),
                ],
              ),
            ),
            const Divider(color: Color(0x142B2E42)),
            if (tvStyle)
              Expanded(
                child: Row(
                  children: [
                    SizedBox(
                      width: 84,
                      child: _ChannelCategoryRail(
                        categories: categories,
                        selected: active,
                        onSelected: _selectCategory,
                      ),
                    ),
                    Container(width: 1, color: const Color(0x1A2B2E42)),
                    Expanded(
                      child: ListView(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
                        children: children,
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              _ChannelCategoryBar(
                categories: categories,
                selected: active,
                onSelected: _selectCategory,
              ),
              Expanded(
                child: ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 24),
                  children: children,
                ),
              ),
            ],
            if (widget.showRemoteHints)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Color(0x1A2B2E42))),
                ),
                child: const Text(
                  '遥控器：方向键选择 · OK 播放 · 菜单 / 返回关闭',
                  style: TextStyle(fontSize: 11, color: AppColors.faint),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum _ChannelCategory { cctv, satellite, local, favorites, custom }

extension on _ChannelCategory {
  String get label => switch (this) {
    _ChannelCategory.cctv => '央视',
    _ChannelCategory.satellite => '卫视',
    _ChannelCategory.local => '地方',
    _ChannelCategory.favorites => '收藏',
    _ChannelCategory.custom => '自定义',
  };
}

List<_ChannelCategory> _channelCategories(
  List<Channel> channels,
  Set<String> favoriteIds,
) {
  final result = <_ChannelCategory>[];
  for (final category in _ChannelCategory.values) {
    if (category == _ChannelCategory.favorites) {
      result.add(category);
      continue;
    }
    if (category == _ChannelCategory.custom &&
        _channelsInCategory(channels, favoriteIds, category).isEmpty) {
      continue;
    }
    result.add(category);
  }
  return result;
}

_ChannelCategory _defaultChannelCategory(
  List<Channel> channels,
  String currentChannelId,
  Set<String> favoriteIds,
) {
  Channel? current;
  for (final channel in channels) {
    if (channel.id == currentChannelId) {
      current = channel;
      break;
    }
  }
  final group = current?.group;
  if (group != null) {
    final category = switch (group) {
      ChannelGroup.cctv => _ChannelCategory.cctv,
      ChannelGroup.satellite => _ChannelCategory.satellite,
      ChannelGroup.local => _ChannelCategory.local,
      ChannelGroup.custom => _ChannelCategory.custom,
    };
    if (_channelsInCategory(channels, favoriteIds, category).isNotEmpty) {
      return category;
    }
  }
  for (final category in _channelCategories(channels, favoriteIds)) {
    if (_channelsInCategory(channels, favoriteIds, category).isNotEmpty) {
      return category;
    }
  }
  return _ChannelCategory.cctv;
}

List<Channel> _channelsInCategory(
  List<Channel> channels,
  Set<String> favoriteIds,
  _ChannelCategory category,
) {
  return switch (category) {
    _ChannelCategory.cctv =>
      channels
          .where((c) => c.group == ChannelGroup.cctv)
          .toList(growable: false),
    _ChannelCategory.satellite =>
      channels
          .where((c) => c.group == ChannelGroup.satellite)
          .toList(growable: false),
    _ChannelCategory.local =>
      channels
          .where((c) => c.group == ChannelGroup.local)
          .toList(growable: false),
    _ChannelCategory.favorites =>
      channels.where((c) => favoriteIds.contains(c.id)).toList(growable: false),
    _ChannelCategory.custom =>
      channels
          .where((c) => c.group == ChannelGroup.custom)
          .toList(growable: false),
  };
}

class _ChannelCategoryBar extends StatelessWidget {
  const _ChannelCategoryBar({
    required this.categories,
    required this.selected,
    required this.onSelected,
  });

  final List<_ChannelCategory> categories;
  final _ChannelCategory selected;
  final ValueChanged<_ChannelCategory> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = categories[index];
          return _ChannelCategoryChip(
            label: category.label,
            selected: category == selected,
            onTap: () => onSelected(category),
          );
        },
      ),
    );
  }
}

class _ChannelCategoryChip extends StatefulWidget {
  const _ChannelCategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ChannelCategoryChip> createState() => _ChannelCategoryChipState();
}

class _ChannelCategoryChipState extends State<_ChannelCategoryChip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      decoration: BoxDecoration(
        color: widget.selected
            ? AppColors.primary
            : Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: _focused
              ? Colors.white
              : (widget.selected
                    ? AppColors.primary
                    : Colors.white.withValues(alpha: 0.14)),
          width: _focused ? 1.8 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (value) => setState(() => _focused = value),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: widget.selected ? FontWeight.w800 : FontWeight.w600,
                color: widget.selected
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.8),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChannelCategoryRail extends StatelessWidget {
  const _ChannelCategoryRail({
    required this.categories,
    required this.selected,
    required this.onSelected,
  });

  final List<_ChannelCategory> categories;
  final _ChannelCategory selected;
  final ValueChanged<_ChannelCategory> onSelected;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      itemCount: categories.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final category = categories[index];
        return _ChannelCategoryRailChip(
          label: category.label,
          selected: category == selected,
          onTap: () => onSelected(category),
        );
      },
    );
  }
}

class _ChannelCategoryRailChip extends StatefulWidget {
  const _ChannelCategoryRailChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ChannelCategoryRailChip> createState() =>
      _ChannelCategoryRailChipState();
}

class _ChannelCategoryRailChipState extends State<_ChannelCategoryRailChip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      decoration: BoxDecoration(
        color: widget.selected
            ? AppColors.primary
            : Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _focused
              ? Colors.white
              : (widget.selected
                    ? AppColors.primary
                    : Colors.white.withValues(alpha: 0.14)),
          width: _focused ? 1.8 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (value) => setState(() => _focused = value),
          borderRadius: BorderRadius.circular(13),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: widget.selected ? FontWeight.w800 : FontWeight.w600,
                color: widget.selected
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.8),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
