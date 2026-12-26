import 'dart:async';

import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import 'player_page.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'widgets.dart';

/// 电视端入口：打开后立即播放上次成功观看的频道，返回后展示电视家式频道墙。
class TvRootPage extends StatefulWidget {
  const TvRootPage({super.key});

  @override
  State<TvRootPage> createState() => _TvRootPageState();
}

class _TvRootPageState extends State<TvRootPage> {
  final GlobalKey<_TvHomePageState> _homeKey = GlobalKey<_TvHomePageState>();
  bool _autoStartHandled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_autoStartHandled) return;
    _autoStartHandled = true;
    final last = AppStateScope.read(context).recentChannels.firstOrNull;
    if (last == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_autoStart(last));
    });
  }

  Future<void> _autoStart(Channel last) async {
    await openPlayer(context, last);
    if (!mounted) return;
    // 退出播放后让频道墙定位到刚才播放的频道。
    _homeKey.currentState?.showLastPlayed();
  }

  @override
  Widget build(BuildContext context) => TvHomePage(key: _homeKey);
}

class TvHomePage extends StatefulWidget {
  const TvHomePage({super.key});

  @override
  State<TvHomePage> createState() => _TvHomePageState();
}

class _TvHomePageState extends State<TvHomePage> {
  // 频道墙网格布局参数（滚动定位与 build 共用，避免两处常量不同步）。
  static const double _gridHorizontalPadding = 24;
  static const double _gridTopPadding = 10;
  static const double _gridSpacing = 18;
  static const double _gridAspectRatio = 1.62;

  static double _gridMaxExtent(double width) =>
      width >= 1500 ? 380 : (width >= 1000 ? 330 : 280);

  final ScrollController _scrollController = ScrollController();
  final FocusNode _cardFocus = FocusNode(debugLabel: 'tv-home-card');
  String _category = 'all';
  int? _focusIndex;
  double _gridWidth = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showLastPlayed();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _cardFocus.dispose();
    super.dispose();
  }

  /// 定位并聚焦到最近播放的频道（从播放页返回频道墙时调用）。
  void showLastPlayed() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_revealLastPlayed());
    });
  }

  Future<void> _revealLastPlayed() async {
    final app = AppStateScope.read(context);
    final last = app.recentChannels.firstOrNull;
    if (last == null) return;
    if (!_channelsFor(app).any((c) => c.id == last.id)) {
      if (!mounted) return;
      setState(() {
        _category = 'all';
        _focusIndex = null;
      });
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final channels = _channelsFor(app);
    final index = channels.indexWhere((c) => c.id == last.id);
    if (index < 0) return;
    if (_focusIndex != index) {
      // 先卸载旧焦点节点，再挂到新卡片上，避免同一个 FocusNode 同时被两个卡片使用。
      if (_focusIndex != null) {
        setState(() => _focusIndex = null);
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
      }
      setState(() => _focusIndex = index);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    _scrollToIndex(index);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (_cardFocus.context != null) {
      _cardFocus.requestFocus();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _cardFocus.context != null) _cardFocus.requestFocus();
      });
    }
  }

  void _scrollToIndex(int index) {
    if (!_scrollController.hasClients || _gridWidth <= 0) return;
    final maxExtent = _gridMaxExtent(_gridWidth);
    final crossAxisExtent = _gridWidth - _gridHorizontalPadding * 2;
    final columns = (crossAxisExtent / (maxExtent + _gridSpacing)).ceil().clamp(
      1,
      999,
    );
    final childCross =
        (crossAxisExtent - _gridSpacing * (columns - 1)) / columns;
    final childMain = childCross / _gridAspectRatio;
    final row = index ~/ columns;
    final target = (_gridTopPadding + row * (childMain + _gridSpacing)).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    if ((_scrollController.offset - target).abs() > 1) {
      _scrollController.jumpTo(target);
    }
  }

  Future<void> _play(Channel channel) async {
    await openPlayer(context, channel);
    if (mounted) showLastPlayed();
  }

  List<Channel> _channelsFor(AppState app) {
    return switch (_category) {
      'cctv' =>
        app.allChannels
            .where((c) => c.group == ChannelGroup.cctv)
            .toList(growable: false),
      'satellite' =>
        app.allChannels
            .where((c) => c.group == ChannelGroup.satellite)
            .toList(growable: false),
      'local' =>
        app.allChannels
            .where((c) => c.group == ChannelGroup.local)
            .toList(growable: false),
      'favorites' => app.favoriteChannels,
      'custom' => app.customChannels,
      _ => app.allChannels,
    };
  }

  void _openSettings() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const _TvSettingsScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppStateScope.of(context);
    final channels = _channelsFor(app);
    final tabs = <({String key, String label, int count})>[
      (key: 'all', label: '全部', count: app.allChannels.length),
      (key: 'cctv', label: '央视', count: app.countFor(ChannelGroup.cctv)),
      (
        key: 'satellite',
        label: '卫视',
        count: app.countFor(ChannelGroup.satellite),
      ),
      (key: 'local', label: '地方', count: app.countFor(ChannelGroup.local)),
      (key: 'favorites', label: '收藏', count: app.favoriteChannels.length),
      (key: 'custom', label: '自定义', count: app.customChannels.length),
    ];

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0D0D18), AppColors.bg],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              top: -220,
              right: -140,
              child: Container(
                width: 600,
                height: 600,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.primary.withValues(alpha: 0.11),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(26, 18, 24, 10),
                    child: Row(
                      children: [
                        const AppLogo(size: 42),
                        const Spacer(),
                        _TvPillButton(
                          icon: Icons.tune_rounded,
                          label: '设置',
                          onPressed: _openSettings,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 54,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      scrollDirection: Axis.horizontal,
                      itemCount: tabs.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final tab = tabs[index];
                        return _TvCategoryTab(
                          label: '${tab.label}  ${tab.count}',
                          selected: _category == tab.key,
                          onTap: () => setState(() {
                            _category = tab.key;
                            _focusIndex = null;
                          }),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: channels.isEmpty
                        ? SingleChildScrollView(
                            child: EmptyState(
                              icon: _category == 'favorites'
                                  ? Icons.star_border_rounded
                                  : Icons.live_tv_rounded,
                              title: _category == 'favorites'
                                  ? '还没有收藏频道'
                                  : '这里还没有频道',
                              message: _category == 'favorites'
                                  ? '在播放页点亮收藏后，常看的频道会出现在这里。'
                                  : '当前分类暂无可用频道。',
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              _gridWidth = constraints.maxWidth;
                              return GridView.builder(
                                controller: _scrollController,
                                padding: const EdgeInsets.fromLTRB(
                                  _gridHorizontalPadding,
                                  _gridTopPadding,
                                  _gridHorizontalPadding,
                                  _gridTopPadding,
                                ),
                                itemCount: channels.length,
                                gridDelegate: channelGridDelegate(
                                  maxCrossAxisExtent: _gridMaxExtent(
                                    constraints.maxWidth,
                                  ),
                                  aspectRatio: _gridAspectRatio,
                                  spacing: _gridSpacing,
                                ),
                                itemBuilder: (context, index) => ChannelCard(
                                  channel: channels[index],
                                  autofocus: index == 0 && _focusIndex == null,
                                  focusNode: index == _focusIndex
                                      ? _cardFocus
                                      : null,
                                  onTap: () =>
                                      unawaited(_play(channels[index])),
                                ),
                              );
                            },
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 6, 24, 14),
                    child: Text(
                      '方向键选择   ·   OK 播放   ·   长按 OK 收藏   ·   返回退出到频道墙   ·   播放时菜单键可打开频道列表',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.32),
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TvCategoryTab extends StatefulWidget {
  const _TvCategoryTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TvCategoryTab> createState() => _TvCategoryTabState();
}

class _TvCategoryTabState extends State<_TvCategoryTab> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _focused ? 1.04 : 1,
      duration: const Duration(milliseconds: 130),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          color: widget.selected
              ? AppColors.primary
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: _focused
                ? Colors.white
                : (widget.selected
                      ? AppColors.primary
                      : Colors.white.withValues(alpha: 0.12)),
            width: _focused ? 2 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              child: Text(
                widget.label,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: widget.selected
                      ? FontWeight.w800
                      : FontWeight.w600,
                  color: widget.selected
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.78),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TvPillButton extends StatefulWidget {
  const _TvPillButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  State<_TvPillButton> createState() => _TvPillButtonState();
}

class _TvPillButtonState extends State<_TvPillButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      decoration: BoxDecoration(
        color: _focused
            ? Colors.white.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _focused ? Colors.white : Colors.white.withValues(alpha: 0.13),
          width: _focused ? 1.8 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onPressed,
          onFocusChange: (value) => setState(() => _focused = value),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  widget.icon,
                  size: 19,
                  color: Colors.white.withValues(alpha: 0.86),
                ),
                const SizedBox(width: 7),
                Text(
                  widget.label,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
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

class _TvSettingsScreen extends StatelessWidget {
  const _TvSettingsScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 16, 26, 2),
              child: Row(
                children: [
                  SoftIconButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    iconSize: 18,
                    tooltip: '返回频道墙',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 14),
                  const AppLogo(size: 34),
                  const Spacer(),
                ],
              ),
            ),
            Expanded(
              child: SettingsPage(
                showTopBar: false,
                onBrowseChannels: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
