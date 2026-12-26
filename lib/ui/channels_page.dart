import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../data/models.dart';
import 'player_page.dart';
import 'theme.dart';
import 'widgets.dart';

class ChannelsPage extends StatelessWidget {
  const ChannelsPage({
    super.key,
    required this.groupFilter,
    required this.onGroupChanged,
    required this.onOpenSettings,
  });

  final ChannelGroup? groupFilter;
  final ValueChanged<ChannelGroup?> onGroupChanged;
  final VoidCallback onOpenSettings;

  Future<void> _search(BuildContext context) async {
    final channel = await showChannelSearch(context);
    if (!context.mounted || channel == null) return;
    openPlayer(context, channel);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppStateScope.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final all = app.allChannels;
    final channels = groupFilter == null
        ? all
        : all.where((c) => c.group == groupFilter).toList(growable: false);
    final filters = <({ChannelGroup? group, String label, int count})>[
      (group: null, label: '全部', count: all.length),
      (
        group: ChannelGroup.cctv,
        label: '央视',
        count: app.countFor(ChannelGroup.cctv),
      ),
      (
        group: ChannelGroup.satellite,
        label: '卫视',
        count: app.countFor(ChannelGroup.satellite),
      ),
      (
        group: ChannelGroup.local,
        label: '地方',
        count: app.countFor(ChannelGroup.local),
      ),
      (
        group: ChannelGroup.custom,
        label: '自定义',
        count: app.countFor(ChannelGroup.custom),
      ),
    ];

    return Column(
      children: [
        AppTopBar(
          title: '频道',
          subtitle:
              '内置 ${app.builtInChannels.length} 个 · 自定义 ${app.customChannels.length} 个',
          onSearch: () => _search(context),
          wide: wide,
        ),
        SizedBox(
          height: 42,
          child: ListView.separated(
            padding: EdgeInsets.symmetric(horizontal: wide ? 36 : 18),
            scrollDirection: Axis.horizontal,
            itemCount: filters.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final filter = filters[index];
              return _GroupChip(
                label: filter.label,
                count: filter.count,
                selected: groupFilter == filter.group,
                onTap: () => onGroupChanged(filter.group),
              );
            },
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (channels.isEmpty) {
                return SingleChildScrollView(
                  child: EmptyState(
                    icon: Icons.playlist_add_rounded,
                    title: '这里还没有频道',
                    message: '粘贴 M3U 文本或填写订阅地址，就能把喜欢的直播源加进来。',
                    actionLabel: '去导入 M3U 源',
                    onAction: onOpenSettings,
                  ),
                );
              }
              final horizontal = wide ? 36.0 : 18.0;
              final maxExtent = constraints.maxWidth >= 980
                  ? 280.0
                  : (constraints.maxWidth >= 640 ? 236.0 : 210.0);
              final compact = constraints.maxWidth < 460;
              return GridView.builder(
                padding: EdgeInsets.fromLTRB(horizontal, 10, horizontal, 28),
                itemCount: channels.length,
                gridDelegate: channelGridDelegate(
                  maxCrossAxisExtent: maxExtent,
                  aspectRatio: compact ? 1.46 : 1.58,
                  spacing: compact ? 12 : 15,
                ),
                itemBuilder: (context, index) => ChannelCard(
                  channel: channels[index],
                  onTap: () => openPlayer(context, channels[index]),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _GroupChip extends StatefulWidget {
  const _GroupChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_GroupChip> createState() => _GroupChipState();
}

class _GroupChipState extends State<_GroupChip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: selected ? AppColors.primary : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _focused
              ? Colors.white
              : (selected ? AppColors.primary : AppColors.stroke),
          width: _focused ? 1.8 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (value) => setState(() => _focused = value),
          borderRadius: BorderRadius.circular(13),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: widget.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : AppColors.text,
                    ),
                  ),
                  TextSpan(
                    text: '  ${widget.count}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? Colors.white.withValues(alpha: 0.78)
                          : AppColors.faint,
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
