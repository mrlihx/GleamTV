import 'dart:convert';

import 'models.dart';

/// 解析内置频道表。
List<Channel> parseBuiltInChannels(String source) {
  final decoded = jsonDecode(source) as Map<String, dynamic>;
  final list = decoded['channels'] as List<dynamic>;
  return list
      .map((e) => Channel.fromJson(e as Map<String, dynamic>, builtIn: true))
      .toList(growable: false);
}
