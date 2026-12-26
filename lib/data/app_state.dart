import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class AppState extends ChangeNotifier {
  AppState(this._prefs, {required this.builtInChannels});

  final SharedPreferences _prefs;
  final List<Channel> builtInChannels;

  static const _favoritesKey = 'favorites.v1';
  static const _recentsKey = 'recents.v1';
  static const _customKey = 'customChannels.v1';

  final Set<String> _favorites = {};
  final List<String> _recents = [];
  final List<Channel> _customChannels = [];
  bool _isTvDevice = false;
  List<Channel>? _allChannelsCache;
  Map<String, Channel>? _channelsByIdCache;
  Map<ChannelGroup, int>? _groupCountsCache;

  bool get isTvDevice => _isTvDevice;

  List<Channel> get customChannels => List.unmodifiable(_customChannels);

  List<Channel> get allChannels => _allChannelsCache ??= List.unmodifiable([
    ...builtInChannels,
    ..._customChannels,
  ]);

  void _invalidateCatalogCache() {
    _allChannelsCache = null;
    _channelsByIdCache = null;
    _groupCountsCache = null;
  }

  List<Channel> get favoriteChannels => allChannels
      .where((c) => _favorites.contains(c.id))
      .toList(growable: false);

  List<Channel> get recentChannels {
    final byId = {for (final c in allChannels) c.id: c};
    return _recents
        .map((id) => byId[id])
        .whereType<Channel>()
        .toList(growable: false);
  }

  int countFor(ChannelGroup group) {
    final counts = _groupCountsCache ??= () {
      final result = <ChannelGroup, int>{};
      for (final channel in allChannels) {
        result[channel.group] = (result[channel.group] ?? 0) + 1;
      }
      return result;
    }();
    return counts[group] ?? 0;
  }

  Future<void> load({bool detectDevice = true}) async {
    _favorites
      ..clear()
      ..addAll(_prefs.getStringList(_favoritesKey) ?? const []);
    _recents
      ..clear()
      ..addAll(_prefs.getStringList(_recentsKey) ?? const []);
    _customChannels.clear();
    final raw = _prefs.getString(_customKey);
    if (raw != null) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        _customChannels.addAll(
          list.map(
            (e) => Channel.fromJson(e as Map<String, dynamic>, builtIn: false),
          ),
        );
      } catch (_) {
        // 旧数据损坏时忽略，内置频道不受影响。
      }
    }
    _invalidateCatalogCache();
    _isTvDevice = detectDevice
        ? await _detectTvDevice().timeout(
            const Duration(milliseconds: 800),
            onTimeout: () => false,
          )
        : false;
    notifyListeners();
  }

  bool isFavorite(String id) => _favorites.contains(id);

  void toggleFavorite(String id) {
    if (!_favorites.add(id)) _favorites.remove(id);
    unawaited(_prefs.setStringList(_favoritesKey, _favorites.toList()));
    notifyListeners();
  }

  void recordRecent(String id) {
    if (!allChannels.any((c) => c.id == id)) return;
    _recents.remove(id);
    _recents.insert(0, id);
    if (_recents.length > 16) _recents.removeRange(16, _recents.length);
    unawaited(_prefs.setStringList(_recentsKey, List.of(_recents)));
    notifyListeners();
  }

  Channel? channelById(String id) {
    final byId = _channelsByIdCache ??= {
      for (final channel in allChannels) channel.id: channel,
    };
    return byId[id];
  }

  /// 新增自定义源，按 URL 去重；返回真正加入的频道数。
  int addCustomChannels(Iterable<Channel> incoming) {
    final knownUrls = {
      for (final c in _customChannels) c.streamId.toLowerCase(),
    };
    final usedIds = {for (final c in allChannels) c.id};
    var added = 0;
    for (final channel in incoming) {
      if (channel.streamId.isEmpty ||
          !knownUrls.add(channel.streamId.toLowerCase())) {
        continue;
      }
      var id = channel.id;
      var suffix = 1;
      while (!usedIds.add(id)) {
        id = '${channel.id}_${suffix++}';
      }
      _customChannels.add(
        Channel(
          id: id,
          name: channel.name,
          group: ChannelGroup.custom,
          source: ChannelSource.m3u,
          streamId: channel.streamId,
          quality: channel.quality,
        ),
      );
      added++;
    }
    if (added > 0) {
      _invalidateCatalogCache();
      unawaited(_persistCustomChannels());
      notifyListeners();
    }
    return added;
  }

  void clearCustomChannels() {
    if (_customChannels.isEmpty) return;
    final removedIds = _customChannels.map((c) => c.id).toSet();
    _customChannels.clear();
    _invalidateCatalogCache();
    _favorites.removeAll(removedIds);
    _recents.removeWhere(removedIds.contains);
    unawaited(_prefs.setStringList(_favoritesKey, _favorites.toList()));
    unawaited(_prefs.setStringList(_recentsKey, List.of(_recents)));
    unawaited(_persistCustomChannels());
    notifyListeners();
  }

  Future<void> _persistCustomChannels() => _prefs.setString(
    _customKey,
    jsonEncode(_customChannels.map((c) => c.toJson()).toList()),
  );

  static Future<bool> _detectTvDevice() async {
    // 仅用于在平板上验证电视端布局；正式构建不传这个 dart-define。
    if (const bool.fromEnvironment(
      'GLEAMTV_FORCE_TV',
      defaultValue: bool.fromEnvironment('LIUGUANG_FORCE_TV'),
    )) {
      return true;
    }
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      final features = info.systemFeatures;
      return features.contains('android.software.leanback') ||
          features.contains('android.hardware.type.television');
    } catch (_) {
      return false;
    }
  }
}
