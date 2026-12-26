import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gleamtv/data/builtin_channels.dart';
import 'package:gleamtv/ui/channel_logo_assets.dart';
import 'package:gleamtv/ui/widgets.dart';

void main() {
  test('所有台标索引都对应真实 PNG 资源与内置频道', () {
    final channels = parseBuiltInChannels(
      File('assets/data/builtin_channels.json').readAsStringSync(),
    );
    final ids = {for (final c in channels) c.id};
    for (final id in channelLogoIds) {
      expect(ids.contains(id), isTrue, reason: '未知频道 $id');
      final file = File('assets/data/channel_logos/$id.png');
      expect(file.existsSync(), isTrue, reason: '缺少台标 $id');
      expect(file.readAsBytesSync().sublist(0, 4),
          equals(<int>[0x89, 0x50, 0x4e, 0x47]),
          reason: '台标不是 PNG：$id');
    }
  });

  testWidgets('有台标的频道显示图片，其余回退到文字徽标', (tester) async {
    final channels = parseBuiltInChannels(
      File('assets/data/builtin_channels.json').readAsStringSync(),
    );
    final withLogo = channels.firstWhere((c) => c.id == 'cctv1');
    final withoutLogo = channels.firstWhere((c) => c.id == 'cgne');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ChannelBadge(channel: withLogo),
              ChannelBadge(channel: withoutLogo),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('CGN'), findsOneWidget);
  });
}
