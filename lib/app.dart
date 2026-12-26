import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_scope.dart';
import 'data/app_state.dart';
import 'ui/app_shell.dart';
import 'ui/player_page.dart';
import 'ui/theme.dart';
import 'ui/tv_home_page.dart';

const Duration _pageDuration = Duration(milliseconds: 280);
const Duration _reversePageDuration = Duration(milliseconds: 220);

class _ShellRoute extends MaterialPageRoute<void> {
  _ShellRoute({super.settings, required super.builder});

  @override
  Duration get transitionDuration => _pageDuration;

  @override
  Duration get reverseTransitionDuration => _reversePageDuration;
}

Route<void> _shellRoute(RouteSettings settings, WidgetBuilder builder) {
  return _ShellRoute(settings: settings, builder: builder);
}

class GleamTvApp extends StatelessWidget {
  const GleamTvApp({super.key, required this.state});

  final AppState state;

  Route<dynamic>? _routeFor(RouteSettings settings) {
    final name = settings.name ?? '/';
    final match = RegExp(r'^/watch/([^/?#]+)').firstMatch(name);
    if (match != null) {
      final channel = state.channelById(Uri.decodeComponent(match.group(1)!));
      if (channel != null) return playerRoute(channel, settings: settings);
    }
    if (name == '/') {
      return _shellRoute(settings, (_) => const _RootHome());
    }
    final tabIndex = switch (name) {
      '/channels' => 1,
      '/favorites' => 2,
      '/me' || '/settings' => 3,
      _ => null,
    };
    if (tabIndex != null) {
      return _shellRoute(settings, (_) => AppShell(initialIndex: tabIndex));
    }
    // Android 自定义 scheme 只把路径交给 Flutter（例如 gleamtv://watch/zjws 会变成 /zjws）。
    if (name.length > 1) {
      final id = Uri.decodeComponent(name.substring(1).split('/').first);
      final channel = state.channelById(id);
      if (channel != null) return playerRoute(channel, settings: settings);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return AppStateScope(
      state: state,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: AppColors.bg,
          systemNavigationBarIconBrightness: Brightness.light,
          systemNavigationBarDividerColor: Colors.transparent,
        ),
        child: MaterialApp(
          title: '流光电视',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          onGenerateRoute: _routeFor,
          onGenerateInitialRoutes: (initialRoute) => [
            _routeFor(RouteSettings(name: initialRoute)) ??
                _shellRoute(const RouteSettings(), (_) => const AppShell()),
          ],
          onUnknownRoute: (settings) =>
              _shellRoute(settings, (_) => const AppShell()),
        ),
      ),
    );
  }
}

/// 普通手机 / 平板走 AppShell；电视盒子直接进入“上次频道开播”的电视端入口。
class _RootHome extends StatelessWidget {
  const _RootHome();

  @override
  Widget build(BuildContext context) {
    return AppStateScope.of(context).isTvDevice
        ? const TvRootPage()
        : const AppShell();
  }
}
