import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class EpgProgram {
  const EpgProgram({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.startHm,
    required this.endHm,
    required this.replayable,
  });

  final String id;
  final String title;
  final int start;
  final int end;
  final String startHm;
  final String endHm;
  final bool replayable;

  String get startLabel =>
      start > 0 ? _hm(start) : (startHm.isEmpty ? '--:--' : startHm);
  String get endLabel => end > 0 ? _hm(end) : (endHm.isEmpty ? '--:--' : endHm);

  static String _hm(int seconds) {
    final dt = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}

class EpgException implements Exception {
  EpgException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 节目单发起的回看 / 时移请求。
///
/// [isProgram] 为 true 时是已播节目回看：带 [end] 让服务端返回整段 VOD 清单；
/// 为 false 时是直播时移（从直播沿后退 5 分钟），不带结束时刻。
class EpgPlaybackRequest {
  const EpgPlaybackRequest({
    required this.start,
    this.end,
    this.isProgram = false,
  });

  final int start;
  final int? end;
  final bool isProgram;
}

/// 央视频节目单：protobuf 解码与回看请求模型。
class EpgService {
  EpgService._();
  static final EpgService shared = EpgService._();

  static const String _host = 'capi.yangshipin.cn';
  static const String _appId = '519748109';
  static const String _ua =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/150.0.0.0 Safari/537.36';

  final http.Client _client = http.Client();
  static const Duration _cacheTtl = Duration(minutes: 10);
  final Map<String, ({List<EpgProgram> programs, DateTime fetchedAt})> _cache =
      {};
  final Map<String, Future<List<EpgProgram>>> _inFlight = {};

  static String ymdOf(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}${day.month.toString().padLeft(2, '0')}${day.day.toString().padLeft(2, '0')}';

  Future<List<EpgProgram>> fetchDay(
    Channel channel,
    DateTime day, {
    bool force = false,
  }) {
    if (channel.source != ChannelSource.ysp || channel.pid.isEmpty) {
      return Future.value(const []);
    }
    final ymd = ymdOf(day);
    final key = '${channel.pid}:$ymd';
    if (!force) {
      final cached = _cache[key];
      if (cached != null &&
          DateTime.now().difference(cached.fetchedAt) < _cacheTtl) {
        return Future.value(cached.programs);
      }
      final pending = _inFlight[key];
      if (pending != null) return pending;
    }
    final future = _fetch(channel.pid, ymd, key);
    _inFlight[key] = future;
    void clearInFlight() {
      if (identical(_inFlight[key], future)) _inFlight.remove(key);
    }

    future.then<void>(
      (_) => clearInFlight(),
      onError: (Object _, StackTrace _) {
        clearInFlight();
      },
    );
    return future;
  }

  Future<List<EpgProgram>> _fetch(String pid, String ymd, String key) async {
    late http.Response response;
    try {
      response = await _client
          .get(
            Uri.https(_host, '/api/yspepg/program/$pid/$ymd'),
            headers: const {
              'User-Agent': _ua,
              'yspappid': _appId,
              'Accept': '*/*',
            },
          )
          .timeout(const Duration(seconds: 9));
    } catch (error) {
      throw EpgException('节目单请求失败：$error');
    }
    if (response.statusCode != 200) {
      throw EpgException('节目单服务返回 HTTP ${response.statusCode}');
    }
    final programs = parsePrograms(response.bodyBytes);
    final now = DateTime.now();
    // 顺手清掉过期条目，避免缓存无限增长。
    _cache.removeWhere(
      (_, entry) => now.difference(entry.fetchedAt) >= _cacheTtl,
    );
    _cache[key] = (programs: programs, fetchedAt: now);
    return programs;
  }

  /// 把 protobuf 字节解码为当天的节目列表；损坏字段会尽量跳过而不是整页失败。
  static List<EpgProgram> parsePrograms(List<int> data) {
    final out = <EpgProgram>[];
    var off = 0;
    while (off < data.length) {
      final tagResult = _readVarint(data, off);
      if (tagResult == null) break;
      final (tag, tagSize) = tagResult;
      if (tagSize <= 0) break;
      off += tagSize;
      final field = tag >> 3;
      final wire = tag & 7;
      if (wire == 0) {
        final skip = _readVarint(data, off);
        if (skip == null) break;
        off += skip.$2;
      } else if (wire == 2) {
        final lenResult = _readVarint(data, off);
        if (lenResult == null) break;
        final (lenValue, lenSize) = lenResult;
        off += lenSize;
        final len = lenValue;
        if (len < 0 || off + len > data.length) break;
        if (field == 2) {
          final item = _parseProgram(data.sublist(off, off + len));
          if (item != null) out.add(item);
        }
        off += len;
      } else if (wire == 1) {
        off += 8;
      } else if (wire == 5) {
        off += 4;
      } else {
        break;
      }
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    return out;
  }

  static EpgProgram? _parseProgram(List<int> data) {
    var id = '';
    var title = '';
    var start = 0;
    var end = 0;
    var startHm = '';
    var endHm = '';
    var replayFlag = '';
    var off = 0;
    while (off < data.length) {
      final tagResult = _readVarint(data, off);
      if (tagResult == null) break;
      final (tag, tagSize) = tagResult;
      if (tagSize <= 0) break;
      off += tagSize;
      final field = tag >> 3;
      final wire = tag & 7;
      if (wire == 0) {
        final valueResult = _readVarint(data, off);
        if (valueResult == null) break;
        final (value, size) = valueResult;
        off += size;
        if (field == 3) start = value;
        if (field == 4) end = value;
      } else if (wire == 2) {
        final lenResult = _readVarint(data, off);
        if (lenResult == null) break;
        final (lenValue, lenSize) = lenResult;
        off += lenSize;
        final len = lenValue;
        if (len < 0 || off + len > data.length) break;
        final text = utf8.decode(
          data.sublist(off, off + len),
          allowMalformed: true,
        );
        off += len;
        switch (field) {
          case 1:
            id = text;
          case 2:
            title = text;
          case 5:
            startHm = text;
          case 6:
            endHm = text;
          case 10:
            replayFlag = text;
        }
      } else if (wire == 1) {
        off += 8;
      } else if (wire == 5) {
        off += 4;
      } else {
        break;
      }
    }
    if (title.isEmpty) return null;
    return EpgProgram(
      id: id,
      title: title,
      start: start,
      end: end,
      startHm: startHm,
      endHm: endHm,
      replayable: replayFlag != '2',
    );
  }

  static (int, int)? _readVarint(List<int> bytes, int start) {
    var value = 0;
    var shift = 0;
    var index = start;
    while (index < bytes.length && shift <= 63) {
      final byte = bytes[index];
      value |= (byte & 0x7f) << shift;
      index++;
      if ((byte & 0x80) == 0) return (value, index - start);
      shift += 7;
    }
    return null;
  }
}
