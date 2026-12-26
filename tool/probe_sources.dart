import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:gleamtv/data/builtin_channels.dart';
import 'package:gleamtv/data/models.dart';
import 'package:gleamtv/data/stream_resolver.dart';

Future<void> main(List<String> args) async {
  final filter = args.isEmpty ? 'all' : args.first;
  final channels =
      parseBuiltInChannels(
            File('assets/data/builtin_channels.json').readAsStringSync(),
          )
          .where(
            (c) => filter == 'all' || c.source.name == filter || c.id == filter,
          )
          .toList();
  if (channels.isEmpty) {
    stderr.writeln('没有匹配的频道：$filter');
    exitCode = 64;
    return;
  }

  final resolver = StreamResolver();
  final client = http.Client();
  final results = <String, String>{};
  var next = 0;
  final concurrency = args.length > 1
      ? (int.tryParse(args[1]) ?? 1).clamp(1, 4)
      : 1;
  final workers = List.generate(min(concurrency, channels.length), (_) async {
    while (true) {
      final index = next++;
      if (index >= channels.length) return;
      final channel = channels[index];
      final message = await _probe(channel, resolver, client);
      results[channel.id] = message;
      stdout.writeln(message);
      // 央视频 CDN 对短时间高频请求比较敏感，默认顺序、低频探测，避免把自己触发 403。
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
  });
  await Future.wait(workers);
  final ok = results.values.where((v) => v.contains(' OK ')).length;
  stdout.writeln(
    '\nSUMMARY ok=$ok failed=${results.length - ok} total=${results.length}',
  );
  resolver.close();
  client.close();
}

Future<String> _probe(
  Channel channel,
  StreamResolver resolver,
  http.Client client,
) async {
  final watch = Stopwatch()..start();
  Object? lastError;
  for (var attempt = 0; attempt < 2; attempt++) {
    ResolvedStream? stream;
    try {
      stream = await resolver.resolve(channel);
      final playlistResponse = await client
          .get(Uri.parse(stream.url), headers: stream.headers)
          .timeout(const Duration(seconds: 8));
      if (playlistResponse.statusCode != 200) {
        throw StateError('playlist HTTP ${playlistResponse.statusCode}');
      }
      final playlist = utf8.decode(
        playlistResponse.bodyBytes,
        allowMalformed: true,
      );
      String? segmentLine;
      for (final line in const LineSplitter().convert(playlist)) {
        final value = line.trim();
        if (value.isNotEmpty && !value.startsWith('#')) segmentLine = value;
      }
      if (segmentLine == null) throw StateError('no segment');
      final segmentUri = Uri.parse(stream.url).resolve(segmentLine);
      final segmentResponse = await client
          .get(
            segmentUri,
            headers: {...stream.headers, 'Range': 'bytes=0-4095'},
          )
          .timeout(const Duration(seconds: 10));
      if (segmentResponse.statusCode != 200 &&
          segmentResponse.statusCode != 206) {
        throw StateError('segment HTTP ${segmentResponse.statusCode}');
      }
      if (segmentResponse.bodyBytes.isEmpty) throw StateError('empty segment');
      final tsPackets = _countTsPackets(segmentResponse.bodyBytes);
      return '${channel.id.padRight(14)} OK   ${watch.elapsedMilliseconds}ms '
          'playlist=${playlist.length}B segment=${segmentResponse.bodyBytes.length}B tsPackets=$tsPackets';
    } catch (error) {
      lastError = error;
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    } finally {
      await stream?.dispose?.call();
    }
  }
  final reason = (lastError?.toString() ?? 'unknown').replaceAll(
    RegExp(r'\s+'),
    ' ',
  );
  return '${channel.id.padRight(14)} FAIL ${watch.elapsedMilliseconds}ms ${reason.length > 200 ? '${reason.substring(0, 200)}…' : reason}';
}

int _countTsPackets(List<int> bytes) {
  var count = 0;
  for (final b in bytes) {
    if (b == 0x47) count++;
  }
  return count;
}
