enum ChannelSource { ysp, jstv, direct, m3u }

extension ChannelSourceLabel on ChannelSource {
  String get label => switch (this) {
    ChannelSource.ysp => '央视频',
    ChannelSource.jstv => '荔枝 TV',
    ChannelSource.direct => '地方直连',
    ChannelSource.m3u => '自定义源',
  };
}

enum ChannelGroup { cctv, satellite, local, custom }

extension ChannelGroupLabel on ChannelGroup {
  String get label => switch (this) {
    ChannelGroup.cctv => '央视',
    ChannelGroup.satellite => '卫视',
    ChannelGroup.local => '地方',
    ChannelGroup.custom => '自定义',
  };
}

class Channel {
  const Channel({
    required this.id,
    required this.name,
    required this.group,
    required this.source,
    this.pid = '',
    this.cnlid = '',
    this.bkCnlid = '',
    this.streamId = '',
    this.path = '',
    this.quality = 'HD',
    this.builtIn = false,
  });

  final String id;
  final String name;
  final ChannelGroup group;
  final ChannelSource source;

  /// 央视频直播频道编号（livepid）。
  final String pid;

  /// 央视频 Android liveinfo 链路使用的频道编号。
  final String cnlid;

  /// 央视频 BK 备份线路使用的频道编号（部分频道与 [cnlid] 不同）。
  final String bkCnlid;

  /// 江苏台 streamId，或直连/自定义源的 URL。
  final String streamId;

  /// 江苏台路径前缀。
  final String path;

  final String quality;
  final bool builtIn;

  String get sourceLabel => source.label;

  String get qualityLabel => quality == '4K' ? '4K 超清' : '高清直播';

  factory Channel.fromJson(Map<String, dynamic> json, {bool builtIn = false}) {
    final sourceName = (json['source'] as String?) ?? 'direct';
    final groupName = (json['group'] as String?) ?? 'custom';
    return Channel(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '未命名频道',
      group: ChannelGroup.values.firstWhere(
        (g) => g.name == groupName,
        orElse: () => ChannelGroup.custom,
      ),
      source: ChannelSource.values.firstWhere(
        (s) => s.name == sourceName,
        orElse: () => ChannelSource.direct,
      ),
      pid: (json['pid'] as String?) ?? '',
      cnlid: (json['cnlid'] as String?) ?? '',
      bkCnlid: (json['bkCnlid'] as String?) ?? '',
      streamId: (json['streamId'] as String?) ?? '',
      path: (json['path'] as String?) ?? '',
      quality: (json['quality'] as String?) ?? 'HD',
      builtIn: builtIn || json['builtIn'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'group': group.name,
    'source': source.name,
    'pid': pid,
    'cnlid': cnlid,
    'bkCnlid': bkCnlid,
    'streamId': streamId,
    'path': path,
    'quality': quality,
    'builtIn': builtIn,
  };
}
