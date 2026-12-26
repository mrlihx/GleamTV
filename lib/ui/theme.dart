import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

abstract final class AppColors {
  static const bg = Color(0xFF08090F);
  static const bgLift = Color(0xFF0D0F19);
  static const surface = Color(0xFF141621);
  static const surfaceHigh = Color(0xFF1D2030);
  static const stroke = Color(0xFF2A2D40);
  static const text = Color(0xFFF5F6FB);
  static const muted = Color(0xFF969BB0);
  static const faint = Color(0xFF62677B);
  static const primary = Color(0xFFFF4B57);
  static const primaryWarm = Color(0xFFFF804A);
  static const violet = Color(0xFF8B6BFF);
  static const cyan = Color(0xFF35C8E8);
  static const green = Color(0xFF3DDC97);
  static const gold = Color(0xFFFFC857);
  static const danger = Color(0xFFFF5D6C);
}

ThemeData buildAppTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.primary,
    onPrimary: Colors.white,
    secondary: AppColors.violet,
    onSecondary: Colors.white,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    error: AppColors.danger,
    onError: Colors.white,
    outline: AppColors.stroke,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.bg,
    fontFamilyFallback: const [
      'PingFang SC',
      'Noto Sans CJK SC',
      'Microsoft YaHei',
      'sans-serif',
    ],
    visualDensity: VisualDensity.standard,
    splashFactory: InkSparkle.splashFactory,
  );

  final text = base.textTheme
      .apply(bodyColor: AppColors.text, displayColor: AppColors.text)
      .copyWith(
        displaySmall: const TextStyle(
          fontSize: 34,
          height: 1.12,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.8,
        ),
        headlineLarge: const TextStyle(
          fontSize: 28,
          height: 1.18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        headlineMedium: const TextStyle(
          fontSize: 24,
          height: 1.2,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        titleLarge: const TextStyle(
          fontSize: 21,
          height: 1.25,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.2,
        ),
        titleMedium: const TextStyle(
          fontSize: 17,
          height: 1.3,
          fontWeight: FontWeight.w700,
        ),
        titleSmall: const TextStyle(
          fontSize: 15,
          height: 1.3,
          fontWeight: FontWeight.w700,
        ),
        bodyLarge: const TextStyle(
          fontSize: 15,
          height: 1.55,
          fontWeight: FontWeight.w400,
        ),
        bodyMedium: const TextStyle(
          fontSize: 13.5,
          height: 1.5,
          fontWeight: FontWeight.w400,
        ),
        bodySmall: const TextStyle(
          fontSize: 12,
          height: 1.4,
          fontWeight: FontWeight.w400,
        ),
        labelLarge: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
        labelMedium: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      );

  return base.copyWith(
    textTheme: text,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        // Android 14+ 预测返回手势需要系统共享元素转场常驻在树中，
        // 否则手势开始时转场组件才插入，会出现掉帧 / 跳变。
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        // iOS 使用系统标准转场（整屏滑动 + 边缘返回手势），避免自定义轻推在退出末段的跳变。
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: _HorizontalSlidePageTransitionsBuilder(),
        TargetPlatform.windows: _HorizontalSlidePageTransitionsBuilder(),
        TargetPlatform.linux: _HorizontalSlidePageTransitionsBuilder(),
        TargetPlatform.fuchsia: _HorizontalSlidePageTransitionsBuilder(),
      },
    ),
    dividerColor: AppColors.stroke,
    dividerTheme: const DividerThemeData(
      color: AppColors.stroke,
      thickness: 1,
      space: 1,
    ),
    iconTheme: const IconThemeData(color: AppColors.text),
    splashColor: Colors.white.withValues(alpha: 0.08),
    highlightColor: Colors.white.withValues(alpha: 0.04),
    hoverColor: Colors.white.withValues(alpha: 0.045),
    focusColor: Colors.white.withValues(alpha: 0.08),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: const TextStyle(color: AppColors.faint, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.stroke),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.stroke),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.text),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        textStyle: text.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        side: const BorderSide(color: AppColors.stroke),
        textStyle: text.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        textStyle: text.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      textStyle: const TextStyle(color: AppColors.text, fontSize: 12),
      waitDuration: const Duration(milliseconds: 500),
    ),
  );
}

/// 页面切换进度：进入与退出都在开头快速响应、结尾平滑收住。
///
/// 直接由 [animation] 的值计算曲线，不每帧创建 [CurvedAnimation]（会向动画
/// 持续追加监听器）；同时避免 `reverseCurve` 在返回动画起步段产生“先顿一下
/// 再弹出”的迟滞感。
double _horizontalTransitionProgress(Animation<double> animation) {
  final t = animation.value.clamp(0.0, 1.0);
  if (animation.status == AnimationStatus.reverse ||
      animation.status == AnimationStatus.dismissed) {
    return 1 - Curves.easeOutCubic.transform(1 - t);
  }
  return Curves.easeOutCubic.transform(t);
}

/// 桌面平台的轻量左右切换：新页面从右侧滑入，退出时平滑向右滑出。
class _HorizontalSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const _HorizontalSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (route.isFirst) return child;
    return FractionalTranslation(
      translation: Offset(
        0.16 * (1 - _horizontalTransitionProgress(animation)),
        0,
      ),
      child: child,
    );
  }
}
