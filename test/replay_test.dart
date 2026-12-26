import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:gleamtv/data/models.dart';
import 'package:gleamtv/data/stream_resolver.dart';
import 'package:gleamtv/data/ysp_live_info.dart';

void main() {
  const channel = Channel(
    id: 'bjws',
    name: '北京卫视',
    group: ChannelGroup.satellite,
    source: ChannelSource.ysp,
    pid: '600002309',
    cnlid: '2024052703',
    bkCnlid: '2024052703',
  );

  MockClient buildClient(List<Uri> requests) {
    return MockClient((request) async {
      requests.add(request.url);
      if (request.url.host == 'liveinfo.ysp.cctv.cn') {
        return http.Response(
          jsonEncode({
            'iretcode': 0,
            'data': {'playurl': 'https://cdn.example.test/replay.m3u8'},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path.endsWith('.m3u8')) {
        return http.Response('#EXTM3U\n#EXTINF:2,\nseg.ts\n', 200);
      }
      return http.Response.bytes(const [1, 2, 3, 4], 206);
    });
  }

  test('回看请求把 playbacktime 原样传给 liveinfo，不走 BK 兜底', () async {
    final requests = <Uri>[];
    final resolver = StreamResolver(
      client: buildClient(requests),
      yspCKey: (ts, cnlid, guid) async => 'test-ckey',
    );

    const replayAt = 1798255200;
    final stream = await resolver.resolve(
      channel,
      playbackTime: replayAt,
      endTime: replayAt + 1800,
    );
    expect(stream.url, startsWith('http://127.0.0.1:'));
    await stream.dispose?.call();

    final liveinfo = requests.firstWhere(
      (u) => u.host == 'liveinfo.ysp.cctv.cn',
    );
    expect(liveinfo.queryParameters['playbacktime'], '$replayAt');
    expect(liveinfo.queryParameters['cnlid'], channel.cnlid);
    expect(liveinfo.queryParameters['defn'], 'fhd');
    expect(
      requests
          .where((u) => u.host == 'cdn.example.test')
          .any((u) => u.queryParameters['endtime'] == '${replayAt + 1800}'),
      isTrue,
      reason: '节目回看清单应追加 endtime 拿到整段 VOD',
    );
    expect(
      requests.any((u) => u.host.contains('bk')),
      isFalse,
      reason: '回看不应落到不支持 playbacktime 的 BK 线路',
    );
  });

  test('时移请求不带 endtime，避免滚动流被做成有终点的点播', () async {
    final requests = <Uri>[];
    final resolver = StreamResolver(
      client: buildClient(requests),
      yspCKey: (ts, cnlid, guid) async => 'test-ckey',
    );
    final stream = await resolver.resolve(channel, playbackTime: 1798255200);
    await stream.dispose?.call();
    expect(
      requests
          .where((u) => u.host == 'cdn.example.test')
          .every((u) => !u.queryParameters.containsKey('endtime')),
      isTrue,
    );
  });

  test('非央视频道不支持回看 / 时移', () async {
    final resolver = StreamResolver(client: buildClient([]));
    await expectLater(
      resolver.resolve(
        const Channel(
          id: 'jszy',
          name: '江苏综艺',
          group: ChannelGroup.satellite,
          source: ChannelSource.jstv,
          streamId: 'abc',
        ),
        playbackTime: 1798255200,
      ),
      throwsA(isA<StreamException>()),
    );
  });

  test('liveinfo 回看被拒时直接报错，不尝试直播时移', () async {
    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);
      return http.Response.bytes(
        utf8.encode(jsonEncode({'iretcode': 12, 'errinfo': '应版权方要求暂停提供直播信号'})),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final live = YspLiveInfo(
      client: client,
      ckeyProvider: (ts, cnlid, guid) async => 'test-ckey',
    );
    await expectLater(
      live.resolve(channel, playbackTime: 1798255200),
      throwsA(isA<YspLiveException>()),
    );
    final liveinfoCalls = requests
        .where((u) => u.host == 'liveinfo.ysp.cctv.cn')
        .toList();
    expect(liveinfoCalls, hasLength(3));
    expect(
      liveinfoCalls.every(
        (u) => u.queryParameters['playbacktime'] == '1798255200',
      ),
      isTrue,
    );
  });

  test('SM4-CBC 加密的回看清单直接提示版权保护，不把密文交给播放器', () async {
    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);
      if (request.url.host == 'liveinfo.ysp.cctv.cn') {
        return http.Response(
          jsonEncode({
            'iretcode': 0,
            'data': {'playurl': 'https://cdn.example.test/replay.m3u8'},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path.endsWith('.m3u8')) {
        return http.Response(
          '#EXTM3U\n'
          '#EXT-X-KEY:METHOD=SM4-CBC,VIDEOFORMAT="H.264",'
          'KEYFORMAT="urn:uuid:3d5e6d35-9b9a-41e8-b843-dd3c6e72c42c",'
          'URI="data:text/plain;base64,AAAA"\n'
          '#EXTINF:2,\nseg.ts\n',
          200,
        );
      }
      return http.Response.bytes(const [1, 2, 3, 4], 206);
    });
    final resolver = StreamResolver(
      client: client,
      yspCKey: (ts, cnlid, guid) async => 'test-ckey',
    );
    await expectLater(
      resolver.resolve(channel, playbackTime: 1798255200),
      throwsA(
        isA<StreamException>().having(
          (e) => e.message,
          'message',
          contains('版权保护'),
        ),
      ),
    );
    expect(requests.any((u) => u.host.contains('bk')), isFalse);
  });
}
