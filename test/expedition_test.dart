import 'dart:ui' as ui;
import 'package:animal_dash/expedition.dart';
import 'package:animal_dash/progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final long in [false, true]) {
    test('round trip retains missing boards and reaches home, long=$long', () {
      final run = ExpeditionRun(longBridge: long);
      while (run.moving) {
        run.step(1 / 120);
      }
      expect(run.boards, long ? 150 : 60);
      expect(run.haul, long ? 30 : 12);
      expect(run.broken.length, run.groups * 3);
      run.phase = ExpeditionPhase.night;
      final used = <int>{};
      while (run.moving) {
        for (var i = 0; i < run.groups; i++) {
          if (run.x <= ExpeditionRun.left + i * 220 + 137 && used.add(i))
            run.jump();
        }
        run.step(1 / 120);
      }
      expect(run.phase, ExpeditionPhase.home);
    });
  }
  testWidgets(
    'wallet survives failure, abandonment and reload; safe empty return unlocks long bridge',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final p = GameProgress();
      await p.load();
      await p.collect(300);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => Navigator.push(
                ctx,
                MaterialPageRoute<void>(
                  builder: (_) => ExpeditionPage(
                    progress: p,
                    captureRunner: () => List.generate(9, (_) {
                      final rec = ui.PictureRecorder();
                      ui.Canvas(rec);
                      return rec.endRecording();
                    }),
                  ),
                ),
              ),
              child: const Text('enter'),
            ),
          ),
        ),
      );
      Future<void> press(String text) async {
        await tester.tap(find.text(text));
        await tester.pump();
      }

      final route = ExpeditionRun(longBridge: false);
      final legSeconds = route.turnaround / ExpeditionRun.speed;
      final legFrames = (legSeconds * 20).ceil() + 2;
      Future<void> advance(int frames) async {
        for (var i = 0; i < frames; i++)
          await tester.pump(const Duration(milliseconds: 50));
      }

      await press('enter');
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull,
      );
      await press('短い橋');
      await advance(125);
      await press('一時停止');
      await press('遠征をやめる');
      await tester.pump(const Duration(milliseconds: 400));
      expect(p.wallet, 300);
      await press('enter');
      await tester.pump(const Duration(milliseconds: 400));
      await press('短い橋');
      await advance(legFrames);
      await press('夜の橋を渡る');
      await advance(legFrames);
      expect(find.textContaining('今回の 12 枚を失いました'), findsOneWidget);
      expect(p.wallet, 300);
      expect(p.longBridgeUnlocked, false);
      await press('短い橋');
      await advance(legFrames);
      await press('夜の橋を渡る');
      // Jump just before the near edge of each three-board gap on the return.
      for (var f = 0; f < (legSeconds * 120).ceil() + 20; f++) {
        final worldX = route.turnaround - ExpeditionRun.speed * f / 120;
        if (List.generate(
          route.groups,
          (i) => ExpeditionRun.left + i * 220 + 137,
        ).any(
          (edge) => worldX <= edge && worldX + ExpeditionRun.speed / 120 > edge,
        ))
          await press('ジャンプ');
        await tester.pump(const Duration(microseconds: 8333));
      }
      expect(find.text('おかえり！'), findsOneWidget);
      expect(p.wallet, 312);
      await p.flush();
      final saved = GameProgress();
      await saved.load();
      expect(saved.wallet, 312);
      expect(saved.longBridgeUnlocked, true);
      await press('長い橋');
      expect(find.text('ジャンプ'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('empty return saves unlock with the same wallet', () async {
    SharedPreferences.setMockInitialValues({});
    final p = GameProgress();
    await p.load();
    await p.collect(300);
    await p.bankExpedition(0);
    final saved = GameProgress();
    await saved.load();
    expect(saved.wallet, 300);
    expect(saved.longBridgeUnlocked, true);
  });
}
