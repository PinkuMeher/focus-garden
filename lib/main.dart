import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';

/// Focus Garden v1.1: a study timer that grows a plant while you focus.
/// One Flutter codebase for Android and iPhone.
///
/// Pick a session, plant the seed, keep the app open (bonus: phone
/// face-down for "deep focus"). Leave mid-session and the plant wilts.
/// Finish and the plant joins your garden forever. On-device only:
/// no account, no internet, no ads.
void main() => runApp(const FocusGardenApp());

class FocusGardenApp extends StatelessWidget {
  const FocusGardenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Focus Garden',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF101A13),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF7ED382),
          surface: Color(0xFF1A281E),
        ),
      ),
      home: const FocusGardenHome(),
    );
  }
}

class FocusGardenHome extends StatefulWidget {
  const FocusGardenHome({super.key});

  @override
  State<FocusGardenHome> createState() => _FocusGardenHomeState();
}

class _FocusGardenHomeState extends State<FocusGardenHome>
    with WidgetsBindingObserver {
  static const _plants = ['🌱', '🌿', '🌷', '🌻', '🌸', '🌼', '🪴', '🌺'];
  static const _presets = [15, 25, 45, 60];
  // name, emoji, petal colour, plants needed to unlock
  static const _species = [
    ('Sprout', '🌱', Color(0xFFF48FB1), 0),
    ('Sunflower', '🌻', Color(0xFFFFD54F), 3),
    ('Cherry', '🌸', Color(0xFFF8BBD0), 7),
    ('Hibiscus', '🌺', Color(0xFFE57373), 14),
    ('Lotus', '🪷', Color(0xFFBA68C8), 25),
  ];
  static const _quotes = [
    'Small steps every day grow big gardens 🌿',
    'Focus is a muscle. You are training it now 💪',
    'One session at a time. You have got this 🌞',
    'Future you says thanks for this session 🙏',
    'Distractions are weeds. Keep growing 🌻',
  ];

  SharedPreferences? _prefs;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  Timer? _ticker;

  int _selectedMinutes = 25;
  Duration _total = const Duration(minutes: 25);
  Duration _remaining = const Duration(minutes: 25);
  DateTime? _endTime;
  bool _running = false;
  bool _faceDown = false;
  int _distractions = 0;
  Duration _deepFocus = Duration.zero;
  DateTime? _lastTick;
  String _status = 'Pick a time, plant a seed, and focus. '
      'Leaving the app wilts your plant.';
  int _speciesIndex = 0;
  bool _isBreak = false;
  final TextEditingController _taskController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) {
        setState(() {
          _prefs = prefs;
          _speciesIndex = prefs.getInt('species') ?? 0;
        });
      }
    });
    _accelSub = accelerometerEventStream(
      samplingPeriod: SensorInterval.uiInterval,
    ).listen((event) {
      // Screen facing down: gravity pulls along -Z.
      final faceDown = event.z < -7;
      if (faceDown != _faceDown && mounted) {
        setState(() => _faceDown = faceDown);
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _accelSub?.cancel();
    _ticker?.cancel();
    _taskController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_running) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // The user left mid-session: the plant wilts a little.
      _distractions++;
      _remaining = _timeLeft();
      _status = 'You left the garden… your plant wilted a bit 🥀 '
          '($_distractions distraction${_distractions == 1 ? '' : 's'})';
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed) {
      _endTime = DateTime.now().add(_remaining);
      _lastTick = DateTime.now();
    }
  }

  Duration _timeLeft() {
    if (_endTime == null) return _remaining;
    final left = _endTime!.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  double get _progress {
    if (_total.inMilliseconds == 0) return 0;
    return 1 - _remaining.inMilliseconds / _total.inMilliseconds;
  }

  void _selectPreset(int minutes) {
    if (_running) {
      setState(() => _status = 'Finish or reset this session first 🌿');
      return;
    }
    setState(() {
      _isBreak = false;
      _selectedMinutes = minutes;
      _total = Duration(minutes: minutes);
      _remaining = _total;
      _distractions = 0;
      _deepFocus = Duration.zero;
      _status = 'Pick a time, plant a seed, and focus. '
          'Leaving the app wilts your plant.';
    });
  }

  void _selectCustom(double minutes) {
    if (_running) return;
    final value = minutes.round();
    setState(() {
      _selectedMinutes = value;
      _total = Duration(minutes: value);
      _remaining = _total;
      _isBreak = false;
    });
  }

  void _startBreak() {
    if (_running) return;
    setState(() {
      _isBreak = true;
      _selectedMinutes = 5;
      _total = const Duration(minutes: 5);
      _remaining = _total;
      _distractions = 0;
      _deepFocus = Duration.zero;
      _status = 'Break time ☕ Rest your eyes, stretch, drink water.';
    });
    _toggle();
  }

  void _toggle() {
    if (_running) {
      _ticker?.cancel();
      setState(() {
        _running = false;
        _remaining = _timeLeft();
        _status = 'Paused. Your plant is waiting 🌱';
      });
    } else {
      setState(() {
        _running = true;
        _endTime = DateTime.now().add(_remaining);
        _lastTick = DateTime.now();
      });
      _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
        final now = DateTime.now();
        if (_faceDown && _lastTick != null) {
          _deepFocus += now.difference(_lastTick!);
        }
        _lastTick = now;
        final left = _timeLeft();
        if (left <= Duration.zero) {
          _finish();
        } else if (mounted) {
          setState(() => _remaining = left);
        }
      });
    }
  }

  void _reset() {
    _ticker?.cancel();
    setState(() {
      _running = false;
      _remaining = _total;
      _distractions = 0;
      _deepFocus = Duration.zero;
      _status = 'Pick a time, plant a seed, and focus. '
          'Leaving the app wilts your plant.';
    });
  }

  Future<void> _finish() async {
    _ticker?.cancel();
    final prefs = _prefs;
    if (_isBreak) {
      if (await Vibration.hasVibrator()) {
        Vibration.vibrate(pattern: [0, 200, 100, 200]);
      }
      if (!mounted) return;
      setState(() {
        _running = false;
        _isBreak = false;
        _selectedMinutes = 25;
        _total = const Duration(minutes: 25);
        _remaining = _total;
        _status = 'Break over! Ready to grow another plant? 🌱';
      });
      return;
    }
    if (prefs != null) {
      final today = _dayString(DateTime.now());
      final yesterday =
          _dayString(DateTime.now().subtract(const Duration(days: 1)));
      final lastDay = prefs.getString('last_day') ?? '';
      final streak = prefs.getInt('streak') ?? 0;
      final newStreak = lastDay == today
          ? math.max(1, streak)
          : (lastDay == yesterday ? streak + 1 : 1);
      await prefs.setInt('plants', (prefs.getInt('plants') ?? 0) + 1);
      await prefs.setInt('total_minutes',
          (prefs.getInt('total_minutes') ?? 0) + _selectedMinutes);
      await prefs.setInt('deep_minutes',
          (prefs.getInt('deep_minutes') ?? 0) + _deepFocus.inMinutes);
      await prefs.setInt('streak', newStreak);
      await prefs.setString('last_day', today);
      await prefs.setInt('day_$today',
          (prefs.getInt('day_$today') ?? 0) + _selectedMinutes);
      await prefs.setInt('sessions_today',
          lastDay == today ? (prefs.getInt('sessions_today') ?? 0) + 1 : 1);
    }
    if (await Vibration.hasVibrator()) {
      Vibration.vibrate(pattern: [0, 150, 100, 150, 100, 300]);
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _remaining = _total;
      _distractions = 0;
      _deepFocus = Duration.zero;
      _status = 'Session complete! A new plant joined your garden 🎉';
    });
  }

  String get _quote =>
      _quotes[DateTime.now().day % _quotes.length];

  List<int> get _weekMinutes {
    final prefs = _prefs;
    return [
      for (var i = 6; i >= 0; i--)
        prefs?.getInt(
                'day_${_dayString(DateTime.now().subtract(Duration(days: i)))}') ??
            0,
    ];
  }

  String _dayString(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final prefs = _prefs;
    final plants = prefs?.getInt('plants') ?? 0;
    final totalMinutes = prefs?.getInt('total_minutes') ?? 0;
    final deepMinutes = prefs?.getInt('deep_minutes') ?? 0;
    final streak = prefs?.getInt('streak') ?? 0;
    final seconds = _remaining.inSeconds;
    final timer =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const Text('🌱 Focus Garden',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const Text('Grow a plant. Grow your focus.',
                  style: TextStyle(color: Colors.white60)),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final minutes in _presets)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text('$minutes min'),
                        selected: _selectedMinutes == minutes,
                        onSelected: (_) => _selectPreset(minutes),
                      ),
                    ),
                ],
              ),
              if (!_running) ...[
                Row(
                  children: [
                    const Text('Custom'),
                    Expanded(
                      child: Slider(
                        value: _selectedMinutes.toDouble().clamp(5, 120),
                        min: 5,
                        max: 120,
                        divisions: 23,
                        label: '$_selectedMinutes min',
                        onChanged: _selectCustom,
                      ),
                    ),
                    Text('$_selectedMinutes min'),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: TextField(
                    controller: _taskController,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      hintText: 'What are you focusing on? (optional)',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < _species.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: ChoiceChip(
                            label: Text(
                                '${_species[i].$2} ${_species[i].$1}'
                                '${plants < _species[i].$4 ? ' 🔒${_species[i].$4}' : ''}'),
                            selected: _speciesIndex == i,
                            onSelected: plants < _species[i].$4
                                ? null
                                : (_) {
                                    setState(() => _speciesIndex = i);
                                    _prefs?.setInt('species', i);
                                  },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SizedBox(
                height: 300,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A281E),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: CustomPaint(
                    painter: _PlantPainter(
                      progress: _progress,
                      wilted: _distractions > 0 && _running,
                      deepFocus: _faceDown && _running,
                      petalColor: _species[_speciesIndex].$3,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                timer,
                style: const TextStyle(
                    fontSize: 38,
                    color: Color(0xFF7ED382),
                    fontWeight: FontWeight.w600),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                child: Text(
                  _running
                      ? '${_taskController.text.isEmpty ? '' : '${_taskController.text} · '}'
                          '${(_progress * 100).toStringAsFixed(0)}% grown · '
                          '${_faceDown ? 'Deep focus 🌙' : 'phone face-down = deep focus'}'
                      : '$_status\n$_quote',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white60),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FilledButton(
                    onPressed: _toggle,
                    child: Text(_running
                        ? 'Pause'
                        : (_remaining == _total
                            ? 'Plant & start'
                            : 'Keep growing')),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: _reset,
                    child: const Text('Reset'),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: _running ? null : _startBreak,
                    child: const Text('☕ 5-min break'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '🔥 $streak-day streak · 🌿 $plants plants · '
                '⏱ $totalMinutes focus min · 🌙 $deepMinutes deep min',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              _WeekChart(minutes: _weekMinutes),
              const SizedBox(height: 6),
              Text(
                plants == 0
                    ? 'Your garden is empty — grow your first plant!'
                    : [
                        for (var i = 0; i < math.min(plants, 24); i++)
                          _plants[i % _plants.length],
                        if (plants > 24) ' +${plants - 24}',
                      ].join(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: plants == 0 ? 14 : 24,
                  color: plants == 0 ? Colors.white60 : null,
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

/// Draws the plant at its current growth stage.
class _PlantPainter extends CustomPainter {
  _PlantPainter({
    required this.progress,
    required this.wilted,
    required this.deepFocus,
    required this.petalColor,
  });

  final double progress;
  final bool wilted;
  final bool deepFocus;
  final Color petalColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final groundY = size.height * 0.86;
    final maxHeight = size.height * 0.62;
    final growth = math.max(0.04, progress);
    const accent = Color(0xFF7ED382);

    // Sun, or moon in deep focus.
    canvas.drawCircle(
      Offset(size.width - 52, 52),
      24,
      Paint()
        ..color = deepFocus
            ? const Color(0xFFDCE1F0)
            : const Color(0xFFF0C646),
    );

    // Soil.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - 90, groundY, 180, 26),
        const Radius.circular(13),
      ),
      Paint()..color = const Color(0xFF5D4037),
    );

    // Stem, leaning if wilted.
    final stemHeight = maxHeight * growth;
    final lean = wilted ? 26.0 : 0.0;
    final top = Offset(cx + lean, groundY - stemHeight);
    final stemPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = wilted ? const Color(0xFFA08C5A) : accent;
    canvas.drawLine(Offset(cx, groundY), top, stemPaint);

    // Leaves appear as the plant grows.
    final leafPaint = Paint()..color = stemPaint.color;
    final leaves = (growth * 6).floor();
    for (var i = 0; i < leaves; i++) {
      final fraction = 0.25 + 0.12 * i;
      final leafPos = Offset(
          cx + lean * fraction, groundY - stemHeight * fraction);
      final side = i.isEven ? -1.0 : 1.0;
      final leafSize = 16.0 + 4 * i;
      canvas.save();
      canvas.translate(leafPos.dx, leafPos.dy);
      canvas.rotate(side * -35 * math.pi / 180);
      canvas.drawOval(
        Rect.fromLTWH(side < 0 ? -leafSize * 1.6 : 0, -leafSize * 0.45,
            leafSize * 1.6, leafSize * 0.9),
        leafPaint,
      );
      canvas.restore();
    }

    // Flower blooms near the end of the session.
    if (growth > 0.8) {
      final bloom = (growth - 0.8) / 0.2;
      final petalPaint = Paint()..color = petalColor;
      for (var i = 0; i < 6; i++) {
        final angle = i * 60 * math.pi / 180;
        canvas.drawCircle(
          top + Offset(math.cos(angle) * 16 * bloom,
              math.sin(angle) * 16 * bloom),
          13 * bloom + 2,
          petalPaint,
        );
      }
      canvas.drawCircle(
          top, 10 * bloom + 2, Paint()..color = const Color(0xFFFFD54F));
    } else if (growth < 0.12) {
      // Seed stage.
      canvas.drawCircle(Offset(cx, groundY - 6), 8,
          Paint()..color = const Color(0xFFBCAA8C));
    }
  }

  @override
  bool shouldRepaint(_PlantPainter old) =>
      old.progress != progress ||
      old.wilted != wilted ||
      old.deepFocus != deepFocus ||
      old.petalColor != petalColor;
}


/// Last 7 days of focus minutes as a tiny bar chart.
class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.minutes});

  final List<int> minutes;

  @override
  Widget build(BuildContext context) {
    final maxValue = minutes.fold(1, math.max);
    const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final today = DateTime.now();
    return Column(
      children: [
        const Text('Last 7 days',
            style: TextStyle(color: Colors.white60, fontSize: 12)),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 7; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Column(
                  children: [
                    Text('${minutes[i]}',
                        style: const TextStyle(fontSize: 10)),
                    Container(
                      width: 22,
                      height: 6 + 28 * minutes[i] / maxValue,
                      decoration: BoxDecoration(
                        color: i == 6
                            ? const Color(0xFF7ED382)
                            : const Color(0xFF3D5A45),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    Text(
                      dayNames[today
                              .subtract(Duration(days: 6 - i))
                              .weekday -
                          1],
                      style: const TextStyle(
                          fontSize: 10, color: Colors.white60),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
