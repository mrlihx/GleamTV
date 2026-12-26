import 'dart:async';

import 'package:flutter/material.dart';

import '../data/models.dart';
import 'channels_page.dart';
import 'favorites_page.dart';
import 'home_page.dart';
import 'orientation_controller.dart';
import 'player_page.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'widgets.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _index;
  late final PageController _pageController;
  ChannelGroup? _groupFilter;
  bool _baseOrientationInitialized = false;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, 3);
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_baseOrientationInitialized) return;
    _baseOrientationInitialized = true;
    final size = MediaQuery.sizeOf(context);
    unawaited(
      AppOrientation.applyBase(largeScreen: AppOrientation.isLargeScreen(size)),
    );
  }

  void _goTab(int index) {
    if (_index == index) return;
    setState(() => _index = index);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _pageController.jumpToPage(index);
    }
  }

  void _goChannels({ChannelGroup? group}) {
    if (_index == 1) {
      setState(() => _groupFilter = group);
      return;
    }
    setState(() => _groupFilter = group);
    _goTab(1);
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      HomePage(
        onBrowseAll: () => _goChannels(),
        onBrowseGroup: (group) => _goChannels(group: group),
        onOpenChannel: (channel) => openPlayer(context, channel),
      ),
      ChannelsPage(
        groupFilter: _groupFilter,
        onGroupChanged: (group) => setState(() => _groupFilter = group),
        onOpenSettings: () => _goTab(3),
      ),
      FavoritesPage(onBrowseChannels: () => _goChannels()),
      SettingsPage(onBrowseChannels: () => _goChannels()),
    ];

    const destinations = [
      _Destination(icon: Icons.home_rounded, label: '首页'),
      _Destination(icon: Icons.live_tv_rounded, label: '频道'),
      _Destination(icon: Icons.star_rounded, label: '收藏'),
      _Destination(icon: Icons.tune_rounded, label: '我的'),
    ];

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          final content = PageView(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            onPageChanged: (index) {
              if (_index != index) setState(() => _index = index);
            },
            children: [for (final page in pages) _KeepAlivePage(child: page)],
          );
          if (wide) {
            return SafeArea(
              child: Row(
                children: [
                  _SideBar(
                    index: _index,
                    destinations: destinations,
                    onSelected: (i) {
                      // 点侧边栏“频道”时回到全部分类（即使已经在频道页也要刷新筛选）。
                      if (i == 1) {
                        _goChannels();
                      } else {
                        _goTab(i);
                      }
                    },
                  ),
                  Expanded(child: _Atmosphere(child: content)),
                ],
              ),
            );
          }
          return SafeArea(
            bottom: false,
            child: _Atmosphere(
              child: Column(
                children: [
                  Expanded(child: content),
                  _BottomBar(
                    index: _index,
                    destinations: destinations,
                    onSelected: _goTab,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Destination {
  const _Destination({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

class _Atmosphere extends StatelessWidget {
  const _Atmosphere({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B0C15), AppColors.bg],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -180,
            right: -120,
            child: IgnorePointer(
              child: Container(
                width: 460,
                height: 460,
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
          ),
          Positioned(
            bottom: -220,
            left: -160,
            child: IgnorePointer(
              child: Container(
                width: 520,
                height: 520,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.violet.withValues(alpha: 0.10),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _SideBar extends StatelessWidget {
  const _SideBar({
    required this.index,
    required this.destinations,
    required this.onSelected,
  });

  final int index;
  final List<_Destination> destinations;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 104,
      decoration: BoxDecoration(
        color: const Color(0xFF090A11).withValues(alpha: 0.92),
        border: const Border(right: BorderSide(color: Color(0x162B2E42))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 26),
      child: Column(
        children: [
          const AppLogo(size: 42, showWordmark: false),
          const SizedBox(height: 9),
          const Text(
            '流光',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 42),
          for (var i = 0; i < destinations.length; i++) ...[
            _SideNavItem(
              destination: destinations[i],
              selected: index == i,
              autofocus: i == 0,
              onTap: () => onSelected(i),
            ),
            const SizedBox(height: 14),
          ],
          const Spacer(),
        ],
      ),
    );
  }
}

class _SideNavItem extends StatefulWidget {
  const _SideNavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
    this.autofocus = false,
  });

  final _Destination destination;
  final bool selected;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  State<_SideNavItem> createState() => _SideNavItemState();
}

class _SideNavItemState extends State<_SideNavItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return AnimatedScale(
      scale: _focused ? 1.05 : 1,
      duration: const Duration(milliseconds: 140),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 84,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: selected
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0x44FF4B57), Color(0x228B6BFF)],
                )
              : null,
          border: Border.all(
            color: _focused
                ? Colors.white
                : (selected
                      ? AppColors.primary.withValues(alpha: 0.55)
                      : Colors.transparent),
            width: _focused ? 1.8 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            autofocus: widget.autofocus,
            onTap: widget.onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    widget.destination.icon,
                    size: 26,
                    color: selected ? Colors.white : AppColors.muted,
                  ),
                  const SizedBox(height: 7),
                  Text(
                    widget.destination.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.index,
    required this.destinations,
    required this.onSelected,
  });

  final int index;
  final List<_Destination> destinations;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xFF0B0C14),
        border: Border(top: BorderSide(color: Color(0x1F2B2E42))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 61,
          child: Row(
            children: [
              for (var i = 0; i < destinations.length; i++)
                Expanded(
                  child: _BottomNavItem(
                    destination: destinations[i],
                    selected: index == i,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// PageView 会回收屏幕外的页面；这里让四个 Tab 的滚动位置与子状态始终保留。
class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.child});

  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _Destination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 42,
              height: 27,
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.primary.withValues(alpha: 0.14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                destination.icon,
                size: 22,
                color: selected ? AppColors.primary : AppColors.muted,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              destination.label,
              style: TextStyle(
                fontSize: 10.5,
                height: 1,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                color: selected ? AppColors.text : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
