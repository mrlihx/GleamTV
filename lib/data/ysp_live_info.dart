// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'models.dart';

/// 安卓端 cKey 提供器；tsSec 与请求的 fntick 必须一致。
typedef YspLiveCKeyProvider = Future<String?> Function(
  int tsSec,
  String cnlid,
  String guid,
);

class YspLiveUnavailable implements Exception {
  const YspLiveUnavailable();
}

class YspLiveException implements Exception {
  YspLiveException(this.message);

  final String message;

  @override
  String toString() => message;
}

class YspLiveResult {
  const YspLiveResult({
    required this.playUrl,
    required this.playlist,
    required this.headers,
  });

  final Uri playUrl;
  final String playlist;
  final Map<String, String> headers;
}

/// 央视频 Android liveinfo 取流链路（liveinfo + 纯 Dart cKey，Android / iOS 共用）。
///
/// 核心步骤：
/// 1. 用与 fntick 同秒的 cKey 请求 `liveinfo.ysp.cctv.cn`；
/// 2. 只接受返回的 HLS 清单，且首个分片必须真正可下载；
/// 3. 真直播 CDN 被拒时，退回 10 秒时移的 playback CDN 再试；
/// 4. 回看 / 时移按指定 playbacktime 起播，回看额外追加 endtime。
class YspLiveInfo {
  YspLiveInfo({
    required http.Client client,
    required YspLiveCKeyProvider ckeyProvider,
  }) : _client = client,
       _ckeyProvider = ckeyProvider;

  static const String _apiHost = 'liveinfo.ysp.cctv.cn';
  static const String _guid = 'd52f43994a5275899641d65e5b0d6e5a';
  static const String _platform = '4330303';
  static const String _ckeyVer = 'V8.26.1034.0171';
  static const int _maxAttempts = 3;
  static const int _liveShiftSeconds = 10;
  static const int _minRequestGapMs = 900;

  static const String _spvcode =
      'MSgzMDoyMTYwLDYwOjIxNjAsOTA6MTQ0MCwxMjA6MTQ0MHwzMDoyMTYwLDYwOjIxNjAsOTA6MTQ0MCwxMjA6MTQ0MCk7'
      'MigzMDoxNDQwLDYwOjEwODAsOTA6NzIwLDEyMDo3MjB8MzA6MTQ0MCw2MDoxMDgwLDkwOjcyMCwxMjA6NzIwKQ==';

  static const String _estid =
      'zg+Ym3rNTnD6DWvhotJfotqgIWJ4Ihv5ouS3Ht1hDVeVyxYbTsD6Htm5HtDjIhAjHai=';

  static const String _chromeUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/150.0.0.0 Safari/537.36';

  static const Map<String, String> _base = {
    'spacode': '23',
    'app_version': '305030',
    'spwm': '2',
    'hevclv': '26',
    'platform': _platform,
    'sdtfrom': 'v5028',
    'stream': '3',
    'sphttps': '0',
    'spdynamicrange': '1',
    'refer_pageId': 'page_tv_500102',
    'wxopenid': '',
    'spdemuxer': '14',
    'spvcode': _spvcode,
    'sphdrfps': '60',
    'qq': '',
    'defnsrc': '3',
    'estid': _estid,
    'appVer': _ckeyVer,
    'defn': 'auto',
    'encryptVer': '4.2',
    'spdrm': '2',
    'pageId': 'page_tv_500102',
    'newnettype': '1',
    'spflvaudio': '1',
    'adjust': '1',
    'vip_status': '0',
    'spflv': '1',
    'uhd_flag': '4',
    'cmd': '2',
    'otype': 'json',
    'caplv': '1',
  };

  final http.Client _client;
  final YspLiveCKeyProvider _ckeyProvider;
  final Random _random = Random.secure();
  static DateTime? _lastRequestAt;
  String? _lastError;

  Map<String, String> get playerHeaders => const {
    'User-Agent': _chromeUa,
    'Accept': '*/*',
    'Origin': 'https://yangshipin.cn',
    'Referer': 'https://yangshipin.cn/',
    'Accept-Language': 'zh-CN,zh;q=0.9,en-US;q=0.8,en;q=0.7',
    'UID': _guid,
  };

  /// 返回 null 仅表示“没有可用的 cKey”，调用方应回落到 BK 线路。
  /// 有 cKey 但上游失败时会抛出 [YspLiveException]。
  Future<YspLiveResult?> resolve(
    Channel channel, {
    int? playbackTime,
    int? endTime,
  }) async {
    if (channel.cnlid.isEmpty || channel.pid.isEmpty) return null;
    if (playbackTime != null) {
      // 回看 / 时移：从指定秒级时刻起播。不能用 10 秒时移兜底，否则会跳到错误时间。
      final replay = await _tryAt(channel, playbackTime, endTime: endTime);
      if (replay != null) return replay;
      throw YspLiveException(_lastError ?? '回看线路暂时不可用');
    }
    try {
      final live = await _tryAt(channel, null);
      if (live != null) return live;
      final liveError = _lastError;

      // 真直播 CDN 被拒时，按原版逻辑改用 10 秒时移线路（明文 playback CDN）。
      final shiftTime =
          (DateTime.now().millisecondsSinceEpoch ~/ 1000) - _liveShiftSeconds;
      final shifted = await _tryAt(channel, shiftTime);
      if (shifted != null) return shifted;
      if (liveError != null) _lastError = liveError;
      throw YspLiveException(_lastError ?? '央视频道暂时无法连接');
    } on YspLiveUnavailable {
      return null;
    }
  }

  Future<YspLiveResult?> _tryAt(
    Channel channel,
    int? playbackTime, {
    int? endTime,
  }) async {
    try {
      final info = await _requestPlayInfo(
        channel,
        playbackTime,
        endTime: endTime,
      );
      if (info == null) return null;
      final playlist = await _probePlayable(info);
      return YspLiveResult(
        playUrl: info,
        playlist: playlist,
        headers: playerHeaders,
      );
    } on YspLiveUnavailable {
      rethrow;
    } on YspLiveException catch (error) {
      _lastError = error.message;
      return null;
    } catch (error) {
      _lastError = '央视频道暂时无法连接（$error）';
      return null;
    }
  }

  Future<Uri?> _requestPlayInfo(
    Channel channel,
    int? playbackTime, {
    int? endTime,
  }) async {
    for (var attempt = 0; attempt < _maxAttempts; attempt++) {
      if (attempt == 0) {
        await _waitForRequestSlot();
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final nowSec = nowMs ~/ 1000;
      final ckey = await _ckeyProvider(nowSec, channel.cnlid, _guid);
      if (ckey == null || ckey.isEmpty) {
        throw const YspLiveUnavailable();
      }

      final query = <String, String>{
        ..._base,
        // 原版会在 BASE 之后覆盖 defn：默认 Config.defn = fhd。
        // BK 使用 auto，但 Android liveinfo 链路必须显式传 fhd，否则拿到的地址会 403。
        'defn': 'fhd',
        'cKey': ckey,
        'fntick': '$nowSec',
        'guid': _guid,
        'cnlid': channel.cnlid,
        'livepid': channel.pid,
        'randnum': _random.nextDouble().toStringAsFixed(16),
        'flowid': '${_uuidV4()}${nowMs}_$_platform',
      };
      if (playbackTime != null) query['playbacktime'] = '$playbackTime';

      late http.Response response;
      try {
        response = await _client
            .get(
              Uri.https(_apiHost, '/', query),
              headers: const {
                'User-Agent': 'qqlive',
                'UID': _guid,
                'Accept-Encoding': 'identity',
              },
            )
            .timeout(const Duration(seconds: 12));
      } catch (error) {
        throw YspLiveException('央视频道取流失败（$error）');
      }
      if (response.statusCode != 200) {
        throw YspLiveException('央视频道取流失败（HTTP ${response.statusCode}）');
      }

      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      if (decoded is! Map<String, dynamic>) {
        throw YspLiveException('央视频道接口返回格式异常');
      }
      final code = _asInt(decoded['iretcode'], -1);
      if (code == 32 || code == 12) {
        if (attempt < _maxAttempts - 1) continue;
        _lastError = (decoded['errinfo']?.toString().trim().isNotEmpty ?? false)
            ? decoded['errinfo'].toString().trim()
            : '央视频道权限验证失败（iretcode=$code）';
        return null;
      }
      if (code != 0) {
        final reason = decoded['errinfo']?.toString().trim() ?? '';
        _lastError = reason.isNotEmpty ? reason : '央视频道取流失败（iretcode=$code）';
        return null;
      }

      final data = decoded['data'] is Map ? decoded['data'] as Map : decoded;
      var play =
          (data['playurl']?.toString() ?? decoded['playurl']?.toString() ?? '')
              .replaceAll('\\u0026', '&')
              .trim();
      if (play.isEmpty) {
        _lastError = '央视频道没有返回播放地址';
        return null;
      }
      // 回看时给清单 URL 追加 endtime：服务端会返回整段 VOD 清单（带 ENDLIST），
      // 而不是只有几片的滚动窗口。时移（没有 endTime）不追加，否则播到终点会跳回直播。
      if (playbackTime != null &&
          endTime != null &&
          endTime > playbackTime + 5 &&
          !play.toLowerCase().contains('endtime=')) {
        play = '$play${play.contains('?') ? '&' : '?'}endtime=$endTime';
      }
      final uri = Uri.tryParse(play);
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        _lastError = '央视频道返回了无效的播放地址';
        return null;
      }
      return uri;
    }
    return null;
  }

  Future<String> _probePlayable(Uri playUri) async {
    final response = await _client
        .get(playUri, headers: playerHeaders)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw YspLiveException('播放地址不可用（CDN HTTP ${response.statusCode}）');
    }
    final playlist = utf8
        .decode(response.bodyBytes, allowMalformed: true)
        .replaceFirst('\uFEFF', '');
    if (!playlist.contains('#EXTM3U')) {
      throw YspLiveException('播放地址不可用（不是 HLS 清单）');
    }

    String? segmentLine;
    for (final raw in const LineSplitter().convert(playlist)) {
      final line = raw.trim();
      if (line.isNotEmpty && !line.startsWith('#')) {
        segmentLine = line;
        break;
      }
    }
    if (segmentLine == null) {
      throw YspLiveException('播放地址不可用（清单里没有分片）');
    }
    final segmentUri = playUri.resolve(segmentLine);
    late http.Response segment;
    try {
      segment = await _client
          .get(segmentUri, headers: {...playerHeaders, 'Range': 'bytes=0-2047'})
          .timeout(const Duration(seconds: 10));
    } catch (error) {
      throw YspLiveException('播放地址不可用（分片请求失败：$error）');
    }
    if ((segment.statusCode != 200 && segment.statusCode != 206) ||
        segment.bodyBytes.isEmpty) {
      throw YspLiveException('播放地址不可用（首个分片 HTTP ${segment.statusCode}）');
    }
    return playlist;
  }

  static Future<void> _waitForRequestSlot() async {
    final now = DateTime.now();
    final last = _lastRequestAt;
    if (last != null) {
      final wait = _minRequestGapMs - now.difference(last).inMilliseconds;
      if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
    }
    _lastRequestAt = DateTime.now();
  }

  static int _asInt(Object? value, int fallback) {
    if (value is int) return value;
    return int.tryParse('$value') ?? fallback;
  }

  String _uuidV4() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
