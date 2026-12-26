// ignore_for_file: avoid_print
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:gleamtv/app_scope.dart';
import 'package:gleamtv/main.dart' as app;
import 'package:gleamtv/ui/program_guide.dart';
import 'package:gleamtv/ui/theme.dart';

/// 仅用于从主机侧截图：在模拟器里用真实的 CCTV-5+ 赛事 EPG 数据渲染节目单面板。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('节目单真实数据面板截图', (tester) async {
    await app.main();
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    final state = AppStateScope.of(
      tester.element(find.byType(Navigator).first),
    );
    final channel = state.allChannels.firstWhere((c) => c.id == 'cctv5p');
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: AppColors.bg,
          body: SafeArea(
            child: ProgramGuidePanel(channel: channel, onReplay: (_) {}),
          ),
        ),
      ),
    );
    await tester.pump();

    final end = DateTime.now().add(const Duration(seconds: 25));
    var ready = false;
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 300));
      if (find.textContaining('播出').evaluate().isNotEmpty) {
        ready = true;
        break;
      }
    }
    print('SCREEN_EPG_CONTENT_READY=$ready');
    expect(ready, isTrue);
    await tester.pump(const Duration(milliseconds: 700));
    await Future<void>.delayed(const Duration(milliseconds: 700));
    await tester.pump();
    print('SCREEN_EPG_CONTENT_READY');
    await Future<void>.delayed(const Duration(seconds: 7));
    await tester.pump();
  });
}
