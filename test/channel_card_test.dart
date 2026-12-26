import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gleamtv/app_scope.dart';
import 'package:gleamtv/data/app_state.dart';
import 'package:gleamtv/data/builtin_channels.dart';
import 'package:gleamtv/ui/widgets.dart';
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
  testWidgets('频道卡片：短按 OK 播放，长按 OK 切换收藏', (tester) async {
    final state = await _buildState();
    final channel = state.allChannels.first;
    var taps = 0;
    await tester.pumpWidget(
      AppStateScope(
        state: state,
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 260,
                height: 180,
                child: ChannelCard(
                  channel: channel,
                  autofocus: true,
                  onTap: () => taps++,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(state.isFavorite(channel.id), isFalse);

    // 短按：播放，不切换收藏。
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(state.isFavorite(channel.id), isFalse);

    // 长按：切换收藏，不触发播放。
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(state.isFavorite(channel.id), isTrue);
    expect(taps, 1);
  });
}
