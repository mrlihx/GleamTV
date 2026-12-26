import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gleamtv/app.dart';
import 'package:gleamtv/data/app_state.dart';
import 'package:gleamtv/data/builtin_channels.dart';
import 'package:gleamtv/data/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> _buildState() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final channels = parseBuiltInChannels(
    File('assets/data/builtin_channels.json').readAsStringSync(),
  );
  final state = AppState(prefs, builtInChannels: channels);
  await state.load(detectDevice: false);
  return state;
}

void main() {
  testWidgets('手机首页完整展示并可以切换到底部导航', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = await _buildState();
    await tester.pumpWidget(GleamTvApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('流光电视'), findsOneWidget);
    expect(find.text('正在直播'), findsWidgets);
    expect(find.text('热门直播'), findsOneWidget);
    expect(find.text('CCTV-1 综合'), findsWidgets);
    expect(find.text('首页'), findsOneWidget);
    expect(find.text('频道'), findsOneWidget);
    expect(find.byType(PageView), findsWidgets);

    state.toggleFavorite('cctv1');
    await tester.pumpAndSettle();
    await tester.tap(find.text('收藏'));
    await tester.pumpAndSettle();
    expect(find.text('我的收藏'), findsOneWidget);
    expect(find.text('CCTV-1 综合'), findsOneWidget);

    await tester.tap(find.text('频道'));
    await tester.pumpAndSettle();
    expect(find.textContaining('全部'), findsOneWidget);
    expect(find.text('内置 79 个 · 自定义 0 个'), findsOneWidget);
  });

  testWidgets('宽屏 / 电视布局没有溢出并能进入设置页', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = await _buildState();
    await tester.pumpWidget(GleamTvApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('首页'), findsOneWidget);
    expect(find.text('PERSONAL'), findsNothing);
    expect(find.text('热门直播'), findsOneWidget);
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.text('内置频道'), findsOneWidget);
    expect(find.text('自定义源'), findsOneWidget);
    expect(find.text('导入 M3U 直播源'), findsNothing);
    expect(find.text('浏览全部频道'), findsNothing);
    expect(find.text('清空自定义源'), findsNothing);

    // 自定义源卡片仍在，点击后打开 M3U 导入对话框。
    await tester.tap(find.text('自定义源'));
    await tester.pumpAndSettle();
    expect(find.text('添加自定义源'), findsOneWidget);
    expect(find.text('从剪贴板粘贴'), findsOneWidget);
    expect(find.byKey(const ValueKey('import-link')), findsOneWidget);
    await tester.tap(find.text('M3U 文本'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('import-text')), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });

  testWidgets('手机窄屏自定义源弹窗的两种模式都不溢出', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = await _buildState();
    await tester.pumpWidget(GleamTvApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义源'));
    await tester.pumpAndSettle();
    expect(find.text('添加自定义源'), findsOneWidget);
    await tester.tap(find.text('M3U 文本'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('import-text')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });

  testWidgets('宽屏侧边栏点“频道”会回到全部分类', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = await _buildState();
    await tester.pumpWidget(GleamTvApp(state: state));
    await tester.pumpAndSettle();

    // 侧边栏的“频道”在树的顺序上位于内容页标题之前。
    await tester.tap(find.text('频道').first);
    await tester.pumpAndSettle();
    expect(find.text('CCTV-1 综合'), findsWidgets);

    await tester.tap(find.text('卫视  32'));
    await tester.pumpAndSettle();
    expect(find.text('CCTV-1 综合'), findsNothing);

    await tester.tap(find.text('频道').first);
    await tester.pumpAndSettle();
    expect(find.text('CCTV-1 综合'), findsWidgets);
  });

  testWidgets('窄屏“开源许可”弹窗不溢出', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = await _buildState();
    await tester.pumpWidget(GleamTvApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开源许可'));
    await tester.pumpAndSettle();
    expect(find.textContaining('本项目采用 GPL-3.0'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
  });

  testWidgets('应用内 Logo 使用定制图标资源', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = await _buildState();
    await tester.pumpWidget(GleamTvApp(state: state));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/branding/app_icon_256.png',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/branding/app_icon_256.png',
      ),
      findsOneWidget,
    );
  });

  test('自定义源按 URL 去重并更新计数', () async {
    final state = await _buildState();
    final imported = state.addCustomChannels(const [
      Channel(
        id: 'x1',
        name: '自定义 1',
        group: ChannelGroup.custom,
        source: ChannelSource.m3u,
        streamId: 'https://example.com/a.m3u8',
      ),
      Channel(
        id: 'x2',
        name: '重复频道',
        group: ChannelGroup.custom,
        source: ChannelSource.m3u,
        streamId: 'https://example.com/a.m3u8',
      ),
    ]);
    expect(imported, 1);
    expect(state.countFor(ChannelGroup.custom), 1);
    expect(state.allChannels, hasLength(80));
    final addedAgain = state.addCustomChannels(const [
      Channel(
        id: 'x3',
        name: '再次重复',
        group: ChannelGroup.custom,
        source: ChannelSource.m3u,
        streamId: 'https://example.com/a.m3u8',
      ),
    ]);
    expect(addedAgain, 0);
    state.clearCustomChannels();
    expect(state.countFor(ChannelGroup.custom), 0);
  });
}
