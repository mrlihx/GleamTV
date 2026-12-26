import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:gleamtv/main.dart' as app;
import 'package:gleamtv/ui/player_page.dart';
import 'package:video_player/video_player.dart';

/// 需要联网的端到端回归测试（江苏综艺为明文 HLS，比较稳定）：
/// `flutter test integration_test/player_orientation_test.dart -d <iPhone 模拟器 ID>`
///
/// 验证：从首页搜索并进入播放 → 默认竖屏，下方有节目单 / 频道列表 →
/// 点击全屏 → 横屏 → 返回退到竖屏播放页 → 再返回首页（仍为竖屏）。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('默认竖屏播放，可切换全屏并返回，退出后保持竖屏', (tester) async {
    await app.main();
    await tester.pumpAndSettle();
    expect(find.text('热门直播'), findsOneWidget);
    expect(
      tester.view.physicalSize.height,
      greaterThan(tester.view.physicalSize.width),
      reason: '测试开始前首页应为竖屏',
    );

    await tester.tap(find.byTooltip('搜索频道'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '江苏综艺');
    await tester.pumpAndSettle();
    await tester.tap(find.text('江苏综艺').last);

    // 播放页加载过程中有持续动画，不能使用 pumpAndSettle。
    final playbackDeadline = DateTime.now().add(const Duration(seconds: 35));
    while (DateTime.now().isBefore(playbackDeadline)) {
      await tester.pump(const Duration(milliseconds: 500));
      final loaded =
          find.byType(PlayerPage).evaluate().isNotEmpty &&
          find.byType(VideoPlayer).evaluate().isNotEmpty &&
          find.byTooltip('全屏播放').hitTestable().evaluate().isNotEmpty;
      if (loaded) break;
    }
    expect(find.byType(PlayerPage), findsOneWidget);
    expect(find.byType(VideoPlayer), findsOneWidget, reason: '应完成取流并创建播放器');
    expect(find.text('节目单'), findsWidgets, reason: '竖屏播放底部应展示节目单入口');
    expect(find.text('频道列表'), findsOneWidget, reason: '竖屏播放底部应展示频道列表入口');

    var portrait =
        tester.view.physicalSize.height > tester.view.physicalSize.width;
    for (var i = 0; i < 25 && !portrait; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      portrait =
          tester.view.physicalSize.height > tester.view.physicalSize.width;
    }
    expect(portrait, isTrue, reason: '手机点击进入播放时应默认竖屏');

    await tester.tap(find.byTooltip('全屏播放').hitTestable());
    var landscape =
        tester.view.physicalSize.width > tester.view.physicalSize.height;
    for (var i = 0; i < 30 && !landscape; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      landscape =
          tester.view.physicalSize.width > tester.view.physicalSize.height;
    }
    expect(landscape, isTrue, reason: '点击全屏后应切到横屏');
    expect(find.byType(PlayerPage), findsOneWidget);

    // 控制条 4 秒后自动隐藏；不可点击时先轻点画面中间把它唤出来。
    if (find.byTooltip('返回').hitTestable().evaluate().isEmpty) {
      await tester.tapAt(tester.getCenter(find.byType(PlayerPage)));
      await tester.pump(const Duration(milliseconds: 350));
    }
    expect(find.byTooltip('返回').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('返回').hitTestable());
    var backToPortrait =
        tester.view.physicalSize.height > tester.view.physicalSize.width;
    for (var i = 0; i < 30 && !backToPortrait; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      backToPortrait =
          tester.view.physicalSize.height > tester.view.physicalSize.width;
    }
    expect(backToPortrait, isTrue, reason: '全屏的返回键应退到竖屏播放页');
    expect(find.byType(PlayerPage), findsOneWidget, reason: '退全屏不应退出播放页');

    // 等竖屏页面真正重建完成（看到竖屏专属的全屏按钮）再点返回。
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byTooltip('全屏播放').hitTestable().evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byTooltip('全屏播放').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('返回').hitTestable());

    final popDeadline = DateTime.now().add(const Duration(seconds: 6));
    while (DateTime.now().isBefore(popDeadline) &&
        find.byType(PlayerPage).evaluate().isNotEmpty) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(PlayerPage), findsNothing, reason: '点击返回应退出播放页');

    var homePortrait =
        tester.view.physicalSize.height > tester.view.physicalSize.width;
    for (var i = 0; i < 30 && !homePortrait; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      homePortrait =
          tester.view.physicalSize.height > tester.view.physicalSize.width;
    }
    expect(homePortrait, isTrue, reason: '退出播放后手机应自动恢复竖屏，而不是停在横屏');
    expect(find.text('热门直播'), findsOneWidget);
  });
}
