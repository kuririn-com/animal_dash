import 'package:animal_dash/main.dart' as app;
import 'package:animal_dash/game_canvas.dart';
import 'package:animal_dash/purchases.dart';
import 'package:animal_dash/progress.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  const device = String.fromEnvironment(
    'SCREENSHOT_DEVICE',
    defaultValue: 'device',
  );

  testWidgets('capture real progression menu and pause/resume screens', (
    tester,
  ) async {
    await app.main();
    await Future<void>.delayed(const Duration(seconds: 4));
    await tester.pump();
    expect(
      AdFreePurchase.instance.ready,
      isTrue,
      reason: 'Native StoreKit entitlement channel must respond on iOS',
    );
    expect(find.text('スタート'), findsOneWidget);
    final game = tester
        .state<GameWidgetState<app.AnimalGame>>(
          find.byType(GameWidget<app.AnimalGame>),
        )
        .currentGame;
    expect(game.progress.wallet, 0);
    await binding.takeScreenshot('${device}_01_title');

    await tester.tap(find.text('広告を削除・購入を復元'));
    await tester.pump();
    expect(find.text('購入を復元'), findsOneWidget);
    await tester.tap(find.text('閉じる'));
    await tester.pump(const Duration(milliseconds: 350));

    await tester.ensureVisible(find.text('吊り橋の遠征'));
    await tester.tap(find.text('吊り橋の遠征'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('短い橋'));
    Future<void> until(bool Function() condition) async {
      final deadline = DateTime.now().add(const Duration(minutes: 2));
      while (!condition()) {
        if (DateTime.now().isAfter(deadline)) fail('Bridge capture timed out');
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await tester.pump();
      }
    }

    double progress() {
      final bar = find.byType(LinearProgressIndicator);
      if (bar.evaluate().isEmpty) return 0;
      return tester.widget<LinearProgressIndicator>(bar).value ?? 0;
    }

    // Record the same bridge on both legs, starting with the initial wallet.
    await until(() => progress() >= .43);
    await binding.takeScreenshot('${device}_06_bridge_day');
    await until(() => find.text('夜の橋を渡る').evaluate().isNotEmpty);
    await tester.tap(find.text('夜の橋を渡る'));
    await until(() => progress() >= .545);
    await binding.takeScreenshot('${device}_07_bridge_night');
    await until(() => find.text('川に落ちた！').evaluate().isNotEmpty);
    expect(game.progress.wallet, 0);
    await tester.tap(find.text('タイトルへ'));
    await tester.pump(const Duration(milliseconds: 400));

    // Test harness only: represent coins earned in earlier runs. The release
    // entry point grants no coins and the initial title above must show zero.
    await game.progress.collect(1500);
    expect(game.progress.exchange(Supply.shield), isTrue);
    expect(game.progress.exchange(Supply.shield), isTrue);
    expect(game.progress.selectOutfit(Outfit.blue), isTrue);
    expect(game.progress.selectRunner(RunnerKind.cat), isTrue);
    game.player.applyAppearance();
    await game.progress.flush();
    expect(game.progress.wallet, 400);

    await tester.tap(find.text('コイン交換・もちもの'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('バリア　所持 2個'), findsOneWidget);
    await binding.takeScreenshot('${device}_02_exchange');
    await tester.tap(find.byTooltip('閉じる'));
    await tester.pump(const Duration(milliseconds: 350));

    await tester.tap(find.text('スタート'));
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    await tester.pump();
    expect(find.text('ドカーン！'), findsNothing);
    await binding.takeScreenshot('${device}_03_run');

    await tester.tap(find.byTooltip('一時停止'));
    await tester.pump();
    expect(game.state, app.GameState.paused);
    final pausedDistance = game.distance;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await tester.pump();
    expect(game.distance, pausedDistance);
    await binding.takeScreenshot('${device}_04_pause');
    await tester.tap(find.text('つづける'));
    await tester.pump();
    expect(game.state, app.GameState.playing);

    await tester.tapAt(tester.getRect(find.byType(GameCanvas)).center);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await tester.pump();
    expect(find.text('ドカーン！'), findsNothing);
    await binding.takeScreenshot('${device}_05_jump');
  });
}
