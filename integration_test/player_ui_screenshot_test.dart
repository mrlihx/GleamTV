// ignore_for_file: avoid_print
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:gleamtv/main.dart' as app;
import 'package:gleamtv/ui/player_page.dart';
import 'package:gleamtv/ui/program_guide.dart';
import 'package:video_player/video_player.dart';

/// 仅用于从主机侧 xcrun simctl IO 截图，不属于正式测试套件。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const channelName = String.fromEnvironment(
    'SCREEN_CHANNEL',
    defaultValue: 'CCTV-5+ 赛事',
  );
  const searchText = String.fromEnvironment(
    'SCREEN_SEARCH',
    defaultValue: 'CCTV-5+',
  );

  testWidgets('竖屏 / 全屏 / 节目单截图', (tester) async {
    await app.main();
    await tester.pumpAndSettle();
    expect(find.text('热门直播'), findsOneWidget);
    print('SCREEN_HOME_READY');

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.text('自定义源'), findsOneWidget);
    print('SCREEN_MY_READY');
    await Future<void>.delayed(const Duration(seconds: 6));
    await tester.pump();

    await tester.tap(find.text('自定义源'));
    await tester.pumpAndSettle();
    expect(find.text('添加自定义源'), findsOneWidget);
    print('SCREEN_IMPORT_DIALOG_READY');
    await Future<void>.delayed(const Duration(seconds: 6));
    await tester.pump();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('首页'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('搜索频道'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), searchText);
    await tester.pumpAndSettle();
    await tester.tap(find.text(channelName).last);

    Future<bool> waitFor(bool Function() condition, {int seconds = 45}) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 300));
        if (condition()) return true;
      }
      return false;
    }

    final loaded = await waitFor(
      () =>
          find.byType(PlayerPage).evaluate().isNotEmpty &&
          find.byType(VideoPlayer).evaluate().isNotEmpty &&
          find.byTooltip('全屏播放').hitTestable().evaluate().isNotEmpty &&
          find.byType(ProgramGuidePanel).evaluate().isNotEmpty,
      seconds: 80,
    );
    if (loaded) {
      await waitFor(
        () =>
            find.textContaining('播出').evaluate().isNotEmpty ||
            find.textContaining('暂无节目单').evaluate().isNotEmpty ||
            find.textContaining('节目单暂时无法获取').evaluate().isNotEmpty,
        seconds: 10,
      );
    }
    print('SCREEN_PORTRAIT_LOADED=$loaded');
    if (!loaded) print('SCREEN_PORTRAIT_FAILED');
    if (!loaded) await Future<void>.delayed(const Duration(seconds: 7));
    expect(loaded, isTrue);
    print('SCREEN_PORTRAIT_READY');
    await Future<void>.delayed(const Duration(seconds: 7));
    await tester.pump();

    // 竖屏已移除点击暂停：点一下视频画面不应出现中央播放按钮。
    final videoCenter = tester.getCenter(find.byType(VideoPlayer));
    await tester.tapAt(videoCenter);
    await tester.pump(const Duration(milliseconds: 600));
    final paused = find.bySemanticsLabel('播放').evaluate().isNotEmpty;
    print('SCREEN_PORTRAIT_TAP_PAUSED=$paused');
    expect(paused, isFalse, reason: '竖屏点击视频画面不应再暂停 / 出现中央播放按钮');

    await tester.tap(find.text('频道列表').hitTestable());
    await tester.pump(const Duration(milliseconds: 400));
    print('SCREEN_PORTRAIT_CHANNELS_READY');
    await Future<void>.delayed(const Duration(seconds: 5));
    await tester.pump();
    await tester.tap(find.text('节目单').hitTestable());
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byTooltip('全屏播放').hitTestable());
    final fullscreen = await waitFor(
      () =>
          tester.view.physicalSize.width > tester.view.physicalSize.height &&
          find.text('节目单').hitTestable().evaluate().isNotEmpty,
      seconds: 20,
    );
    print('SCREEN_FULLSCREEN_LOADED=$fullscreen');
    expect(fullscreen, isTrue);
    print('SCREEN_FULLSCREEN_READY');
    await Future<void>.delayed(const Duration(seconds: 8));
    await tester.pump();

    await tester.tap(find.text('节目单').hitTestable().last);
    final epgOpen = await waitFor(
      () =>
          find.textContaining('节目单 · $channelName').evaluate().isNotEmpty &&
          find.byType(ProgramGuidePanel).evaluate().isNotEmpty,
      seconds: 15,
    );
    print('SCREEN_EPG_OPEN=$epgOpen');
    expect(epgOpen, isTrue);
    print('SCREEN_FULLSCREEN_EPG_READY');
    await Future<void>.delayed(const Duration(seconds: 7));
    print('SCREEN_TEST_DONE');
  });
}
