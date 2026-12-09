import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'progress.dart';

enum ExpeditionPhase { choose, day, turn, night, lost, home }

class ExpeditionRun {
  ExpeditionRun({required this.longBridge});
  final bool longBridge;
  int get groups => longBridge ? 30 : 12;
  static const speed = 165.0;
  int get boards => groups * 5;
  static const left = 470.0, width = 44.0, ground = 262.0;
  double get right => left + boards * width;
  double get turnaround => right + 330;
  final broken = <int, double>{};
  final collected = <int>{};
  int get haul => collected.length;
  bool fragile(int i) => i >= 0 && i < boards && i % 5 < 3;
  ExpeditionPhase phase = ExpeditionPhase.day;
  double x = 0, foot = ground, velocity = 0, time = 0;
  int jumps = 0, previousBoard = -1;
  bool get moving =>
      phase == ExpeditionPhase.day || phase == ExpeditionPhase.night;
  bool get returning => phase != ExpeditionPhase.day;
  void jump() {
    if (!moving || jumps >= 2) return;
    velocity = -400;
    jumps++;
  }

  void step(double dt) {
    if (!moving) return;
    time += dt;
    x += (returning ? -speed : speed) * dt;
    final board = ((x - left) / width).floor();
    final oldFoot = foot;
    velocity += 940 * dt;
    foot += velocity * dt;
    final landed =
        !broken.containsKey(board) &&
        oldFoot <= ground &&
        foot >= ground &&
        velocity >= 0;
    if (landed) {
      foot = ground;
      velocity = 0;
      jumps = 0;
    } else if (foot > ground && jumps == 0) {
      jumps = 1;
    }
    final contact = landed && fragile(board) ? board : -1;
    if (!returning) {
      if (contact != previousBoard && previousBoard >= 0)
        broken[previousBoard] = time;
      if (contact >= 0 && contact % 5 == 1) collected.add(contact);
    }
    previousBoard = contact;
    if (foot > 385) phase = ExpeditionPhase.lost;
    if (phase == ExpeditionPhase.day && x >= turnaround) {
      x = turnaround;
      foot = ground;
      velocity = 0;
      jumps = 0;
      phase = ExpeditionPhase.turn;
    }
    if (phase == ExpeditionPhase.night && x <= 0) phase = ExpeditionPhase.home;
  }
}

class ExpeditionPage extends StatefulWidget {
  const ExpeditionPage({
    super.key,
    required this.progress,
    required this.captureRunner,
  });
  final List<ui.Picture> Function() captureRunner;
  final GameProgress progress;
  @override
  State<ExpeditionPage> createState() => _ExpeditionPageState();
}

class _ExpeditionPageState extends State<ExpeditionPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  ExpeditionRun? run;
  bool paused = false;
  Duration? previous;
  late final Ticker ticker;
  late final List<ui.Picture> runnerPoses;
  @override
  void initState() {
    super.initState();
    runnerPoses = widget.captureRunner();
    WidgetsBinding.instance.addObserver(this);
    ticker = createTicker((elapsed) {
      final before = previous;
      previous = elapsed;
      final r = run;
      if (r == null || !r.moving || paused || before == null) return;
      var dt = min(.06, (elapsed - before).inMicroseconds / 1000000);
      while (dt > .000001 && r.moving) {
        final step = min(dt, 1 / 120);
        r.step(step);
        dt -= step;
      }
      if (r.phase == ExpeditionPhase.home)
        widget.progress.bankExpedition(r.haul);
      setState(() {});
    })..start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && run?.moving == true && mounted)
      setState(() => paused = true);
  }

  @override
  void dispose() {
    for (final pose in runnerPoses) {
      pose.dispose();
    }
    ticker.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void start(bool long) {
    if (long && !widget.progress.longBridgeUnlocked) return;
    setState(() {
      run = ExpeditionRun(longBridge: long);
      paused = false;
      previous = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = run, p = widget.progress;
    final moving = r?.moving == true && !paused;
    final phase = r?.phase ?? ExpeditionPhase.choose;
    final title = paused
        ? '一時停止'
        : switch (phase) {
            ExpeditionPhase.choose => '吊り橋の遠征',
            ExpeditionPhase.turn => '月がのぼった',
            ExpeditionPhase.lost => '川に落ちた！',
            ExpeditionPhase.home => 'おかえり！',
            _ => '',
          };
    final info = paused
        ? '遠征をやめると、今回拾ったコインを失います。'
        : switch (phase) {
            ExpeditionPhase.choose =>
              'コインは茶色の板の上。踏んだ板は背後で落ちます。タップで跳び越せば、その板を帰りに使えます。緑の板は往復とも安全です。',
            ExpeditionPhase.turn =>
              '落ちた板は ${r!.broken.length} 枚。左にある家まで帰るとコインが手に入ります。',
            ExpeditionPhase.lost =>
              '今回の ${r!.haul} 枚を失いました。所持コインは ${p.wallet} 枚です。',
            ExpeditionPhase.home =>
              '${r!.haul} 枚を持ち帰りました。所持 ${p.wallet} 枚。長い橋に挑戦できます。',
            _ => '',
          };
    return Scaffold(
      backgroundColor: const Color(0xff194946),
      body: SafeArea(
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.space): () {
              if (moving) r!.jump();
            },
          },
          child: Focus(
            autofocus: true,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '所持 ${p.wallet} 枚　　遠征中 ${r != null && (r.moving || phase == ExpeditionPhase.turn) ? r.haul : 0} 枚',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (moving)
                        Text(
                          r!.returning ? '← 夜・家へ' : '昼・折返しへ →',
                          style: const TextStyle(color: Colors.white),
                        ),
                      if (moving)
                        TextButton(
                          onPressed: () => setState(() => paused = true),
                          child: const Text(
                            '一時停止',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                ),
                if (r != null && (r.moving || phase == ExpeditionPhase.turn))
                  LinearProgressIndicator(
                    semanticsLabel: '遠征の往復進行度',
                    value:
                        (r.returning
                                ? 1 - r.x / (2 * r.turnaround)
                                : r.x / (2 * r.turnaround))
                            .clamp(0.0, 1.0),
                  ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (_) {
                          if (moving) r!.jump();
                        },
                        child: CustomPaint(
                          painter: _BridgePainter(r, runnerPoses),
                        ),
                      ),
                      if (moving)
                        Align(
                          alignment: Alignment.bottomRight,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: FilledButton(
                              onPressed: r!.jump,
                              child: const Text('ジャンプ'),
                            ),
                          ),
                        ),
                      if (!moving)
                        Center(
                          child: SingleChildScrollView(
                            child: Card(
                              color: const Color(0xfffcf6e7),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 500,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        title,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.headlineSmall,
                                      ),
                                      const SizedBox(height: 5),
                                      Text(info, textAlign: TextAlign.center),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        alignment: WrapAlignment.center,
                                        spacing: 8,
                                        children: [
                                          if (paused)
                                            FilledButton(
                                              onPressed: () => setState(
                                                () => paused = false,
                                              ),
                                              child: const Text('つづける'),
                                            ),
                                          if (phase == ExpeditionPhase.turn)
                                            FilledButton(
                                              onPressed: () => setState(
                                                () => r!.phase =
                                                    ExpeditionPhase.night,
                                              ),
                                              child: const Text('夜の橋を渡る'),
                                            ),
                                          if (!paused &&
                                              phase !=
                                                  ExpeditionPhase.turn) ...[
                                            FilledButton(
                                              onPressed: () => start(false),
                                              child: const Text('短い橋'),
                                            ),
                                            OutlinedButton(
                                              onPressed: p.longBridgeUnlocked
                                                  ? () => start(true)
                                                  : null,
                                              child: Text(
                                                p.longBridgeUnlocked
                                                    ? '長い橋'
                                                    : '長い橋（短い橋の帰宅で解放）',
                                              ),
                                            ),
                                          ],
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(context),
                                            child: Text(
                                              paused ||
                                                      phase ==
                                                          ExpeditionPhase.turn
                                                  ? '遠征をやめる'
                                                  : 'タイトルへ',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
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

class _BridgePainter extends CustomPainter {
  final List<ui.Picture> runnerPoses;
  _BridgePainter(ExpeditionRun? active, this.runnerPoses)
    : r = active ?? ExpeditionRun(longBridge: false);
  final ExpeditionRun r;
  @override
  void paint(Canvas c, Size size) {
    final night = r.returning, paint = Paint();
    final scale = min(size.height / 365, size.width / 760);
    final w = size.width / scale, h = size.height / scale;
    c.scale(scale);
    c.translate(0, (h - 365) / 2);
    final sky = Rect.fromLTWH(0, -h, w, h * 3);
    c.drawRect(
      sky,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: night
              ? [const Color(0xff18294b), const Color(0xff776c87)]
              : [const Color(0xff8dcbc9), const Color(0xffffe2ae)],
        ).createShader(Rect.fromLTWH(0, 0, w, 340)),
    );
    void rect(double x, double y, double a, double b, int color) =>
        c.drawRect(Rect.fromLTWH(x, y, a, b), paint..color = Color(color));
    void line(
      double x,
      double y,
      double a,
      double b,
      int color,
      double width,
    ) => c.drawLine(
      Offset(x, y),
      Offset(a, b),
      paint
        ..color = Color(color)
        ..strokeWidth = width,
    );
    void circle(double x, double y, double radius, int color) =>
        c.drawCircle(Offset(x, y), radius, paint..color = Color(color));
    void text(String value, double x, double y, double size) {
      final t = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(
            fontSize: size,
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(c, Offset(x, y));
    }

    final cam = (r.x - w * (night ? 0.72 : 0.26)).clamp(
      -w * .24,
      max(0.0, r.turnaround - w * .76),
    );
    double screen(double x) => x - cam;
    circle(w * .78, 58, 24, night ? 0xffffe6a7 : 0xffffeab2);
    if (night)
      for (var i = 0; i < 42; i++)
        circle((i * 97) % w, 12 + (i * 31) % 112, 1.2, 0xfff2e8ca);
    for (var layer = 0; layer < 2; layer++) {
      final path = Path()..moveTo(0, 350);
      for (double x = 0; x < w + 16; x += 16) {
        path.lineTo(
          x,
          155 +
              layer * 43 +
              25 * sin((x + cam * .15) / 80 + layer) +
              12 * cos(x / 57),
        );
      }
      path.lineTo(w + 16, 350);
      path.close();
      c.drawPath(
        path,
        paint
          ..color = Color(
            layer == 0
                ? (night ? 0xff525c77 : 0xffa6b7a4)
                : (night ? 0xff394e59 : 0xff719888),
          ),
      );
    }
    rect(0, 323, w, h, night ? 0xff365775 : 0xff60a5a4);
    for (final pair in [
      [-w, screen(ExpeditionRun.left)],
      [screen(r.right), w * 2],
    ]) {
      if (pair[1] > pair[0]) {
        rect(
          pair[0],
          262,
          pair[1] - pair[0],
          h,
          night ? 0xff604f49 : 0xff996b50,
        );
        rect(pair[0], 262, pair[1] - pair[0], 9, 0xff82a867);
      }
    }
    for (var i = 0; i < r.boards; i++) {
      final x = screen(ExpeditionRun.left + i * 44);
      if (x < -60 || x > w + 5) continue;
      double rope(int n) => 204 + 15 * sin(pi * (n % 5) / 5);
      if (i % 5 == 0) rect(x - 3, 199, 7, 77, 0xff795a42);
      line(x, rope(i), x + 44, rope(i + 1), 0xff956f50, 3);
      line(x, rope(i), x, 260, 0xffad9174, 2);
      final age = r.time - (r.broken[i] ?? r.time);
      if (age > .48) continue;
      final y = 262 + 550 * age * age;
      rect(x + 1, y, 42, 11, r.fragile(i) ? 0xff88532e : 0xff40655b);
      rect(x + 1, y, 42, 4, r.fragile(i) ? 0xffefb16e : 0xffb0db9b);
      if (!night && i % 5 == 1 && !r.collected.contains(i)) {
        circle(x + 22, 239, 8, 0xffbd8128);
        circle(x + 22, 237, 7, 0xffffd45a);
      }
    }
    for (final m in [0.0, r.turnaround]) {
      final x = screen(m);
      rect(x, 201, 5, 61, 0xff79593c);
      rect(x - 19, 187, 55, 23, 0xff45665b);
      text(m == 0 ? '家' : '折返し', x - 12, 188, 14);
    }
    final x = screen(r.x), y = r.foot;
    c.save();
    c.translate(x, y);
    if (night) c.scale(-1, 1);
    final frame = r.foot < ExpeditionRun.ground || r.jumps > 0
        ? 8
        : r.moving
        ? (r.time * 18).floor() % 8
        : 0;
    c.scale(.8);
    c.drawPicture(runnerPoses[frame]);
    c.restore();
  }

  @override
  bool shouldRepaint(_BridgePainter old) => true;
}
