import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gleamtv/app_scope.dart';
import 'package:gleamtv/data/app_state.dart';
import 'package:gleamtv/data/builtin_channels.dart';
import 'package:gleamtv/ui/tv_home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('电视端频道墙在 1280×720 下展示分类与频道网格', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(
      prefs,
      builtInChannels: parseBuiltInChannels(
        File('assets/data/builtin_channels.json').readAsStringSync(),
      ),
    );
    await state.load(detectDevice: false);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: AppStateScope(state: state, child: const TvHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('流光电视'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('全部  79'), findsOneWidget);
    expect(find.text('央视  23'), findsOneWidget);
    expect(find.text('收藏  0'), findsOneWidget);
    expect(find.text('CCTV-1 综合'), findsWidgets);
    expect(find.text('CCTV-5 体育'), findsWidgets);
  });
}
