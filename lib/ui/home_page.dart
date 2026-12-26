import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import 'channel_style.dart';
import 'theme.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.onBrowseAll,
    required this.onBrowseGroup,
    required this.onOpenChannel,
  });

  final VoidCallback onBrowseAll;
  final ValueChanged<ChannelGroup> onBrowseGroup;
  final ValueChanged<Channel> onOpenChannel;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _featuredIds = ['cctv1', 'hnws', 'jsws', 'cctv5'];
  static const _popularIds = [
    'cctv1',
    'cctv5',
    'cctv13',
    'hnws',
    'jsws',
    'zjws',
    'dfws',
    'gdws',
  ];

  final PageController _heroController = PageController(viewportFraction: 0.93);
  int _heroPage = 0;

  @override
  void dispose() {
    _heroController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final channel = await showChannelSearch(context);
    if (!mounted || channel == null) return;
    widget.onOpenChannel(channel);
  }

  /// 按给定 id 顺序挑选频道；内置表变更导致部分 id 缺失时用其它频道补齐。
  List<Channel> _pickChannels(AppState app, List<String> ids) {
    final picked = ids.map(app.channelById).whereType<Channel>().toList();
    if (picked.length >= ids.length) return picked;
    final seen = picked.map((c) => c.id).toSet();
    for (final channel in app.allChannels) {
      if (picked.length >= ids.length) break;
      if (seen.add(channel.id)) picked.add(channel);
    }
    return picked;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppStateScope.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final horizontal = wide ? 36.0 : 18.0;
    final featured = _pickChannels(app, _featuredIds);
    final popular = _pickChannels(app, _popularIds);
    final recent = app.recentChannels.take(8).toList(growable: false);
    final heroHeight = wide ? 272.0 : 206.0;

    return Column(
      children: [
        AppTopBar(brand: true, title: '流光电视', onSearch: _search, wide: wide),
        Expanded(
          child: ListView(
            padding: EdgeInsets.only(bottom: 30, top: wide ? 2 : 0),
            children: [
              SizedBox(
                height: heroHeight,
                child: PageView.builder(
                  controller: _heroController,
                  onPageChanged: (index) => setState(() => _heroPage = index),
                  itemCount: featured.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: _HeroCard(
                      channel: featured[index],
                      wide: wide,
                      onPlay: () => widget.onOpenChannel(featured[index]),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < featured.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _heroPage ? 22 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == _heroPage
                            ? AppColors.primary
                            : Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                ],
              ),
              SizedBox(height: wide ? 34 : 26),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontal),
                child: SectionHeader(
                  title: '热门直播',
                  subtitle: '此刻正在播出的精选频道',
                  actionLabel: '全部频道',
                  onAction: widget.onBrowseAll,
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontal),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: popular.length,
                  gridDelegate: channelGridDelegate(
                    maxCrossAxisExtent: wide ? 280 : 215,
                    aspectRatio: wide ? 1.62 : 1.48,
                    spacing: wide ? 16 : 12,
                  ),
                  itemBuilder: (context, index) => ChannelCard(
                    channel: popular[index],
                    onTap: () => widget.onOpenChannel(popular[index]),
                  ),
                ),
              ),
              if (recent.isNotEmpty) ...[
                SizedBox(height: wide ? 34 : 26),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: horizontal),
                  child: const SectionHeader(
                    title: '继续观看',
                    subtitle: '回到刚才的频道',
                  ),
                ),
                SizedBox(
                  height: 86,
                  child: ListView.separated(
                    padding: EdgeInsets.symmetric(horizontal: horizontal),
                    scrollDirection: Axis.horizontal,
                    itemCount: recent.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) => SizedBox(
                      width: 220,
                      child: _RecentTile(
                        channel: recent[index],
                        onTap: () => widget.onOpenChannel(recent[index]),
                      ),
                    ),
                  ),
                ),
              ],
              SizedBox(height: wide ? 34 : 26),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontal),
                child: const SectionHeader(
                  title: '按分类逛',
                  subtitle: '央视、卫视与地方频道，一站看齐',
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontal),
                child: Row(
                  children: [
                    Expanded(
                      child: _CategoryTile(
                        group: ChannelGroup.cctv,
                        count: app.countFor(ChannelGroup.cctv),
                        icon: Icons.flag_rounded,
                        colors: const [Color(0xFFFF4B57), Color(0xFFFF7B4A)],
                        onTap: () => widget.onBrowseGroup(ChannelGroup.cctv),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _CategoryTile(
                        group: ChannelGroup.satellite,
                        count: app.countFor(ChannelGroup.satellite),
                        icon: Icons.auto_awesome_rounded,
                        colors: const [Color(0xFF6C59F5), Color(0xFFA268F5)],
                        onTap: () =>
                            widget.onBrowseGroup(ChannelGroup.satellite),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _CategoryTile(
                        group: ChannelGroup.local,
                        count: app.countFor(ChannelGroup.local),
                        icon: Icons.location_on_rounded,
                        colors: const [Color(0xFF1389B8), Color(0xFF25B6A3)],
                        onTap: () => widget.onBrowseGroup(ChannelGroup.local),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontal),
                child: Text(
                  '流光电视 · GleamTV  |  所有数据仅保存在本机',
                  style: TextStyle(
                    color: AppColors.faint.withValues(alpha: 0.85),
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.channel,
    required this.wide,
    required this.onPlay,
  });

  final Channel channel;
  final bool wide;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final colors = channelGradient(channel);
    final mark = channelMark(channel);
    final markFont = wide
        ? (mark.length >= 3 ? 116.0 : 206.0)
        : (mark.length >= 3 ? 84.0 : 150.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(wide ? 28 : 24),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
            ),
          ),
          Positioned(
            right: -64,
            top: -80,
            child: Container(
              width: wide ? 300 : 220,
              height: wide ? 300 : 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.10),
              ),
            ),
          ),
          Positioned(
            right: wide ? 80 : 12,
            top: wide ? -16 : -4,
            child: Text(
              mark,
              style: TextStyle(
                fontSize: markFont,
                height: 1,
                fontWeight: FontWeight.w900,
                color: Colors.white.withValues(alpha: 0.18),
                letterSpacing: -10,
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Colors.black.withValues(alpha: 0.38),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.85],
              ),
            ),
          ),
          Positioned(
            left: wide ? 34 : 22,
            right: wide ? 330 : 16,
            top: wide ? 28 : 20,
            bottom: wide ? 26 : 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _LiveDot(),
                      SizedBox(width: 6),
                      Text(
                        '正在直播',
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: wide ? 16 : 12),
                Text(
                  channel.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: wide ? 37 : 26,
                    height: 1.12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    shadows: const [
                      Shadow(
                        color: Colors.black26,
                        blurRadius: 10,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  channelTagline(channel),
                  maxLines: wide ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.82),
                    fontSize: wide ? 14 : 12.5,
                    height: 1.35,
                  ),
                ),
                const Spacer(),
                AccentButton(label: '立即观看', onPressed: onPlay, compact: !wide),
              ],
            ),
          ),
          Positioned(
            right: wide ? 32 : 16,
            bottom: wide ? 28 : 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${channel.sourceLabel} · ${channel.qualityLabel}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: const BoxDecoration(
        color: AppColors.green,
        shape: BoxShape.circle,
      ),
    );
  }
}

class _RecentTile extends StatelessWidget {
  const _RecentTile({required this.channel, required this.onTap});

  final Channel channel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ChannelBadge(channel: channel, size: 44),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      channel.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '继续观看',
                      style: TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.play_arrow_rounded,
                size: 20,
                color: AppColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryTile extends StatefulWidget {
  const _CategoryTile({
    required this.group,
    required this.count,
    required this.icon,
    required this.colors,
    required this.onTap,
  });

  final ChannelGroup group;
  final int count;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  State<_CategoryTile> createState() => _CategoryTileState();
}

class _CategoryTileState extends State<_CategoryTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _focused ? 1.035 : 1,
      duration: const Duration(milliseconds: 140),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 96,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: widget.colors,
          ),
          border: Border.all(
            color: _focused ? Colors.white : Colors.transparent,
            width: 2,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              children: [
                Positioned(
                  right: -8,
                  bottom: -18,
                  child: Icon(
                    widget.icon,
                    size: 86,
                    color: Colors.white.withValues(alpha: 0.13),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 13, 8, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.group.label,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${widget.count} 个频道',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
