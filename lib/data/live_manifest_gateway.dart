// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;

/// 判断清单是否使用了本地无法解密的 DRM 加密（例如央视频 CCTV-16 回看的
/// `METHOD=SM4-CBC`）。这类分片是密文，剥离 KEY 行后交给播放器只会黑屏。
bool playlistHasUnsupportedDrm(String playlist) {
  for (final raw in const LineSplitter().convert(playlist)) {
    final line = raw.trim();
    if (!line.startsWith('#EXT-X-KEY')) continue;
    final match = LiveManifestGateway._methodPattern.firstMatch(line);
    final method = match?.group(1)?.toUpperCase();
    if (method == null) continue;
    if (!LiveManifestGateway._allowedKeyMethods.contains(method)) return true;
  }
  return false;
}

/// 只负责 HLS 清单的本机回环网关。
///
/// 为什么需要它：原版 Android 播放器用自定义 DataSource 剔除非标准
/// `#EXT-X-KEY:METHOD=SM4-CBC` 标签；Flutter 的 video_player 没有这个入口。
/// 网关把清单清洗并改写为绝对地址后交给播放器，分片仍由播放器直连 CDN。
///
/// 另一个作用：清单请求失败（常见于签名过期）时，调用 [refresh] 重新签名并
/// 换取新的上游清单地址，这样播放器不必重新创建实例就能继续刷新清单。
class LiveManifestGateway {
  LiveManifestGateway({
    required Uri initialUpstream,
    required Map<String, String> headers,
    required Future<Uri?> Function() refresh,
  }) : _upstream = initialUpstream,
       _headers = headers,
       _refresh = refresh,
       _client = http.Client();

  static final Random _random = Random.secure();
  static final RegExp _uriAttribute = RegExp(r'URI="([^"]+)"');
  static final RegExp _bandwidthPattern = RegExp(
    r'BANDWIDTH=(\d+)',
    caseSensitive: false,
  );
  static final RegExp _methodPattern = RegExp(
    r'METHOD=([^,\s]+)',
    caseSensitive: false,
  );
  static const _allowedKeyMethods = {
    'NONE',
    'AES-128',
    'SAMPLE-AES',
    'SAMPLE-AES-CENC',
    'SAMPLE-AES-CTR',
  };

  final http.Client _client;
  final Map<String, String> _headers;
  final Future<Uri?> Function() _refresh;
  Uri _upstream;

  HttpServer? _server;
  Uri? _publicUri;
  Future<Uri?>? _refreshing;
  bool _closed = false;

  Uri? get publicUri => _publicUri;

  Future<Uri> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    final token = List<int>.generate(
      16,
      (_) => _random.nextInt(256),
    ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    _publicUri = Uri.parse('http://127.0.0.1:${server.port}/$token/index.m3u8');
    server.listen(_handleRequest, onError: (_) {});
    return _publicUri!;
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _server?.close(force: true);
    } catch (_) {}
    _client.close();
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    try {
      final allowed =
          _publicUri != null &&
          (request.method == 'GET' || request.method == 'HEAD') &&
          request.uri.path == _publicUri!.path;
      if (!allowed) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }

      String? playlist;
      try {
        playlist = await _loadPlaylist(_upstream);
      } catch (_) {}

      if (playlist == null) {
        final refreshed = await _refreshOnce();
        if (refreshed != null) {
          try {
            playlist = await _loadPlaylist(_upstream);
          } catch (_) {}
        }
      }

      if (playlist == null) {
        response.statusCode = HttpStatus.badGateway;
        response.headers.contentType = ContentType.text;
        response.write('upstream playlist unavailable');
        await response.close();
        return;
      }

      final bytes = utf8.encode(playlist);
      response.statusCode = HttpStatus.ok;
      response.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/vnd.apple.mpegurl',
      );
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      response.contentLength = bytes.length;
      if (request.method != 'HEAD') response.add(bytes);
      await response.close();
    } catch (_) {
      try {
        response.statusCode = HttpStatus.badGateway;
        await response.close();
      } catch (_) {}
    }
  }

  Future<Uri?> _refreshOnce() async {
    if (_closed) return null;
    final running = _refreshing;
    if (running != null) return running;
    final future = () async {
      try {
        final uri = await _refresh();
        if (uri != null) _upstream = uri;
        // 刷新失败返回 null，避免调用方拿旧地址再重试一次。
        return uri;
      } catch (_) {
        return null;
      } finally {
        _refreshing = null;
      }
    }();
    _refreshing = future;
    return future;
  }

  Future<String> _loadPlaylist(Uri uri, {int masterDepth = 0}) async {
    final response = await _client
        .get(uri, headers: {..._headers, 'Accept-Encoding': 'identity'})
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw StateError('playlist HTTP ${response.statusCode}');
    }
    final text = utf8
        .decode(response.bodyBytes, allowMalformed: true)
        .replaceFirst('\uFEFF', '');
    if (!text.trimLeft().startsWith('#EXTM3U')) {
      throw StateError('not an HLS playlist');
    }

    final lines = const LineSplitter().convert(text);
    if (masterDepth < 2 && text.contains('#EXT-X-STREAM-INF')) {
      // 主清单提供多个码率变体时与 StreamResolver 一致，选择 BANDWIDTH 最高的一路。
      Uri? best;
      var bestBandwidth = -1;
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
        for (var j = i + 1; j < lines.length; j++) {
          final candidate = lines[j].trim();
          if (candidate.isEmpty) continue;
          if (candidate.startsWith('#')) break;
          final match = _bandwidthPattern.firstMatch(line);
          final bandwidth = int.tryParse(match?.group(1) ?? '') ?? 0;
          if (bandwidth > bestBandwidth) {
            bestBandwidth = bandwidth;
            best = uri.resolve(candidate);
          }
          break;
        }
      }
      if (best != null) {
        return _loadPlaylist(best, masterDepth: masterDepth + 1);
      }
    }

    final output = StringBuffer();
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#EXT-X-KEY')) {
        final match = _methodPattern.firstMatch(line);
        final method = match?.group(1)?.toUpperCase();
        if (method != null && !_allowedKeyMethods.contains(method)) {
          // 无法识别的加密方式（如 SM4-CBC）不能交给播放器，否则只会黑屏。
          // 调用方应先用 [playlistHasUnsupportedDrm] 拦截并给出明确提示。
          continue;
        }
      }
      if (line.startsWith('#')) {
        output.writeln(
          line.replaceAllMapped(_uriAttribute, (match) {
            final value = match.group(1)!;
            if (value.startsWith('data:')) return match.group(0)!;
            return 'URI="${uri.resolve(value)}"';
          }),
        );
      } else {
        output.writeln(uri.resolve(line).toString());
      }
    }
    return output.toString();
  }
}
