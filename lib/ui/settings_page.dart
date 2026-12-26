import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../app_info.dart';
import '../app_scope.dart';
import '../data/app_state.dart';
import '../data/m3u_parser.dart';
import 'theme.dart';
import 'widgets.dart';

const String _repoUrl = 'https://github.com/mrlihx/GleamTV';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.onBrowseChannels,
    this.showTopBar = true,
  });

  final VoidCallback onBrowseChannels;
  final bool showTopBar;

  Future<void> _openImport(BuildContext context) async {
    final app = AppStateScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (_) => _ImportSourceDialog(appState: app, messenger: messenger),
    );
  }

  Future<void> _clearCustom(BuildContext context) async {
    final app = AppStateScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final count = app.customChannels.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空自定义源？'),
        content: Text('将移除 $count 个自定义频道，相关收藏和历史也会一起清理。内置频道不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    app.clearCustomChannels();
    messenger.showSnackBar(const SnackBar(content: Text('已清空自定义源')));
  }

  void _showLicenses(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('开源与使用说明'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: const SingleChildScrollView(
            child: Text(
              '本项目采用 GPL-3.0 许可发布。\n\n'
              '内置频道清单与 EPG 解码为本项目实现（纯 Dart，无原生库依赖）。\n\n'
              '央视频 BK 线路的 cKey 签名算法来自 fqw000/CCTV（MIT License），'
              'Copyright (c) 2026 CCTV H5E Research contributors。\n\n'
              '完整许可说明见项目根目录的 THIRD_PARTY_NOTICES.md。',
              style: TextStyle(
                height: 1.7,
                color: AppColors.muted,
                fontSize: 13.5,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppStateScope.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 900;

    final sources = _SourcesSection(
      app: app,
      onBrowseChannels: onBrowseChannels,
      onImport: () => _openImport(context),
      onClear: () => _clearCustom(context),
    );
    final about = _AboutSection(onShowLicenses: () => _showLicenses(context));

    return Column(
      children: [
        if (showTopBar) AppTopBar(title: '我的', wide: wide),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              wide ? 36.0 : 18.0,
              2,
              wide ? 36.0 : 18.0,
              32,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  children: [
                    const _ProfileHero(),
                    const SizedBox(height: 18),
                    sources,
                    const SizedBox(height: 18),
                    about,
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileHero extends StatelessWidget {
  const _ProfileHero();

  @override
  Widget build(BuildContext context) {
    final app = AppStateScope.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF28203F), Color(0xFF1D1D37), Color(0xFF171725)],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.085)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -54,
            top: -86,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary.withValues(alpha: 0.15),
              ),
            ),
          ),
          Positioned(
            right: 36,
            bottom: -92,
            child: Container(
              width: 210,
              height: 210,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.violet.withValues(alpha: 0.16),
              ),
            ),
          ),
          Positioned(
            right: 12,
            bottom: -36,
            child: Icon(
              Icons.play_circle_fill_rounded,
              size: 190,
              color: Colors.white.withValues(alpha: 0.035),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AppLogo(size: 54, showWordmark: false),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'GleamTV',
                            style: TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${AppInfo.versionLabel} · ${app.builtInChannels.length} 个内置频道',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.white.withValues(alpha: 0.62),
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 3,
            height: 17,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 9),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.1,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 11.5, color: AppColors.faint),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.84),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _SourcesSection extends StatelessWidget {
  const _SourcesSection({
    required this.app,
    required this.onBrowseChannels,
    required this.onImport,
    required this.onClear,
  });

  final AppState app;
  final VoidCallback onBrowseChannels;
  final VoidCallback onImport;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final customCount = app.customChannels.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeading(
          title: '频道库',
          subtitle: '内置 ${app.builtInChannels.length} 个 · 自定义 $customCount 个',
        ),
        _Panel(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 112,
                child: Row(
                  children: [
                    Expanded(
                      child: _SourceTile(
                        value: '${app.builtInChannels.length}',
                        label: '内置频道',
                        caption: '央视 · 卫视 · 地方',
                        icon: Icons.live_tv_rounded,
                        colors: const [
                          AppColors.primary,
                          AppColors.primaryWarm,
                        ],
                        onTap: onBrowseChannels,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SourceTile(
                        value: '$customCount',
                        label: '自定义源',
                        caption: customCount == 0
                            ? 'M3U 文本 / 订阅地址'
                            : '已从 M3U 导入',
                        icon: Icons.playlist_play_rounded,
                        colors: const [AppColors.violet, AppColors.cyan],
                        onTap: onImport,
                      ),
                    ),
                  ],
                ),
              ),
              if (customCount > 0) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: onClear,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.muted,
                    ),
                    child: const Text('清空自定义源'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SourceTile extends StatefulWidget {
  const _SourceTile({
    required this.value,
    required this.label,
    required this.caption,
    required this.icon,
    required this.colors,
    required this.onTap,
  });

  final String value;
  final String label;
  final String caption;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  State<_SourceTile> createState() => _SourceTileState();
}

class _SourceTileState extends State<_SourceTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _focused ? 1.025 : 1,
      duration: const Duration(milliseconds: 130),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              widget.colors.first.withValues(alpha: 0.26),
              widget.colors.last.withValues(alpha: 0.08),
            ],
          ),
          border: Border.all(
            color: _focused
                ? Colors.white
                : Colors.white.withValues(alpha: 0.08),
            width: _focused ? 1.6 : 1,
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
                  right: -12,
                  bottom: -26,
                  child: Icon(
                    widget.icon,
                    size: 96,
                    color: Colors.white.withValues(alpha: 0.065),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: widget.colors.first.withValues(
                                alpha: 0.24,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              widget.icon,
                              size: 17,
                              color: Colors.white,
                            ),
                          ),
                          const Spacer(),
                          Icon(
                            Icons.arrow_outward_rounded,
                            size: 15,
                            color: Colors.white.withValues(alpha: 0.38),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            widget.value,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              height: 1,
                              letterSpacing: -0.6,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text(
                                widget.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: Colors.white.withValues(alpha: 0.48),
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

class _AboutSection extends StatelessWidget {
  const _AboutSection({required this.onShowLicenses});

  final VoidCallback onShowLicenses;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeading(title: '关于'),
        _Panel(
          child: Column(
            children: [
              _InfoTile(
                icon: Icons.info_outline_rounded,
                iconColor: AppColors.cyan,
                title: '当前版本',
                subtitle: 'GleamTV',
                trailing: Text(
                  AppInfo.versionLabel,
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ),
              const _InsetDivider(),
              _InfoTile(
                icon: Icons.balance_rounded,
                iconColor: AppColors.violet,
                title: '开源许可',
                subtitle: 'GPL-3.0 · fqw000/CCTV (MIT)',
                onTap: onShowLicenses,
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.faint,
                ),
              ),
              const _InsetDivider(),
              _InfoTile(
                iconWidget: const _GithubIcon(size: 19),
                iconColor: AppColors.text,
                title: '开源仓库',
                subtitle: _repoUrl,
                onTap: () async {
                  var opened = false;
                  try {
                    opened = await launchUrl(
                      Uri.parse(_repoUrl),
                      mode: LaunchMode.externalApplication,
                    );
                  } catch (_) {
                    opened = false;
                  }
                  if (opened || !context.mounted) return;
                  await Clipboard.setData(const ClipboardData(text: _repoUrl));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('无法打开浏览器，已复制仓库地址')),
                  );
                },
                trailing: const Icon(
                  Icons.open_in_new_rounded,
                  color: AppColors.faint,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InsetDivider extends StatelessWidget {
  const _InsetDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 64, right: 16),
      child: Divider(color: Colors.white.withValues(alpha: 0.06), height: 1),
    );
  }
}

class _GithubIcon extends StatelessWidget {
  const _GithubIcon({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _GithubPainter(color: AppColors.text),
    );
  }
}

class _GithubPainter extends CustomPainter {
  const _GithubPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(12, 0.297)
      ..relativeCubicTo(-6.63, 0, -12, 5.373, -12, 12)
      ..relativeCubicTo(0, 5.303, 3.438, 9.8, 8.205, 11.385)
      ..relativeCubicTo(0.6, 0.113, 0.82, -0.258, 0.82, -0.577)
      ..relativeCubicTo(0, -0.285, -0.01, -1.04, -0.015, -2.04)
      ..relativeCubicTo(-3.338, 0.724, -4.042, -1.61, -4.042, -1.61)
      ..cubicTo(4.422, 18.07, 3.633, 17.7, 3.633, 17.7)
      ..relativeCubicTo(-1.087, -0.744, 0.084, -0.729, 0.084, -0.729)
      ..relativeCubicTo(1.205, 0.084, 1.838, 1.236, 1.838, 1.236)
      ..relativeCubicTo(1.07, 1.835, 2.809, 1.305, 3.495, 0.998)
      ..relativeCubicTo(0.108, -0.776, 0.417, -1.305, 0.76, -1.605)
      ..relativeCubicTo(-2.665, -0.3, -5.466, -1.332, -5.466, -5.93)
      ..relativeCubicTo(0, -1.31, 0.465, -2.38, 1.235, -3.22)
      ..relativeCubicTo(-0.135, -0.303, -0.54, -1.523, 0.105, -3.176)
      ..relativeCubicTo(0, 0, 1.005, -0.322, 3.3, 1.23)
      ..relativeCubicTo(0.96, -0.267, 1.98, -0.399, 3, -0.405)
      ..relativeCubicTo(1.02, 0.006, 2.04, 0.138, 3, 0.405)
      ..relativeCubicTo(2.28, -1.552, 3.285, -1.23, 3.285, -1.23)
      ..relativeCubicTo(0.645, 1.653, 0.24, 2.873, 0.12, 3.176)
      ..relativeCubicTo(0.765, 0.84, 1.23, 1.91, 1.23, 3.22)
      ..relativeCubicTo(0, 4.61, -2.805, 5.625, -5.475, 5.92)
      ..relativeCubicTo(0.42, 0.36, 0.81, 1.096, 0.81, 2.22)
      ..relativeCubicTo(0, 1.606, -0.015, 2.896, -0.015, 3.286)
      ..relativeCubicTo(0, 0.315, 0.21, 0.69, 0.825, 0.57)
      ..cubicTo(20.565, 22.092, 24, 17.592, 24, 12.297)
      ..relativeCubicTo(0, -6.627, -5.373, -12, -12, -12);
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GithubPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.icon,
    this.iconWidget,
    this.trailing,
    this.onTap,
  });

  final IconData? icon;
  final Widget? iconWidget;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(11),
            ),
            child: iconWidget ?? Icon(icon!, size: 19, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 10), trailing!],
        ],
      ),
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: content),
    );
  }
}

class _ImportSourceDialog extends StatefulWidget {
  const _ImportSourceDialog({required this.appState, required this.messenger});

  final AppState appState;
  final ScaffoldMessengerState messenger;

  @override
  State<_ImportSourceDialog> createState() => _ImportSourceDialogState();
}

class _ImportSourceDialogState extends State<_ImportSourceDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _isLink = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setMode(bool link) {
    if (_busy || _isLink == link) return;
    setState(() {
      _isLink = link;
      _error = null;
    });
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text;
    if (!mounted || text == null || text.trim().isEmpty) return;
    setState(() {
      _controller.text = text;
      _isLink = looksLikeM3uUrl(text);
      _error = null;
    });
  }

  Future<void> _import() async {
    final input = _controller.text.trim();
    if (input.isEmpty) {
      setState(() => _error = '请粘贴 M3U 文本，或填写 http(s) 订阅地址');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var text = input;
      if (looksLikeM3uUrl(input)) {
        final response = await http
            .get(
              Uri.parse(input),
              headers: const {
                'User-Agent':
                    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
                    '(KHTML, like Gecko) Chrome/150.0.0.0 Safari/537.36',
                'Accept': '*/*',
              },
            )
            .timeout(const Duration(seconds: 12));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw StateError('订阅地址返回 HTTP ${response.statusCode}');
        }
        text = utf8.decode(response.bodyBytes, allowMalformed: true);
      } else if (!input.contains('#EXTINF')) {
        throw StateError('没有找到 #EXTINF 行，请检查 M3U 文本或订阅地址');
      }
      final channels = parseM3uChannels(
        text,
        idPrefix: 'custom_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (channels.isEmpty) throw StateError('没有解析到可用的 http(s) 频道地址');
      if (!mounted) return;
      final added = widget.appState.addCustomChannels(channels);
      Navigator.of(context).pop();
      widget.messenger.showSnackBar(
        SnackBar(
          content: Text(added > 0 ? '已加入 $added 个自定义频道' : '没有新增频道（这个地址可能已导入）'),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is StateError ? error.message : '导入失败：$error';
      setState(() {
        _busy = false;
        _error = message;
      });
    }
  }

  InputDecoration _fieldDecoration({String? hint, IconData? prefixIcon}) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: AppColors.faint.withValues(alpha: 0.58),
        fontSize: 13,
        height: 1.5,
      ),
      prefixIcon: prefixIcon == null
          ? null
          : Icon(prefixIcon, size: 20, color: AppColors.muted),
      prefixIconConstraints: const BoxConstraints(minWidth: 42, minHeight: 20),
      filled: true,
      fillColor: Colors.black.withValues(alpha: 0.26),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: AppColors.primary.withValues(alpha: 0.65),
          width: 1.4,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1C2032), Color(0xFF10121C)],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 48,
                offset: const Offset(0, 22),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(15),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppColors.primary, AppColors.violet],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.22),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.playlist_add_rounded,
                        size: 23,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '添加自定义源',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'M3U 文本或订阅链接',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _ImportCloseButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.045),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ImportModeTab(
                          icon: Icons.link_rounded,
                          label: '订阅链接',
                          selected: _isLink,
                          onTap: () => _setMode(true),
                        ),
                      ),
                      Expanded(
                        child: _ImportModeTab(
                          icon: Icons.notes_rounded,
                          label: 'M3U 文本',
                          selected: !_isLink,
                          onTap: () => _setMode(false),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      _isLink ? '订阅地址' : 'M3U 文本',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _busy ? null : _pasteFromClipboard,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 30),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      icon: const Icon(Icons.content_paste_rounded, size: 15),
                      label: const Text('从剪贴板粘贴'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  child: _isLink
                      ? TextField(
                          key: const ValueKey('import-link'),
                          controller: _controller,
                          enabled: !_busy,
                          keyboardType: TextInputType.url,
                          textInputAction: TextInputAction.done,
                          autocorrect: false,
                          enableSuggestions: false,
                          style: const TextStyle(fontSize: 14.5, height: 1.35),
                          onSubmitted: (_) {
                            if (!_busy) _import();
                          },
                          decoration: _fieldDecoration(
                            hint: 'https://example.com/channels.m3u',
                            prefixIcon: Icons.link_rounded,
                          ),
                        )
                      : TextField(
                          key: const ValueKey('import-text'),
                          controller: _controller,
                          enabled: !_busy,
                          keyboardType: TextInputType.multiline,
                          minLines: 5,
                          maxLines: 7,
                          style: const TextStyle(fontSize: 13, height: 1.45),
                          decoration: _fieldDecoration(
                            hint: '#EXTM3U\n#EXTINF:-1,频道名\nhttps://example.com/live.m3u8',
                          ),
                        ),
                ),
                const SizedBox(height: 9),
                Text(
                  _isLink
                      ? '粘贴 http(s) 订阅地址，应用会自动拉取并解析频道列表。'
                      : '粘贴以 #EXTM3U 开头的文本，每条频道包含 #EXTINF 和播放地址。',
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: AppColors.faint,
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: _error == null
                      ? const SizedBox.shrink()
                      : Container(
                          key: ValueKey(_error),
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: AppColors.primaryWarm.withValues(
                              alpha: 0.10,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.primaryWarm.withValues(
                                alpha: 0.24,
                              ),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 1),
                                child: Icon(
                                  Icons.error_outline_rounded,
                                  size: 17,
                                  color: AppColors.primaryWarm,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    height: 1.45,
                                    color: AppColors.primaryWarm,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                          foregroundColor: Colors.white.withValues(alpha: 0.82),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('取消'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: _ImportSubmitButton(
                        busy: _busy,
                        onPressed: _busy ? null : _import,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  '导入的频道会显示在「频道 → 自定义」中。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: AppColors.faint),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ImportCloseButton extends StatelessWidget {
  const _ImportCloseButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: '关闭',
      iconSize: 20,
      visualDensity: VisualDensity.compact,
      color: Colors.white.withValues(alpha: 0.62),
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.05),
        minimumSize: const Size(36, 36),
        padding: EdgeInsets.zero,
      ),
      icon: const Icon(Icons.close_rounded),
    );
  }
}

class _ImportModeTab extends StatelessWidget {
  const _ImportModeTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
      height: 38,
      decoration: BoxDecoration(
        color: selected
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.32)
              : Colors.transparent,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : AppColors.muted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportSubmitButton extends StatelessWidget {
  const _ImportSubmitButton({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: busy ? 0.72 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primary, AppColors.primaryWarm],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.22),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 46,
              child: Center(
                child: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.playlist_add_check_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                          SizedBox(width: 7),
                          Text(
                            '导入频道',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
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
