import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'live_manifest_gateway.dart';
import 'models.dart';
import 'ysp_ckey.dart';
import 'ysp_live_ckey.dart';
import 'ysp_live_info.dart';

class StreamException implements Exception {
  StreamException(this.message, {this.details});

  final String message;
  final String? details;

  @override
  String toString() => details == null ? message : '$message（$details）';
}

class _DrmUnsupported implements Exception {
  const _DrmUnsupported();
}

class ResolvedStream {
  const ResolvedStream({
    required this.url,
    required this.headers,
    this.dispose,
  });

  final String url;
  final Map<String, String> headers;

  /// 释放该线路持有的本机资源（例如清单网关）；普通直链为 null。
  final Future<void> Function()? dispose;
}

/// 将内置/自定义频道解析为播放器能够直接请求的 HLS 地址。
///
/// 央视频道默认走纯 Dart 实现的 liveinfo 主线路（支持直播、回看与时移）；
/// 江苏台走荔枝 TV 的短时签名；直连与自定义源直接返回。
/// 所有签名都在本地计算，不依赖任何原生库或自建后端。
class StreamResolver {
  StreamResolver({http.Client? client, YspLiveCKeyProvider? yspCKey})
    : _client = client ?? http.Client() {
    final liveCKey = YspLiveCKey();
    _yspLive = YspLiveInfo(
      client: _client,
      ckeyProvider:
          yspCKey ??
          (ts, cnlid, guid) async => liveCKey.generate(ts, cnlid, guid),
    );
  }

  final http.Client _client;
  late final YspLiveInfo _yspLive;

  static const Duration _timeout = Duration(seconds: 8);
  static final RegExp _bandwidthPattern = RegExp(
    r'BANDWIDTH=(\d+)',
    caseSensitive: false,
  );

  static const Map<String, String> _yspApiHeaders = {
    'User-Agent': 'qqlive',
    'Accept': 'application/json',
    'Accept-Encoding': 'identity',
  };

  static const Map<String, String> _yspPlaylistHeaders = {
    'User-Agent': 'qqlive',
    'Referer': 'https://live.cctv.cn/',
    'Accept': 'application/vnd.apple.mpegurl,application/json,*/*',
    'Accept-Encoding': 'identity',
  };

  static const Map<String, String> _jstvHeaders = {
    'Referer': 'https://live.jstv.com/',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    'Accept': '*/*',
  };

  static const Map<String, String> _directHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
  };

  // 荔枝 TV 当前轮换后的 KEY。
  static const String _jstvKey = '7cSrbhisZe2tF3N3ZGPN';

  // fqw000/CCTV 的 BK cKey 实现所带参数（MIT）。
  static const String _yspPlatform = '4330403';
  static const String _yspAppVer = 'V8.22.1035.3031';
  static const String _yspSdtFrom = 'v3021';
  static final String _yspH264 = base64.encode(
    utf8.encode('H(30:1080,60:1080|30:1080,60:1080)'),
  );

  Future<ResolvedStream> resolve(
    Channel channel, {
    int? playbackTime,
    int? endTime,
  }) {
    if (playbackTime != null && channel.source != ChannelSource.ysp) {
      return Future.error(StreamException('该频道暂不支持回看'));
    }
    return switch (channel.source) {
      ChannelSource.ysp => _resolveYsp(
        channel,
        playbackTime: playbackTime,
        endTime: endTime,
      ),
      ChannelSource.jstv => _resolveJstv(channel),
      ChannelSource.direct || ChannelSource.m3u => _resolveDirect(channel),
    };
  }

  Future<ResolvedStream> _resolveDirect(Channel channel) async {
    final uri = Uri.tryParse(channel.streamId.trim());
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw StreamException('这个频道没有有效的播放地址');
    }
    return ResolvedStream(
      url: channel.streamId.trim(),
      headers: _directHeaders,
    );
  }

  Future<ResolvedStream> _resolveJstv(Channel channel) async {
    if (channel.streamId.isEmpty) {
      throw StreamException('缺少荔枝 TV 频道编号');
    }
    final startedAt = DateTime.now();
    var lastError = '';
    for (var attempt = 0; attempt < 3; attempt++) {
      if (attempt > 0) {
        if (DateTime.now().difference(startedAt) >
            const Duration(seconds: 14)) {
          break;
        }
        await Future<void>.delayed(Duration(milliseconds: 240 * attempt));
      }
      try {
        final sec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final txTime = (sec & 0xffffffff).toRadixString(16).padLeft(8, '0');
        final txSecret = md5
            .convert(utf8.encode('$_jstvKey${channel.streamId}$txTime'))
            .toString();
        final path = channel.path.isEmpty ? '/applive/' : channel.path;
        final uri = Uri.https(
          'litchi-play-encrypted-site.jstv.com',
          '$path${channel.streamId}.m3u8',
          {'txSecret': txSecret, 'txTime': txTime},
        );
        final result = await _followPlaylist(uri, _jstvHeaders);
        return ResolvedStream(url: result.url, headers: _jstvHeaders);
      } catch (error) {
        lastError = _shortError(error);
      }
    }
    throw StreamException('荔枝 TV 线路暂时不可用，请稍后重试', details: lastError);
  }

  Future<ResolvedStream> _resolveYsp(
    Channel channel, {
    int? playbackTime,
    int? endTime,
  }) async {
    if (channel.cnlid.isEmpty || channel.pid.isEmpty) {
      throw StreamException('缺少央视频道参数');
    }
    final bkCnlid = channel.bkCnlid.isEmpty ? channel.cnlid : channel.bkCnlid;
    var liveError = '';
    var drmBlocked = false;

    // 优先走 liveinfo + 纯 Dart cKey 主线路（支持直播、回看与时移）；失败时再落到 BK 线路。
    try {
      final live = await _yspLive.resolve(
        channel,
        playbackTime: playbackTime,
        endTime: endTime,
      );
      if (live != null) {
        if (playlistHasUnsupportedDrm(live.playlist)) {
          // 例如 CCTV-16(4K) 的回看清单是 METHOD=SM4-CBC 的 DRM 密文分片，
          // 没有授权密钥无法在本地解密；直接提示，避免播放器黑屏卡住。
          drmBlocked = true;
          throw const _DrmUnsupported();
        }
        final gateway = LiveManifestGateway(
          initialUpstream: live.playUrl,
          headers: live.headers,
          refresh: () async {
            try {
              return (await _yspLive.resolve(
                channel,
                playbackTime: playbackTime,
                endTime: endTime,
              ))?.playUrl;
            } catch (_) {
              return null;
            }
          },
        );
        try {
          final localUri = await gateway.start();
          return ResolvedStream(
            url: localUri.toString(),
            headers: live.headers,
            dispose: gateway.close,
          );
        } catch (error) {
          await gateway.close();
          liveError = '清单网关启动失败：${_shortError(error)}';
        }
      }
    } catch (error) {
      liveError = _shortError(error);
    }

    if (drmBlocked) {
      throw StreamException(
        playbackTime != null ? '该频道回看受版权保护，暂不支持回看，请切回直播观看' : '该频道受版权保护，暂时无法播放',
      );
    }

    // 回看 / 时移只能走 liveinfo 的 playbacktime；BK 明文线路没有该参数。
    if (playbackTime != null) {
      throw StreamException(
        '回看线路暂时不可用，请稍后重试或切回直播',
        details: liveError.isEmpty ? null : liveError,
      );
    }

    final startedAt = DateTime.now();
    var lastError = '';
    for (var attempt = 0; attempt < 5; attempt++) {
      if (attempt > 0) {
        // 403 或超时可能是暂时的，但迟迟不返回会让换台体验很差，因此给整个解析过程设一个总预算。
        if (DateTime.now().difference(startedAt) >
            const Duration(seconds: 16)) {
          break;
        }
        await Future<void>.delayed(Duration(milliseconds: 180 * attempt));
      }
      try {
        final ck = generateYspCKey(bkCnlid);
        final query = <String, String>{
          'atime': '120',
          'livepid': channel.pid,
          'cnlid': bkCnlid,
          'appVer': _yspAppVer,
          'app_version': '300090',
          'caplv': '1',
          'cmd': '2',
          'defn': 'fhd',
          'device': 'iPhone',
          'encryptVer': '4.2',
          'getpreviewinfo': '0',
          'hevclv': '0',
          'lang': 'zh-Hans_CN',
          'livequeue': '0',
          'logintype': '1',
          'nettype': '1',
          'newnettype': '1',
          'newplatform': _yspPlatform,
          'platform': _yspPlatform,
          'sdtfrom': _yspSdtFrom,
          'spacode': '23',
          'spaudio': '1',
          'spdemuxer': '6',
          'spdrm': '2',
          'spdynamicrange': '1',
          'spflv': '1',
          'spflvaudio': '1',
          'sphdrfps': '60',
          'sphttps': '1',
          'spvcode': _yspH264,
          'spvideo': '4',
          'stream': '1',
          'system': '1',
          'sysver': 'ios18.2.1',
          'uhd_flag': '0',
          'cKey': ck.value,
          'guid': ck.guid,
          'fntick': '${ck.ts}',
          'flowid': ck.flowId,
        };

        final response = await _client
            .get(
              Uri.https('bkliveinfo.ysp.cctv.cn', '/', query),
              headers: _yspApiHeaders,
            )
            .timeout(_timeout);
        if (response.statusCode != 200) {
          lastError = 'HTTP ${response.statusCode}';
          continue;
        }

        final decoded = jsonDecode(
          utf8.decode(response.bodyBytes, allowMalformed: true),
        );
        if (decoded is! Map<String, dynamic>) {
          lastError = '接口返回格式异常';
          continue;
        }
        final code = int.tryParse('${decoded['iretcode'] ?? ''}') ?? -1;
        if (code != 0) {
          lastError = 'iretcode=$code ${decoded['errinfo'] ?? ''}'.trim();
          continue;
        }

        final candidates = _yspCandidates(decoded);
        if (candidates.isEmpty) {
          lastError = '没有可用线路';
          continue;
        }

        for (final candidate in candidates.take(4)) {
          if (DateTime.now().difference(startedAt) >
              const Duration(seconds: 18)) {
            break;
          }
          try {
            final result = await _followPlaylist(
              candidate,
              _yspPlaylistHeaders,
            );
            return ResolvedStream(
              url: result.url,
              headers: _yspPlaylistHeaders,
            );
          } catch (error) {
            lastError = _shortError(error);
          }
        }
      } catch (error) {
        lastError = _shortError(error);
      }
    }
    final details = [liveError, lastError].where((e) => e.isNotEmpty).join('；');
    throw StreamException(
      '央视频道暂时无法连接，请稍后重试',
      details: details.isEmpty ? null : details,
    );
  }

  List<Uri> _yspCandidates(Map<String, dynamic> response) {
    final raw = <String>[];
    final primary = response['playurl'];
    if (primary is String && primary.trim().isNotEmpty) raw.add(primary.trim());

    final backup =
        response['backurl_list'] ??
        response['backurlList'] ??
        response['backurl'];
    if (backup is List) {
      for (final item in backup) {
        if (item is String) {
          raw.add(item);
        } else if (item is Map) {
          final value = item['url'] ?? item['playurl'];
          if (value is String) raw.add(value);
        }
      }
    } else if (backup is String) {
      raw.addAll(
        RegExp(r'[;,]').allMatches(backup).isEmpty
            ? [backup]
            : backup.split(RegExp(r'[;,](?=https?://)')),
      );
    }

    final seen = <String>{};
    final uris = <Uri>[];
    for (final value in raw) {
      final uri = Uri.tryParse(value.trim());
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        continue;
      }
      if (!uri.host.endsWith('.cctv.cn') && uri.host != 'cctv.cn') continue;
      if (seen.add(uri.toString())) uris.add(uri);
    }
    uris.sort((a, b) {
      final aBk = a.host.startsWith('bklive-') ? 0 : 1;
      final bBk = b.host.startsWith('bklive-') ? 0 : 1;
      return aBk.compareTo(bBk);
    });
    return uris;
  }

  Future<({String url, String playlist})> _followPlaylist(
    Uri uri,
    Map<String, String> headers, {
    int depth = 0,
  }) async {
    final response = await _client.get(uri, headers: headers).timeout(_timeout);
    if (response.statusCode != 200) {
      throw StreamException('HTTP ${response.statusCode}');
    }
    final text = utf8
        .decode(response.bodyBytes, allowMalformed: true)
        .replaceFirst('\uFEFF', '');
    if (!text.contains('#EXTM3U')) {
      throw StreamException('上游返回的不是 HLS 清单');
    }

    if (depth < 2 && text.contains('#EXT-X-STREAM-INF')) {
      final lines = const LineSplitter()
          .convert(text)
          .map((e) => e.trim())
          .toList();
      // 主清单可能提供多个码率变体，选择 BANDWIDTH 最高的一路。
      Uri? best;
      var bestBandwidth = -1;
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
        for (var j = i + 1; j < lines.length; j++) {
          final candidate = lines[j];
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
        return _followPlaylist(best, headers, depth: depth + 1);
      }
    }

    if (!text.contains('#EXTINF')) {
      throw StreamException('HLS 清单暂时没有媒体分片');
    }
    return (url: uri.toString(), playlist: text);
  }

  void close() => _client.close();

  static String _shortError(Object error) {
    final text = error.toString().replaceAll(RegExp(r'\s+'), ' ');
    return text.length > 180 ? '${text.substring(0, 180)}…' : text;
  }
}
