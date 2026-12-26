import 'models.dart';

final RegExp _attributePattern = RegExp(r'([\w-]+)="([^"]*)"');
final RegExp _qualitySuffix = RegExp(r'\s*\(\d{3,4}[pP]\)\s*$');

/// 一个足够宽容的 M3U 解析器：接受常见的 `#EXTINF` + URL 对，
/// 忽略其余标签，并把播放清单全部归入“自定义”分组。
List<Channel> parseM3uChannels(String text, {required String idPrefix}) {
  final channels = <Channel>[];
  String? pendingName;
  var sourceIndex = 0;
  final lines = text.replaceFirst('\uFEFF', '').split(RegExp(r'\r?\n'));

  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;

    if (line.toUpperCase().startsWith('#EXTINF')) {
      final comma = line.indexOf(',');
      var name = comma >= 0 ? line.substring(comma + 1).trim() : '';
      if (name.isEmpty) {
        final attrs = <String, String>{};
        for (final m in _attributePattern.allMatches(line)) {
          attrs[m.group(1)!.toLowerCase()] = m.group(2)!;
        }
        name = attrs['tvg-name'] ?? '';
      }
      final cleanName = name.replaceAll(_qualitySuffix, '').trim();
      pendingName = cleanName.isEmpty ? 'IPTV' : cleanName;
      continue;
    }

    if (line.startsWith('#')) continue;
    final uri = Uri.tryParse(line);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      pendingName = null;
      continue;
    }
    if (pendingName == null) continue;

    channels.add(
      Channel(
        id: '${idPrefix}_$sourceIndex',
        name: pendingName,
        group: ChannelGroup.custom,
        source: ChannelSource.m3u,
        streamId: line,
      ),
    );
    sourceIndex++;
    pendingName = null;
  }
  return channels;
}

bool looksLikeM3uUrl(String input) {
  final value = input.trim();
  if (value.contains('#EXTINF') || value.contains('\n')) return false;
  final uri = Uri.tryParse(value);
  return uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
}
