import 'package:flutter/material.dart';

import '../app_scope.dart';
import 'player_page.dart';
import 'widgets.dart';

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key, required this.onBrowseChannels});

  final VoidCallback onBrowseChannels;

  Future<void> _search(BuildContext context) async {
    final channel = await showChannelSearch(context);
    if (!context.mounted || channel == null) return;
    openPlayer(context, channel);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppStateScope.of(context);
    final favorites = app.favoriteChannels;
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return Column(
      children: [
        AppTopBar(
          title: '我的收藏',
          subtitle: favorites.isEmpty
              ? '把常看的频道收在这里'
              : '${favorites.length} 个常看频道',
          onSearch: () => _search(context),
          wide: wide,
        ),
        Expanded(
          child: favorites.isEmpty
              ? SingleChildScrollView(
                  child: EmptyState(
                    icon: Icons.star_border_rounded,
                    title: '还没有收藏频道',
                    message: '点击频道卡片右上角的星标，或在播放页点亮收藏，喜欢的频道就会出现在这里。',
                    actionLabel: '去逛频道',
                    onAction: onBrowseChannels,
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final horizontal = wide ? 36.0 : 18.0;
                    final maxExtent = constraints.maxWidth >= 980
                        ? 280.0
                        : (constraints.maxWidth >= 640 ? 236.0 : 210.0);
                    final compact = constraints.maxWidth < 460;
                    return GridView.builder(
                      padding: EdgeInsets.fromLTRB(
                        horizontal,
                        10,
                        horizontal,
                        28,
                      ),
                      itemCount: favorites.length,
                      gridDelegate: channelGridDelegate(
                        maxCrossAxisExtent: maxExtent,
                        aspectRatio: compact ? 1.46 : 1.58,
                        spacing: compact ? 12 : 15,
                      ),
                      itemBuilder: (context, index) => ChannelCard(
                        channel: favorites[index],
                        onTap: () => openPlayer(context, favorites[index]),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
