import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gleamtv/data/epg.dart';

void main() {
  test('央视频 protobuf 节目单可以解码、排序并带出回看标记', () {
    final bytes = File('test/fixtures/epg_600001859_20261226.bin')
        .readAsBytesSync();
    final programs = EpgService.parsePrograms(bytes);

    expect(programs.length, greaterThan(10));
    expect(programs.every((p) => p.title.isNotEmpty), isTrue);
    expect(programs.every((p) => p.start > 0 && p.end > p.start), isTrue);
    for (var i = 1; i < programs.length; i++) {
      expect(programs[i].start, greaterThanOrEqualTo(programs[i - 1].start));
    }
    expect(
      programs.every((p) => RegExp(r'^\d{2}:\d{2}$').hasMatch(p.startLabel)),
      isTrue,
    );
    expect(programs.any((p) => !p.replayable), isTrue, reason: '应保留官方的不可回看标记');
    expect(EpgService.ymdOf(DateTime(2026, 1, 2)), '20260102');
  });
}
