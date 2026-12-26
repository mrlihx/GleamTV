// ignore_for_file: avoid_print
import 'dart:io';

import 'package:gleamtv/data/builtin_channels.dart';
import 'package:gleamtv/data/epg.dart';

Future<void> main() async {
  final channels = parseBuiltInChannels(
    File('assets/data/builtin_channels.json').readAsStringSync(),
  );
  final channel = channels.firstWhere((c) => c.id == 'bjws');
  final now = DateTime.now();
  final list = await EpgService.shared.fetchDay(
    channel,
    DateTime(now.year, now.month, now.day),
  );
  final nowSec = now.millisecondsSinceEpoch ~/ 1000;
  final index = list.indexWhere(
    (p) => p.start > 0 && p.end > 0 && nowSec >= p.start && nowSec < p.end,
  );
  print('now=$now nowSec=$nowSec count=${list.length} index=$index');
  for (final p in list) {
    if (p.start <= nowSec + 1800 && p.end >= nowSec - 1800) {
      print('${p.start} ${p.end} ${p.startLabel} ${p.endLabel} ${p.title}');
    }
  }
  if (list.isEmpty) {
    print('first=(empty)');
  } else {
    print('first=${list.first.startLabel} ${list.first.title}');
  }
}
