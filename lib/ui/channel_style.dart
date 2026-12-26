import 'package:flutter/material.dart';

import '../data/models.dart';

const _palette = <List<Color>>[
  [Color(0xFFFF3B5C), Color(0xFFFF824D)],
  [Color(0xFF2563EB), Color(0xFF22B8E6)],
  [Color(0xFF6D4AFF), Color(0xFFD65BE8)],
  [Color(0xFF0B96D8), Color(0xFF3157E8)],
  [Color(0xFF0D9276), Color(0xFF50C878)],
  [Color(0xFFD97706), Color(0xFFFFAF3E)],
  [Color(0xFFCC2A78), Color(0xFFFF6D8D)],
  [Color(0xFF3D4DCC), Color(0xFF21A5C7)],
];

const _override = <String, List<Color>>{
  'cctv1': [Color(0xFFFF3B5C), Color(0xFFFF7548)],
  'cctv2': [Color(0xFF1E6BFF), Color(0xFF28C7E5)],
  'cctv5': [Color(0xFF0B92DB), Color(0xFF2856E8)],
  'cctv13': [Color(0xFFD81E3F), Color(0xFFFF6A3D)],
  'hnws': [Color(0xFFFF552E), Color(0xFFFFA62B)],
  'jsws': [Color(0xFF245CE6), Color(0xFF8A5CFF)],
  'zjws': [Color(0xFF0895C7), Color(0xFF3B64E8)],
  'dfws': [Color(0xFFEA3658), Color(0xFFFF7B63)],
  'gdws': [Color(0xFF0B9C8A), Color(0xFF27B9A7)],
  'cctv4k': [Color(0xFF6C43DC), Color(0xFFE958A2)],
};

List<Color> channelGradient(Channel channel) {
  final fixed = _override[channel.id];
  if (fixed != null) return fixed;
  var hash = 17;
  for (final code in channel.id.codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  return _palette[hash % _palette.length];
}

Color channelAccent(Channel channel) => channelGradient(channel).first;

/// 用于频道卡片的简短标识。只使用频道名本身，不包含外部台标资源。
String channelMark(Channel channel) {
  final raw = channel.name.trim();
  final upper = raw.toUpperCase();
  if (upper.startsWith('CCTV')) {
    var rest = raw.split(' ').first;
    rest = rest.replaceFirst(RegExp('^CCTV-?', caseSensitive: false), '');
    rest = rest.replaceAll(RegExp(r'\(.*?\)'), '').replaceAll('超高清', '');
    return rest.isEmpty ? 'C' : rest;
  }
  if (upper.startsWith('CGN')) return 'CGN';
  if (upper.startsWith('CGTN')) return 'CGTN';
  if (raw.startsWith('中国教育')) return '教育';
  final firstWord = raw
      .split(' ')
      .first
      .replaceAll(RegExp(r'\d+$'), '')
      .replaceAll('超高清', '');
  if (firstWord.contains('卫视') && firstWord.length >= 2) {
    return firstWord.substring(0, 2);
  }
  final cleaned = firstWord.replaceAll(RegExp(r'[\(（].*?[\)）]'), '');
  if (cleaned.isEmpty) return raw.isEmpty ? 'TV' : raw.substring(0, 1);
  return cleaned.length > 2 ? cleaned.substring(0, 2) : cleaned;
}

String channelTagline(Channel channel) {
  return switch (channel.id) {
    'cctv1' => '新闻与精品节目，全天候高清直播',
    'cctv5' => '体育赛事，第一时间现场见证',
    'cctv13' => '新闻频道，时刻掌握最新动态',
    'hnws' => '快乐中国，热门综艺与品质剧集',
    'jsws' => '幸福中国，品质节目全天相伴',
    'jsws4kpro' => '江苏卫视 4K 超清，细节尽显',
    'zjws' => '美好中国，蓝莓台精彩不断',
    _ => switch (channel.group) {
      ChannelGroup.cctv => '国家级频道，清晰流畅的直播体验',
      ChannelGroup.satellite => '热门卫视，精彩节目正在播出',
      ChannelGroup.local => '地方频道，发现身边的熟悉风景',
      ChannelGroup.custom => '来自你的自定义直播源',
    },
  };
}
