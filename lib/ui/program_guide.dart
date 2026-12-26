import 'dart:async';

import 'package:flutter/material.dart';

import '../data/epg.dart';
import '../data/models.dart';
import 'theme.dart';
import 'widgets.dart';

/// 外部（电视端遥控器）控制节目单日期切换。
class ProgramGuideController {
  _ProgramGuidePanelState? _state;

  void _attach(_ProgramGuidePanelState state) => _state = state;

  void _detach(_ProgramGuidePanelState state) {
    if (_state == state) _state = null;
  }

  /// 切到前一天 / 后一天；超出范围时忽略。
  void previousDay() => _state?._shiftDay(-1);

  void nextDay() => _state?._shiftDay(1);
}

class ProgramGuidePanel extends StatefulWidget {
  const ProgramGuidePanel({
    super.key,
    required this.channel,
    this.onClose,
    this.closeFocusNode,
    this.showHeader = true,
    this.dense = false,
    this.onReplay,
    this.replayStart,
    this.autofocusAction = false,
    this.controller,
  });

  final Channel channel;
  final VoidCallback? onClose;
  final FocusNode? closeFocusNode;
  final bool showHeader;
  final bool dense;
  final ProgramGuideController? controller;

  /// 点击可回看的已播节目、或正在直播的节目（时移 5 分钟）时调用。
  final ValueChanged<EpgPlaybackRequest>? onReplay;

  /// 当前正在回看 / 时移的起播时间戳；null 表示正在看直播。
  final int? replayStart;

  /// 电视端打开节目单时，自动把焦点放到当前节目（或首个可回看节目）。
  final bool autofocusAction;

  @override
  State<ProgramGuidePanel> createState() => _ProgramGuidePanelState();
}

class _ProgramGuidePanelState extends State<ProgramGuidePanel> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _selectedDayKey = GlobalKey();
  final FocusNode _actionFocus = FocusNode(debugLabel: 'epg-program');
  late DateTime _selectedDay;
  List<EpgProgram> _programs = const [];
  bool _loading = true;
  String? _error;
  int _serial = 0;
  bool _dateScrollPending = true;
  bool _programScrollPending = false;
  bool _autofocusPending = false;

  DateTime get _today => DateUtils.dateOnly(DateTime.now());

  DateTime get _initialDay {
    final replay = widget.replayStart;
    if (replay == null) return _today;
    final day = DateUtils.dateOnly(
      DateTime.fromMillisecondsSinceEpoch(replay * 1000),
    );
    return _days.any((d) => DateUtils.isSameDay(d, day)) ? day : _today;
  }

  List<DateTime> get _days {
    final today = _today;
    return [
      for (var i = -6; i <= 3; i++)
        DateTime(today.year, today.month, today.day + i),
    ];
  }

  @override
  void initState() {
    super.initState();
    widget.controller?._attach(this);
    _selectedDay = _initialDay;
    _autofocusPending = widget.autofocusAction;
    _load();
  }

  @override
  void didUpdateWidget(covariant ProgramGuidePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach(this);
      widget.controller?._attach(this);
    }
    if (oldWidget.channel.id != widget.channel.id ||
        oldWidget.channel.pid != widget.channel.pid) {
      _selectedDay = _initialDay;
      _dateScrollPending = true;
      _autofocusPending = widget.autofocusAction;
      _programs = const [];
      _load();
    }
  }

  @override
  void dispose() {
    _serial++;
    widget.controller?._detach(this);
    _scrollController.dispose();
    _actionFocus.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final serial = ++_serial;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _programs = const [];
      });
    }
    try {
      final list = await EpgService.shared.fetchDay(
        widget.channel,
        _selectedDay,
        force: force,
      );
      if (!mounted || serial != _serial) return;
      setState(() {
        _programs = list;
        _loading = false;
        _programScrollPending = true;
      });
    } catch (_) {
      if (!mounted || serial != _serial) return;
      setState(() {
        _loading = false;
        _error = '节目单暂时无法获取';
      });
    }
  }

  void _scrollToCurrentNow() {
    if (!mounted || !_scrollController.hasClients) return;
    if (widget.replayStart == null &&
        !DateUtils.isSameDay(_selectedDay, _today)) {
      return;
    }
    final nowSec =
        widget.replayStart ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final index = _programs.indexWhere(
      (p) => p.start > 0 && p.end > 0 && nowSec >= p.start && nowSec < p.end,
    );
    if (index >= 0) {
      final target = (index * 58.0 - 70).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _focusProgramRow(int index) async {
    if (!mounted) return;
    if (_scrollController.hasClients) {
      final position = _scrollController.position;
      final target = (index * 58.0 - 70).clamp(0.0, position.maxScrollExtent);
      if ((position.pixels - target).abs() > 1) {
        _scrollController.jumpTo(target);
        await WidgetsBinding.instance.endOfFrame;
      }
    }
    if (!mounted) return;
    if (_actionFocus.context != null) {
      _actionFocus.requestFocus();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _actionFocus.context != null) {
        _actionFocus.requestFocus();
      }
    });
  }

  void _selectDay(DateTime day) {
    if (DateUtils.isSameDay(day, _selectedDay)) return;
    _dateScrollPending = true;
    _autofocusPending = widget.autofocusAction;
    setState(() => _selectedDay = day);
    _load();
  }

  void _shiftDay(int delta) {
    final days = _days;
    final index = days.indexWhere((d) => DateUtils.isSameDay(d, _selectedDay));
    if (index < 0) return;
    final next = index + delta;
    if (next < 0 || next >= days.length) return;
    _selectDay(days[next]);
  }

  @override
  Widget build(BuildContext context) {
    final days = _days;
    if (_dateScrollPending) {
      _dateScrollPending = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final dayContext = _selectedDayKey.currentContext;
        if (dayContext == null) return;
        Scrollable.ensureVisible(
          dayContext,
          alignment: 0.5,
          duration: const Duration(milliseconds: 180),
        );
      });
    }
    if (_programScrollPending && !_loading && _programs.isNotEmpty) {
      _programScrollPending = false;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToCurrentNow(),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHeader)
          Padding(
            padding: EdgeInsets.fromLTRB(16, widget.dense ? 10 : 14, 8, 4),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 20,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '节目单 · ${widget.channel.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (widget.onClose != null)
                  SoftIconButton(
                    focusNode: widget.closeFocusNode,
                    icon: Icons.close_rounded,
                    tooltip: '关闭节目单',
                    onPressed: widget.onClose,
                  ),
              ],
            ),
          ),
        SizedBox(
          height: 48,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(widget.dense ? 12 : 14, 5, 14, 4),
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var index = 0; index < days.length; index++) ...[
                  if (index > 0) const SizedBox(width: 6),
                  KeyedSubtree(
                    key: DateUtils.isSameDay(days[index], _selectedDay)
                        ? _selectedDayKey
                        : null,
                    child: _DayChip(
                      main: switch (days[index].difference(_today).inDays) {
                        0 => '今天',
                        -1 => '昨天',
                        1 => '明天',
                        _ => '周${'一二三四五六日'[days[index].weekday - 1]}',
                      },
                      sub: '${days[index].month}/${days[index].day}',
                      selected: DateUtils.isSameDay(days[index], _selectedDay),
                      onTap: () => _selectDay(days[index]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_loading)
          const LinearProgressIndicator(
            minHeight: 2,
            color: AppColors.primary,
            backgroundColor: Colors.transparent,
          )
        else
          const SizedBox(height: 2),
        Expanded(child: _buildContent()),
      ],
    );
  }

  Widget _buildContent() {
    if (_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '正在加载节目单…',
              style: TextStyle(
                fontSize: 12.5,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.event_busy_rounded,
              size: 34,
              color: AppColors.faint,
            ),
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () => _load(force: true),
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('重新获取'),
            ),
          ],
        ),
      );
    }
    if (_programs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.event_note_rounded,
              size: 34,
              color: AppColors.faint,
            ),
            const SizedBox(height: 10),
            Text(
              widget.channel.source == ChannelSource.ysp
                  ? '当天暂无节目单'
                  : '该频道暂无节目单数据',
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            if (widget.channel.source == ChannelSource.ysp &&
                DateUtils.isSameDay(_selectedDay, _today))
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  '节目单由央视频提供',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.28),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final isToday = DateUtils.isSameDay(_selectedDay, _today);
    final replayStart = widget.replayStart;
    final states = [
      for (final program in _programs)
        _evaluateProgram(
          program,
          nowSec: nowSec,
          isToday: isToday,
          replayStart: replayStart,
        ),
    ];
    var autofocusIndex = -1;
    if (widget.autofocusAction) {
      final currentIndex = states.indexWhere((s) => s.current);
      if (currentIndex >= 0 && states[currentIndex].request != null) {
        autofocusIndex = currentIndex;
      } else {
        autofocusIndex = states.indexWhere((state) => state.request != null);
      }
    }
    if (_autofocusPending && !_loading) {
      _autofocusPending = false;
      if (autofocusIndex >= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_focusProgramRow(autofocusIndex));
        });
      }
    }
    final list = ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
      itemCount: _programs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 2),
      itemBuilder: (context, index) {
        final state = states[index];
        final request = state.request;
        return _ProgramRow(
          program: _programs[index],
          current: state.current,
          ended: state.ended,
          inReplay: state.inReplay,
          replayingLive: state.current && replayStart != null,
          canReplay: state.canReplay,
          canShift: state.canShift,
          focusNode: index == autofocusIndex ? _actionFocus : null,
          onTap: request == null || widget.onReplay == null
              ? null
              : () => widget.onReplay!(request),
        );
      },
    );
    if (widget.onReplay == null) return list;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 0),
          child: Text(
            '选择已播节目回看 · 选择正在直播的节目时移 5 分钟',
            style: TextStyle(
              fontSize: 10.5,
              color: Colors.white.withValues(alpha: 0.36),
            ),
          ),
        ),
        Expanded(child: list),
      ],
    );
  }

  ({
    bool current,
    bool ended,
    bool inReplay,
    bool canReplay,
    bool canShift,
    EpgPlaybackRequest? request,
  })
  _evaluateProgram(
    EpgProgram program, {
    required int nowSec,
    required bool isToday,
    required int? replayStart,
  }) {
    final current =
        isToday &&
        program.start > 0 &&
        program.end > 0 &&
        nowSec >= program.start &&
        nowSec < program.end;
    final ended = program.end > 0 && nowSec >= program.end;
    final inReplay =
        replayStart != null &&
        program.start > 0 &&
        replayStart >= program.start - 5 &&
        replayStart < program.end;
    final canReplay =
        ended &&
        program.replayable &&
        program.start > 0 &&
        widget.onReplay != null;
    final canShift = current && widget.onReplay != null;
    final request = inReplay
        ? null
        : canReplay
        ? EpgPlaybackRequest(
            start: program.start,
            end: program.end,
            isProgram: true,
          )
        : canShift
        ? EpgPlaybackRequest(start: nowSec - 300)
        : null;
    return (
      current: current,
      ended: ended,
      inReplay: inReplay,
      canReplay: canReplay,
      canShift: canShift,
      request: request,
    );
  }
}

class _DayChip extends StatefulWidget {
  const _DayChip({
    required this.main,
    required this.sub,
    required this.selected,
    required this.onTap,
  });

  final String main;
  final String sub;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_DayChip> createState() => _DayChipState();
}

class _DayChipState extends State<_DayChip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 130),
      decoration: BoxDecoration(
        color: widget.selected
            ? AppColors.primary
            : Colors.white.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _focused
              ? Colors.white
              : (widget.selected
                    ? AppColors.primary
                    : Colors.white.withValues(alpha: 0.10)),
          width: _focused ? 1.6 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (value) => setState(() => _focused = value),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  widget.main,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    color: widget.selected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.88),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.sub,
                  style: TextStyle(
                    fontSize: 9.5,
                    height: 1.05,
                    color: widget.selected
                        ? Colors.white.withValues(alpha: 0.8)
                        : Colors.white.withValues(alpha: 0.42),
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

class _ProgramRow extends StatefulWidget {
  const _ProgramRow({
    required this.program,
    required this.current,
    required this.ended,
    required this.inReplay,
    required this.replayingLive,
    required this.canReplay,
    required this.canShift,
    required this.onTap,
    this.focusNode,
  });

  final EpgProgram program;
  final bool current;
  final bool ended;
  final bool inReplay;
  final bool replayingLive;
  final bool canReplay;
  final bool canShift;
  final VoidCallback? onTap;
  final FocusNode? focusNode;

  @override
  State<_ProgramRow> createState() => _ProgramRowState();
}

class _ProgramRowState extends State<_ProgramRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final program = widget.program;
    final current = widget.current;
    final ended = widget.ended;
    final inReplay = widget.inReplay;
    final replayingLive = widget.replayingLive;
    final canReplay = widget.canReplay;
    final canShift = widget.canShift;
    final Color statusColor;
    final String statusText;
    if (inReplay) {
      statusColor = AppColors.primary;
      statusText = '回看中';
    } else if (current) {
      statusColor = replayingLive ? AppColors.green : AppColors.primary;
      statusText = replayingLive ? '直播' : '直播中';
    } else if (ended && canReplay) {
      statusColor = AppColors.primary;
      statusText = '回看';
    } else if (ended && !program.replayable) {
      statusColor = Colors.white.withValues(alpha: 0.32);
      statusText = '不可回看';
    } else if (ended) {
      statusColor = Colors.white.withValues(alpha: 0.32);
      statusText = '已播出';
    } else {
      statusColor = AppColors.green;
      statusText = '即将播出';
    }
    final highlighted = inReplay || current;
    final titleColor = inReplay
        ? Colors.white
        : (current
              ? (replayingLive ? AppColors.green : Colors.white)
              : Colors.white.withValues(alpha: ended ? 0.6 : 0.96));
    final row = Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: inReplay
            ? AppColors.primary.withValues(alpha: 0.18)
            : (current
                  ? AppColors.primary.withValues(alpha: 0.10)
                  : (_focused
                        ? Colors.white.withValues(alpha: 0.07)
                        : Colors.transparent)),
        borderRadius: BorderRadius.circular(12),
        border: inReplay
            ? Border.all(color: AppColors.primary.withValues(alpha: 0.6))
            : (current
                  ? Border.all(color: AppColors.primary.withValues(alpha: 0.30))
                  : (_focused
                        ? Border.all(color: Colors.white.withValues(alpha: 0.5))
                        : null)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 46,
            child: Text(
              program.startLabel,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: highlighted || _focused
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.66),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  program.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: highlighted || canReplay
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '$statusText  ·  ${program.startLabel} - ${program.endLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: inReplay || current
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: inReplay
                              ? Colors.white.withValues(alpha: 0.75)
                              : (current
                                    ? (replayingLive
                                          ? AppColors.green
                                          : Colors.white.withValues(
                                              alpha: 0.66,
                                            ))
                                    : Colors.white.withValues(alpha: 0.46)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (canShift && !inReplay && !replayingLive)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                '时移',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.green.withValues(alpha: 0.86),
                ),
              ),
            ),
          if (canReplay && !inReplay)
            Container(
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                '回看',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          if (inReplay)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Icon(
                Icons.play_arrow_rounded,
                size: 20,
                color: AppColors.primary,
              ),
            ),
        ],
      ),
    );
    if (widget.onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        focusNode: widget.focusNode,
        onTap: widget.onTap,
        onFocusChange: (value) => setState(() => _focused = value),
        borderRadius: BorderRadius.circular(12),
        child: row,
      ),
    );
  }
}
