import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gleamtv/data/builtin_channels.dart';
import 'package:gleamtv/data/m3u_parser.dart';
import 'package:gleamtv/data/models.dart';
import 'package:gleamtv/data/ysp_ckey.dart';

class _SequenceRandom implements Random {
  int _index = 0;
  static final List<int> _bytes = List<int>.generate(
    256,
    (i) => (i * 73 + 41) & 255,
  );

  @override
  int nextInt(int max) => _bytes[_index++ % _bytes.length] % max;

  @override
  double nextDouble() => 0;

  @override
  bool nextBool() => false;
}

void main() {
  group('内置频道表', () {
    late List<Channel> channels;

    setUpAll(() {
      channels = parseBuiltInChannels(
        File('assets/data/builtin_channels.json').readAsStringSync(),
      );
    });

    test('包含原仓库的全部 79 个频道与三类来源', () {
      expect(channels, hasLength(79));
      expect(
        channels.where((c) => c.group == ChannelGroup.cctv),
        hasLength(23),
      );
      expect(
        channels.where((c) => c.group == ChannelGroup.satellite),
        hasLength(32),
      );
      expect(
        channels.where((c) => c.group == ChannelGroup.local),
        hasLength(24),
      );
      expect(
        channels.where((c) => c.source == ChannelSource.ysp),
        hasLength(55),
      );
      expect(
        channels.where((c) => c.source == ChannelSource.jstv),
        hasLength(9),
      );
      expect(
        channels.where((c) => c.source == ChannelSource.direct),
        hasLength(15),
      );
      expect(channels.every((c) => c.builtIn), isTrue);
      expect(channels.map((c) => c.id).toSet(), hasLength(79));
    });

    test('每个频道都有可解析所需的参数', () {
      for (final channel in channels) {
        switch (channel.source) {
          case ChannelSource.ysp:
            expect(channel.pid, isNotEmpty, reason: channel.id);
            expect(channel.cnlid, isNotEmpty, reason: channel.id);
            expect(channel.bkCnlid, isNotEmpty, reason: channel.id);
          case ChannelSource.jstv:
            expect(channel.streamId, isNotEmpty, reason: channel.id);
            expect(channel.path, isNotEmpty, reason: channel.id);
          case ChannelSource.direct:
            final uri = Uri.parse(channel.streamId);
            expect(uri.scheme, anyOf('http', 'https'), reason: channel.id);
            expect(uri.host, isNotEmpty, reason: channel.id);
          case ChannelSource.m3u:
            fail('内置频道表不应包含 m3u 来源');
        }
      }
    });

    test('央视频道同时保留 Android liveinfo 与 BK 两套频道编号', () {
      final cctv1 = channels.firstWhere((c) => c.id == 'cctv1');
      expect(cctv1.cnlid, '2024078203');
      expect(cctv1.bkCnlid, '2024078201');
      final zjws = channels.firstWhere((c) => c.id == 'zjws');
      expect(zjws.cnlid, '2024054703');
      expect(zjws.bkCnlid, '2024054703');
    });
  });

  group('M3U 解析', () {
    test('解析频道名、清晰度后缀和 URL', () {
      final parsed = parseM3uChannels(
        '\uFEFF#EXTM3U\n'
        '#EXTINF:-1 tvg-id="demo" group-title="测试",示例频道 (1080p)\n'
        'https://example.com/live.m3u8\n'
        '#EXTINF:-1,未命名\n'
        'http://example.org/a.m3u8\n'
        'not-a-url\n',
        idPrefix: 'demo',
      );
      expect(parsed, hasLength(2));
      expect(parsed[0].name, '示例频道');
      expect(parsed[0].streamId, 'https://example.com/live.m3u8');
      expect(parsed[0].group, ChannelGroup.custom);
      expect(parsed[0].source, ChannelSource.m3u);
      expect(parsed[1].name, '未命名');
      expect(parsed[1].id, 'demo_1');
    });

    test('忽略没有 EXTINF 的裸 URL 与非 HTTP 协议', () {
      final parsed = parseM3uChannels(
        'https://example.com/no-name.m3u8\n'
        '#EXTINF:-1,本地文件\n'
        'file:///tmp/a.m3u8\n'
        '#EXTINF:-1,有效频道\n'
        'https://example.com/ok.m3u8\n',
        idPrefix: 't',
      );
      expect(parsed, hasLength(1));
      expect(parsed.single.name, '有效频道');
    });

    test('区分 URL 输入和 M3U 文本', () {
      expect(looksLikeM3uUrl('https://example.com/list.m3u'), isTrue);
      expect(
        looksLikeM3uUrl('#EXTM3U\n#EXTINF:-1,A\nhttps://a.test/a.m3u8'),
        isFalse,
      );
      expect(looksLikeM3uUrl('ftp://example.com/a'), isFalse);
    });
  });

  group('央视频 cKey', () {
    test('固定随机序列与参考实现逐字节一致', () {
      final key = generateYspCKey(
        '2024078201',
        timestamp: 1798200000,
        random: _SequenceRandom(),
      );
      expect(key.guid, '2972bb044d96df2871ba034c95de2770');
      expect(key.ts, 1798200000);
      expect(key.flowId, '4992DB246DB64F4891DA236CB5FE4790_4330403');
      expect(key.value.startsWith('--01'), isTrue);
      expect(key.value.length, 479);
      expect(
        sha256.convert(utf8.encode(key.value)).toString(),
        'bb519bb7b9708c03379419ca31ad51edad48a258db97422cfdf7fb53c3e1989c',
      );
    });

    test('每次生成都不同且 channel 会影响结果', () {
      final a = generateYspCKey('2024078201');
      final b = generateYspCKey('2024078201');
      final c = generateYspCKey('2024078001');
      expect(a.value, isNot(b.value));
      expect(a.guid, isNot(b.guid));
      expect(a.value, isNot(c.value));
      expect(a.value, startsWith('--01'));
    });
  });
}
