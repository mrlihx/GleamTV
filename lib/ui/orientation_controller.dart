import 'dart:async';

import 'package:flutter/services.dart';

/// 全应用串行执行的屏幕方向与系统栏控制器。
///
/// 播放页会锁定横屏，退出时恢复竖屏。之前“进入播放”和“退出播放”的两次
/// 系统调用可能交错完成，导致回到首页后仍停在横屏；这里把所有方向切换串到
/// 同一条队列里，并让手机在退出播放时明确锁定 portraitUp。
abstract final class AppOrientation {
  static Future<void> _tail = Future<void>.value();

  /// 等待系统完成一次旋转后再把方向交还传感器，避免回到页面时方向闪烁。
  static const Duration _rotateSettleDelay = Duration(milliseconds: 320);

  static const List<DeviceOrientation> _sensorOrientations = [
    DeviceOrientation.portraitUp,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ];

  static bool isLargeScreen(Size size) => size.shortestSide >= 600;

  static Future<void> _enqueue(Future<void> Function() task) {
    final next = _tail.catchError((_) {}).then((_) => task());
    _tail = next.catchError((_) {});
    return next;
  }

  /// 首页 / 设置等常规页面的方向。
  /// 手机固定竖屏；平板与电视盒子跟随设备的自然方向。
  static Future<void> applyBase({required bool largeScreen}) {
    return _enqueue(() async {
      try {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      } catch (_) {
        // 测试环境与部分电视盒子没有系统栏，可忽略。
      }
      try {
        await SystemChrome.setPreferredOrientations(
          largeScreen
              ? _sensorOrientations
              : const [DeviceOrientation.portraitUp],
        );
      } catch (_) {}
    });
  }

  /// 进入播放页：横屏 + 沉浸式系统栏。
  static Future<void> enterPlayer() {
    return _enqueue(() async {
      try {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } catch (_) {}
      try {
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      } catch (_) {}
    });
  }

  /// 退出播放页：优先恢复进入播放前的方向，避免手机停在横屏。
  ///
  /// 手机直接保持 portraitUp；平板 / 电视在恢复到原方向后，再把方向交还给传感器。
  static Future<void> exitPlayer({
    required bool largeScreen,
    required DeviceOrientation returnOrientation,
  }) {
    return _enqueue(() async {
      try {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      } catch (_) {}

      if (!largeScreen) {
        try {
          await SystemChrome.setPreferredOrientations(const [
            DeviceOrientation.portraitUp,
          ]);
        } catch (_) {}
        return;
      }

      final landscape =
          returnOrientation == DeviceOrientation.landscapeLeft ||
          returnOrientation == DeviceOrientation.landscapeRight;
      try {
        await SystemChrome.setPreferredOrientations(
          landscape
              ? const [
                  DeviceOrientation.landscapeLeft,
                  DeviceOrientation.landscapeRight,
                ]
              : const [DeviceOrientation.portraitUp],
        );
      } catch (_) {}
      // 等系统完成这一次旋转，再允许传感器跟随握持方向。
      await Future<void>.delayed(_rotateSettleDelay);
      try {
        await SystemChrome.setPreferredOrientations(_sensorOrientations);
      } catch (_) {}
    });
  }

  /// 电视端退出播放：恢复系统栏并保持横屏（电视没有握持方向传感器，不能交还传感器）。
  static Future<void> restoreTv() {
    return _enqueue(() async {
      try {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      } catch (_) {}
      try {
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      } catch (_) {}
    });
  }
}
