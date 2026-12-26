import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../data/models.dart';
import 'channel_logo_assets.dart';
import 'channel_style.dart';
import 'theme.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 36, this.showWordmark = true});

  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.29);
    final mark = Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: 0.8,
        ),
      ),
      child: Image.asset(
        'assets/branding/app_icon_256.png',
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
      ),
    );
    if (!showWordmark) return mark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: size * 0.3),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '流光电视',
              style: TextStyle(
                fontSize: size * 0.55,
                height: 1.05,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'LIVE · 此刻开场',
              style: TextStyle(
                fontSize: 9.5,
                height: 1,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
                color: AppColors.muted.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class SoftIconButton extends StatefulWidget {
  const SoftIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 44,
    this.iconSize = 22,
    this.foregroundColor = AppColors.text,
    this.background,
    this.focusNode,
    this.autofocus = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double iconSize;
  final Color foregroundColor;
  final Color? background;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<SoftIconButton> createState() => _SoftIconButtonState();
}

class _SoftIconButtonState extends State<SoftIconButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final button = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: _focused
            ? AppColors.surfaceHigh
            : (widget.background ?? AppColors.surface.withValues(alpha: 0.86)),
        borderRadius: BorderRadius.circular(widget.size * 0.32),
        border: Border.all(
          color: _focused ? Colors.white : Colors.white.withValues(alpha: 0.07),
          width: _focused ? 1.6 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          onTap: widget.onPressed,
          onFocusChange: (value) => setState(() => _focused = value),
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(widget.size * 0.32),
          ),
          child: Icon(
            widget.icon,
            size: widget.iconSize,
            color: widget.foregroundColor,
          ),
        ),
      ),
    );
    if (widget.tooltip == null) return button;
    return Tooltip(message: widget.tooltip!, child: button);
  }
}

class AppTopBar extends StatelessWidget {
  const AppTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.brand = false,
    this.onSearch,
    this.wide = false,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final bool brand;
  final VoidCallback? onSearch;
  final bool wide;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        wide ? 36 : 18,
        wide ? 28 : 10,
        wide ? 36 : 18,
        wide ? 18 : 8,
      ),
      child: Row(
        children: [
          Expanded(
            child: brand
                ? const Align(
                    alignment: Alignment.centerLeft,
                    child: AppLogo(size: 38),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      if (subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            subtitle!,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: AppColors.muted),
                          ),
                        ),
                    ],
                  ),
          ),
          if (trailing != null) ...[trailing!, const SizedBox(width: 10)],
          if (onSearch != null)
            SoftIconButton(
              icon: Icons.search_rounded,
              tooltip: '搜索频道',
              onPressed: onSearch,
            ),
        ],
      ),
    );
  }
}

class ChannelBadge extends StatelessWidget {
  const ChannelBadge({super.key, required this.channel, this.size = 38});

  final Channel channel;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (channelLogoIds.contains(channel.id)) {
      // 有本地台标时优先显示电视台徽标，保持与字标一致的圆角容器。
      return Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.08),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.29),
          color: const Color(0x1A0B1020),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Image.asset(
          'assets/data/channel_logos/${channel.id}.png',
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => _channelBadgeMark(channel, size),
        ),
      );
    }
    return _channelBadgeMark(channel, size);
  }
}

Widget _channelBadgeMark(Channel channel, double size) {
  final mark = channelMark(channel);
  final fontSize = mark.length >= 3 ? size * 0.34 : size * 0.46;
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * 0.29),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: channelGradient(channel),
      ),
    ),
    alignment: Alignment.center,
    child: Text(
      mark,
      maxLines: 1,
      style: TextStyle(
        color: Colors.white,
        fontSize: fontSize,
        fontWeight: FontWeight.w900,
        letterSpacing: -0.6,
        height: 1,
      ),
    ),
  );
}

SliverGridDelegateWithMaxCrossAxisExtent channelGridDelegate({
  required double maxCrossAxisExtent,
  double aspectRatio = 1.52,
  double spacing = 14,
}) {
  return SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: maxCrossAxisExtent,
    mainAxisSpacing: spacing,
    crossAxisSpacing: spacing,
    childAspectRatio: aspectRatio,
  );
}

class ChannelCard extends StatefulWidget {
  const ChannelCard({
    super.key,
    required this.channel,
    required this.onTap,
    this.autofocus = false,
    this.focusNode,
  });

  final Channel channel;
  final VoidCallback onTap;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  State<ChannelCard> createState() => _ChannelCardState();
}

class _ChannelCardState extends State<ChannelCard> {
  static const Duration _longPressSelect = Duration(milliseconds: 450);

  bool _focused = false;
  Timer? _selectTimer;
  bool _selectLongFired = false;

  @override
  void dispose() {
    _selectTimer?.cancel();
    super.dispose();
  }

  /// 遥控器 / 键盘的确认键：短按播放；长按切换收藏。
  /// 自己消费按键，避免长按触发 InkWell 默认的立即激活。
  KeyEventResult _handleSelectKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final isSelect =
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.gameButtonA ||
        key == LogicalKeyboardKey.space;
    if (!isSelect) return KeyEventResult.ignored;
    if (event is KeyRepeatEvent) return KeyEventResult.handled;
    if (event is KeyDownEvent) {
      _selectLongFired = false;
      _selectTimer?.cancel();
      _selectTimer = Timer(_longPressSelect, () {
        _selectTimer = null;
        if (!mounted) return;
        _selectLongFired = true;
        AppStateScope.read(context).toggleFavorite(widget.channel.id);
        unawaited(HapticFeedback.selectionClick());
      });
      return KeyEventResult.handled;
    }
    if (event is KeyUpEvent) {
      _selectTimer?.cancel();
      _selectTimer = null;
      final longFired = _selectLongFired;
      _selectLongFired = false;
      if (!longFired) widget.onTap();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final channel = widget.channel;
    final app = AppStateScope.of(context);
    final favorite = app.isFavorite(channel.id);
    final colors = channelGradient(channel);
    final mark = channelMark(channel);
    final markSize = mark.length >= 3 ? 46.0 : 72.0;

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _handleSelectKey,
      child: AnimatedScale(
        scale: _focused ? 1.035 : 1,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(21),
            border: Border.all(
              color: _focused ? Colors.white : Colors.transparent,
              width: 2,
            ),
            boxShadow: [
              if (_focused)
                BoxShadow(
                  color: colors.first.withValues(alpha: 0.38),
                  blurRadius: 26,
                  spreadRadius: 1,
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                focusNode: widget.focusNode,
                autofocus: widget.autofocus,
                onTap: widget.onTap,
                onFocusChange: (value) => setState(() => _focused = value),
                focusColor: Colors.transparent,
                hoverColor: Colors.transparent,
                splashColor: Colors.white.withValues(alpha: 0.1),
                highlightColor: Colors.white.withValues(alpha: 0.04),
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
                      right: -30,
                      top: -42,
                      child: Container(
                        width: 128,
                        height: 128,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 10,
                      top: 8,
                      child: Text(
                        mark,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.16),
                          fontSize: markSize,
                          height: 1,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -4,
                        ),
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Color(0x08000000),
                            Color(0xB8000000),
                          ],
                          stops: [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 11,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.24),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: const BoxDecoration(
                                color: AppColors.green,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              channel.quality == '4K' ? '4K 超清' : '直播',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Semantics(
                        button: true,
                        label: favorite
                            ? '取消收藏 ${channel.name}'
                            : '收藏 ${channel.name}',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => app.toggleFavorite(channel.id),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              favorite
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              size: 20,
                              color: favorite
                                  ? AppColors.gold
                                  : Colors.white.withValues(alpha: 0.82),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 13,
                      right: 13,
                      bottom: 11,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            channel.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              shadows: [
                                Shadow(
                                  color: Colors.black45,
                                  blurRadius: 8,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '正在直播 · ${channel.sourceLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.2,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.76),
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
        ),
      ),
    );
  }
}

class AccentButton extends StatefulWidget {
  const AccentButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.play_arrow_rounded,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData icon;
  final bool compact;

  @override
  State<AccentButton> createState() => _AccentButtonState();
}

class _AccentButtonState extends State<AccentButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return AnimatedScale(
      scale: _focused ? 1.045 : 1,
      duration: const Duration(milliseconds: 140),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
            colors: [AppColors.primary, AppColors.primaryWarm],
          ),
          border: Border.all(
            color: _focused ? Colors.white : Colors.transparent,
            width: 2,
          ),
          boxShadow: _focused
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.38),
                    blurRadius: 22,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onPressed,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 18 : 24,
                vertical: widget.compact ? 11 : 14,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    widget.icon,
                    size: widget.compact ? 18 : 21,
                    color: enabled ? Colors.white : Colors.white54,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: widget.compact ? 13 : 15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                      color: enabled ? Colors.white : Colors.white54,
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

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      subtitle!,
                      style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                    ),
                  ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.muted,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                minimumSize: const Size(0, 36),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(actionLabel!),
                  const Icon(Icons.chevron_right_rounded, size: 17),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.surface,
              border: Border.all(color: AppColors.stroke),
            ),
            child: Icon(icon, size: 34, color: AppColors.muted),
          ),
          const SizedBox(height: 22),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              message,
              style: const TextStyle(color: AppColors.muted, height: 1.6),
              textAlign: TextAlign.center,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 22),
            AccentButton(
              label: actionLabel!,
              onPressed: onAction,
              icon: Icons.explore_rounded,
              compact: true,
            ),
          ],
        ],
      ),
    );
  }
}

Future<Channel?> showChannelSearch(BuildContext context) {
  final channels = AppStateScope.read(context).allChannels;
  return showDialog<Channel>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    builder: (_) => _ChannelSearchDialog(channels: channels),
  );
}

class _ChannelSearchDialog extends StatefulWidget {
  const _ChannelSearchDialog({required this.channels});

  final List<Channel> channels;

  @override
  State<_ChannelSearchDialog> createState() => _ChannelSearchDialogState();
}

class _ChannelSearchDialogState extends State<_ChannelSearchDialog> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final results = query.isEmpty
        ? widget.channels
        : widget.channels
              .where(
                (c) =>
                    c.name.toLowerCase().contains(query) ||
                    c.sourceLabel.toLowerCase().contains(query),
              )
              .toList();
    final visible = results.take(60).toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 660),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      autofocus: true,
                      onChanged: (value) => setState(() => _query = value),
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(
                        hintText: '搜索频道，例如 CCTV-5、湖南卫视',
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: AppColors.muted,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SoftIconButton(
                    icon: Icons.close_rounded,
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (results.length > visible.length)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                  child: Text(
                    '仅显示前 ${visible.length} 个结果，可输入关键字缩小范围',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.faint,
                    ),
                  ),
                ),
              Flexible(
                child: visible.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 52),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.tv_off_rounded,
                              size: 38,
                              color: AppColors.faint,
                            ),
                            SizedBox(height: 12),
                            Text(
                              '没有找到这个频道',
                              style: TextStyle(color: AppColors.muted),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(bottom: 8),
                        itemCount: visible.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 4),
                        itemBuilder: (context, index) {
                          final channel = visible[index];
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => Navigator.of(context).pop(channel),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 9,
                                ),
                                child: Row(
                                  children: [
                                    ChannelBadge(channel: channel, size: 40),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            channel.name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14.5,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${channel.group.label} · ${channel.sourceLabel} · ${channel.qualityLabel}',
                                            style: const TextStyle(
                                              color: AppColors.muted,
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.play_circle_outline_rounded,
                                      color: AppColors.muted,
                                      size: 22,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
