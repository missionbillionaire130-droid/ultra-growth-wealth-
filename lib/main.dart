import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.manual,
    overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
  );
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Color(0xFF0A0F1A),
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF0A0F1A),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Ultra Growth Wealth',
    home: MainAppScreen(),
  ));
}

@pragma("vm:entry-point")
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: FloatingOverlayCard(),
  ));
}

class PeriodEngine {
  static const String gameCode = "10201";
  static const List<String> days = [
    "MONDAY",
    "TUESDAY",
    "WEDNESDAY",
    "THURSDAY",
    "FRIDAY",
    "SATURDAY",
    "SUNDAY"
  ];

  static Map<String, dynamic> getInfo(DateTime dt) {
    final mins = dt.hour * 60 + dt.minute;
    const offset = 5 * 60 + 31;
    DateTime cDate = dt;
    int pIdx = 1;
    if (mins >= offset) {
      pIdx = (mins - offset) + 1;
    } else {
      cDate = dt.subtract(const Duration(days: 1));
      pIdx = (1440 - offset) + mins + 1;
    }
    final y = cDate.year.toString();
    final m = cDate.month.toString().padLeft(2, '0');
    final d = cDate.day.toString().padLeft(2, '0');
    final p = pIdx.toString().padLeft(4, '0');
    return {
      'period': '$y$m$d$gameCode$p',
      'idx': pIdx,
      'sec': 59 - dt.second,
      'dayName': days[cDate.weekday - 1],
      'dayNum': cDate.weekday,
    };
  }

  static List<String> past500(DateTime now) {
    return List.generate(500, (i) {
      final past = now.subtract(Duration(minutes: i + 1));
      return getInfo(past)['period'] as String;
    });
  }
}

class PredictionEngine {
  static List<int> predict(List<List<int>> hist, int dayNum, int pIdx) {
    if (hist.length < 2) {
      return '74801'.split('').map(int.parse).toList();
    }
    return List.generate(5, (i) {
      return (hist[0][i] + hist[1][i] + dayNum + (pIdx % 10)) % 10;
    });
  }
}
class MainAppScreen extends StatefulWidget {
  const MainAppScreen({super.key});
  @override
  State<MainAppScreen> createState() => _MainAppScreenState();
}

class _MainAppScreenState extends State<MainAppScreen>
    with WidgetsBindingObserver {
  static const bg = Color(0xFF0A0F1A);
  static const card = Color(0xFF121927);
  static const gold = Color(0xFFF5B82E);
  static const border = Color(0xFF9E7B2F);

  int page = 1;
  String period = "";
  String lastPeriod = "";
  int sec = 59;
  List<String> periods500 = [];
  Map<String, List<int>> edits = {};
  List<int> pred = '74801'.split('').map(int.parse).toList();
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setup();
  }

  Future<void> _setup() async {
    if (!await FlutterOverlayWindow.isPermissionGranted()) {
      await FlutterOverlayWindow.requestPermission();
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('edits');
    if (raw != null) {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      edits = decoded.map((k, v) => MapEntry(
          k, (v as List).map((e) => int.parse(e.toString())).toList()));
    }
    _sync(true);
    timer = Timer.periodic(
        const Duration(milliseconds: 200), (_) => _sync(false));
  }

  List<int> _digits(String p, int idx) {
    if (edits.containsKey(p)) return edits[p]!;
    final s = int.tryParse(p.substring(p.length - 6)) ?? idx;
    return List.generate(5, (i) => ((s * (i + 3) + i * 7) % 10).abs());
  }

  void _sync(bool force) {
    final now = DateTime.now();
    final info = PeriodEngine.getInfo(now);
    final newP = info['period'] as String;
    final newS = info['sec'] as int;
    if (force || newP != lastPeriod) {
      lastPeriod = newP;
      periods500 = PeriodEngine.past500(now);
      final hDigits = List.generate(
          periods500.length, (i) => _digits(periods500[i], i));
      pred = PredictionEngine.predict(
          hDigits, info['dayNum'] as int, info['idx'] as int);
      _sendOverlay(newP, newS, pred);
    }
    if (mounted) {
      setState(() {
        period = newP;
        sec = newS;
      });
    }
  }

  Future<void> _sendOverlay(String p, int s, List<int> d) async {
    if (await FlutterOverlayWindow.isActive()) {
      await FlutterOverlayWindow.shareData(
          jsonEncode({'p': p, 's': s, 'd': d}));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.paused) {
      if (await FlutterOverlayWindow.isPermissionGranted() &&
          !(await FlutterOverlayWindow.isActive())) {
        await FlutterOverlayWindow.showOverlay(
          enableDrag: true,
          overlayTitle: "Ultra Growth Wealth",
          overlayContent: "5D 1 Min",
          width: 720,
          height: 202,
        );
        await _sendOverlay(period, sec, pred);
      }
    } else if (state == AppLifecycleState.resumed) {
      if (await FlutterOverlayWindow.isActive()) {
        await FlutterOverlayWindow.closeOverlay();
      }
      _sync(true);
    }
  }
  void _openSettings() {
    int ePage = page;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setM) {
          final start = (ePage - 1) * 10;
          final list = periods500.skip(start).take(10).toList();
          final ctrls = List.generate(
            list.length,
            (r) => List.generate(
              5,
              (c) => TextEditingController(
                  text: _digits(list[r], start + r)[c].toString()),
            ),
          );
          return AlertDialog(
            backgroundColor: card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: border),
            ),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Edit History (A–E)",
                    style: TextStyle(
                        color: gold,
                        fontSize: 15,
                        fontWeight: FontWeight.bold)),
                Text("Page $ePage/50",
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              height: 380,
              child: Column(children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left, color: gold),
                      onPressed: ePage > 1
                          ? () => setM(() => ePage--)
                          : null,
                    ),
                    const Text("Select Page (1–50)",
                        style: TextStyle(color: Colors.white70, fontSize: 12)),
                    IconButton(
                      icon: const Icon(Icons.chevron_right, color: gold),
                      onPressed: ePage < 50
                          ? () => setM(() => ePage++)
                          : null,
                    ),
                  ],
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (_, r) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(list[r],
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 11)),
                          Row(
                            children: List.generate(
                              5,
                              (c) => Container(
                                width: 26,
                                height: 28,
                                margin: const EdgeInsets.only(left: 3),
                                child: TextField(
                                  controller: ctrls[r][c],
                                  keyboardType: TextInputType.number,
                                  maxLength: 1,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold),
                                  decoration: InputDecoration(
                                    counterText: "",
                                    contentPadding: EdgeInsets.zero,
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(5),
                                      borderSide:
                                          const BorderSide(color: border),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ]),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text("Cancel",
                    style: TextStyle(color: Colors.white60)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: gold),
                onPressed: () async {
                  for (int r = 0; r < list.length; r++) {
                    edits[list[r]] = List.generate(
                        5,
                        (c) => (int.tryParse(ctrls[r][c].text) ?? 0)
                            .clamp(0, 9));
                  }
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('edits', jsonEncode(edits));
                  _sync(true);
                  if (mounted) Navigator.pop(ctx);
                },
                child: const Text("Save",
                    style: TextStyle(
                        color: Colors.black, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sStr = sec.toString().padLeft(2, '0');
    final sum = pred.reduce((a, b) => a + b);
    final start = (page - 1) * 10;
    final rows = periods500.skip(start).take(10).toList();

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: const Color(0xFF0E1525),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              SizedBox(width: 32, height: 32, child: CustomPaint(painter: TLogoPainter())),
              const Text("Ultra Growth Wealth", style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
              GestureDetector(
                onTap: _openSettings,
                child: Container(
                  width: 35, height: 35,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: const LinearGradient(colors: [Color(0xFFF7C948), Color(0xFFB37E18)]), border: Border.all(color: Colors.white70)),
                  child: const Icon(Icons.person, color: Color(0xFF141B29), size: 21),
                ),
              ),
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF232F46))),
                  child: Row(children: [
                    Container(
                      width: 52, height: 52,
                      decoration: BoxDecoration(color: const Color(0xFF182236), borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
                      child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.token_outlined, color: gold, size: 22), Text("5D 1 Min", style: TextStyle(color: gold, fontSize: 9, fontWeight: FontWeight.bold))]),
                    ),
                    const SizedBox(width: 14),
                    const Text("5D 1 Min", style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
                  ]),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(14), border: Border.all(color: border)),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text("Upcoming\nlottery\nresult", style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600, height: 1.2)),
                    Row(children: [
                      ...List.generate(5, (i) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(children: [
                          CircleAvatar(radius: 15, backgroundColor: const Color(0xFFE9EDF5), child: Text("${pred[i]}", style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 14))),
                          const SizedBox(height: 2),
                          Text(['A', 'B', 'C', 'D', 'E'][i], style: const TextStyle(color: gold, fontSize: 11, fontWeight: FontWeight.bold)),
                        ]),
                      )),
                      const Padding(padding: EdgeInsets.only(bottom: 14, left: 3, right: 3), child: Text("=", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                      Padding(padding: const EdgeInsets.only(bottom: 14), child: CircleAvatar(radius: 16, backgroundColor: gold, child: Text("$sum", style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 13)))),
                    ]),
                  ]),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF232F46))),
                  child: Column(children: [
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text("Upcoming period", style: TextStyle(color: Colors.white70, fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(period, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                      ]),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        const Text("Time remaining", style: TextStyle(color: Colors.white70, fontSize: 12)),
                        const SizedBox(height: 4),
                        Row(children: [_tCell("0"), const SizedBox(width: 3), _tCell("0"), const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text(":", style: TextStyle(color: gold, fontWeight: FontWeight.bold))), _tCell(sStr[0]), const SizedBox(width: 3), _tCell(sStr[1])]),
                      ]),
                    ]),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
                      decoration: BoxDecoration(color: const Color(0xFF182030), borderRadius: BorderRadius.circular(14), border: Border.all(color: border, width: 2)),
                      child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: pred.map((d) => Container(
                        width: 46, height: 46, alignment: Alignment.center,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFE9EDF5), border: Border.all(color: border, width: 1.5)),
                        child: Text("$d", style: const TextStyle(color: Color(0xFF111827), fontSize: 22, fontWeight: FontWeight.w900)),
                      )).toList()),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(10), border: Border.all(color: border)),
                  child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.bar_chart_rounded, color: gold, size: 18), SizedBox(width: 8), Text("Game history", style: TextStyle(color: gold, fontWeight: FontWeight.bold, fontSize: 14))]),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(12)),
                  child: Column(children: [
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 22, vertical: 8), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text("Period", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 13)), Padding(padding: EdgeInsets.only(right: 28), child: Text("Result", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 13)))])),
                    const Divider(color: Color(0xFF232F46), height: 1),
                    ...List.generate(rows.length, (idx) {
                      final pStr = rows[idx];
                      final rDigits = _digits(pStr, start + idx);
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6.5),
                        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Text(pStr, style: const TextStyle(color: Colors.white, fontSize: 13, fontFeatures: [FontFeature.tabularFigures()])),
                          Row(children: rDigits.map((d) => Container(width: 22, height: 22, margin: const EdgeInsets.only(left: 4), alignment: Alignment.center, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE9EDF5)), child: Text("$d", style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.w900)))).toList()),
                        ]),
                      );
                    }),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    _pBtn(Icons.chevron_left, page > 1, () => setState(() => page--)),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 22), child: Text("$page/50", style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold))),
                    _pBtn(Icons.chevron_right, page < 50, () => setState(() => page++)),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _tCell(String c) => Container(width: 22, height: 26, alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0xFF1F293D), borderRadius: BorderRadius.circular(5)), child: Text(c, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)));
  Widget _pBtn(IconData ic, bool en, VoidCallback fn) => GestureDetector(onTap: en ? fn : null, child: Container(width: 36, height: 36, decoration: BoxDecoration(color: en ? gold : const Color(0xFF2A3447), borderRadius: BorderRadius.circular(8)), child: Icon(ic, color: en ? Colors.black : Colors.white38)));
}

class TLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawPath(Path()..moveTo(s.width * 0.1, s.height * 0.28)..lineTo(s.width * 0.9, s.height * 0.12)..lineTo(s.width * 0.65, s.height * 0.30)..lineTo(s.width * 0.22, s.height * 0.38)..close(), Paint()..color = Colors.white);
    canvas.drawPath(Path()..moveTo(s.width * 0.36, s.height * 0.36)..lineTo(s.width * 0.72, s.height * 0.28)..lineTo(s.width * 0.50, s.height * 0.44)..lineTo(s.width * 0.36, s.height * 0.90)..close(), Paint()..color = const Color(0xFFF5B82E));
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
class FloatingOverlayCard extends StatefulWidget {
  const FloatingOverlayCard({super.key});
  @override
  State<FloatingOverlayCard> createState() => _FloatingOverlayCardState();
}

class _FloatingOverlayCardState extends State<FloatingOverlayCard> {
  String p = "";
  int s = 59;
  List<int> d = '74801'.split('').map(int.parse).toList();
  Timer? t;
  bool ref = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    FlutterOverlayWindow.overlayListener.listen((ev) {
      if (ev != null && mounted) {
        final m = jsonDecode(ev.toString());
        setState(() {
          p = m['p'] ?? p;
          s = m['s'] ?? s;
          if (m['d'] != null) {
            d = (m['d'] as List).map((e) => int.parse(e.toString())).toList();
          }
        });
      }
    });
    t = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final info = PeriodEngine.getInfo(DateTime.now());
      if (mounted) {
        setState(() {
          p = info['period'];
          s = info['sec'];
        });
      }
    });
  }

  void _refresh() {
    setState(() => ref = true);
    final now = DateTime.now();
    final info = PeriodEngine.getInfo(now);
    final pList = PeriodEngine.past500(now);
    final hDigits = List.generate(2, (idx) {
      final seed = int.tryParse(pList[idx].substring(pList[idx].length - 6)) ?? idx;
      return List.generate(5, (i) => ((seed * (i + 3) + i * 7) % 10).abs());
    });
    setState(() {
      p = info['period'];
      s = info['sec'];
      d = PredictionEngine.predict(hDigits, info['dayNum'], info['idx']);
    });
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => ref = false);
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sStr = s.toString().padLeft(2, '0');
    return GestureDetector(
      onDoubleTap: () async => await FlutterOverlayWindow.closeOverlay(),
      onVerticalDragEnd: (det) async {
        if ((det.primaryVelocity ?? 0) > 600) {
          await FlutterOverlayWindow.closeOverlay();
        }
      },
      child: Material(
        color: Colors.transparent,
        child: Container(
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF111826),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF9E7B2F), width: 1.2),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Text("UPCOMING PERIOD",
                          style: TextStyle(
                              color: Colors.white60,
                              fontSize: 8.5,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2A2618),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: const Color(0xFF9E7B2F), width: 0.7),
                        ),
                        child: const Text("5D 1 Min",
                            style: TextStyle(
                                color: Color(0xFFF5B82E),
                                fontSize: 8,
                                fontWeight: FontWeight.bold)),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Row(children: [
                      Flexible(
                        child: Text(p,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 4),
                      GestureDetector(
                        onTap: _refresh,
                        child: Container(
                          width: 19,
                          height: 19,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF1D2638),
                            border: Border.all(
                                color: const Color(0xFF9E7B2F), width: 0.8),
                          ),
                          child: Icon(Icons.refresh,
                              size: 11,
                              color: ref
                                  ? Colors.white
                                  : const Color(0xFFF5B82E)),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                            color: const Color(0xFF1D2638),
                            borderRadius: BorderRadius.circular(5)),
                        child: Text("00:$sStr",
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold)),
                      ),
                    ]),
                  ],
                ),
              ),
              Expanded(
                flex: 5,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(5, (i) {
                    final val = d[i];
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 27,
                          height: 27,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF182234),
                            border: Border.all(
                                color: val % 2 == 0
                                    ? const Color(0xFF22C55E)
                                    : const Color(0xFFEF4444),
                                width: 2),
                          ),
                          child: Text("$val",
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(height: 2),
                        Text(['A', 'B', 'C', 'D', 'E'][i],
                            style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 9,
                                fontWeight: FontWeight.w600)),
                      ],
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
