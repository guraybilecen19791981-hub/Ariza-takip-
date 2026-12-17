part of 'main.dart';

// ---------------------------------------------------------------------------
// Oyunlar: Çikolata Konveyörü (30 sn) + haftalık skor tablosu
// ---------------------------------------------------------------------------
String gameWeekKey([DateTime? dd]) {
  final d = dd ?? DateTime.now();
  final t = DateTime.utc(d.year, d.month, d.day);
  final day = (t.weekday + 6) % 7; // Pazartesi = 0
  final thu = t.add(Duration(days: 3 - day));
  final firstThu = DateTime.utc(thu.year, 1, 4);
  final wk = 1 + ((thu.difference(firstThu).inDays - 3 + ((firstThu.weekday + 6) % 7)) / 7).round();
  return '${thu.year}-H${wk.toString().padLeft(2, '0')}';
}

Future<void> gameSave(int score) async {
  if (score <= 0) return;
  final me = currentUser;
  if (me == null) return;
  final wk = gameWeekKey();
  final id = '${me.uid}_$wk';
  try {
    final cur = await db.collection('gameScores').doc(id).get();
    final prev = (cur.data()?['score'] ?? 0) as int;
    if (prev >= score) return;
    await db.collection('gameScores').doc(id).set({'uid': me.uid, 'name': me.name, 'score': score, 'week': wk, 'at': FieldValue.serverTimestamp()});
  } catch (_) {/* skor yazılamazsa oyun yine oynandı */}
}

class _GChoc {
  double x;
  final int lane;
  final String type; // milk / gold / burnt
  double speed;
  bool dead = false;
  _GChoc(this.x, this.lane, this.type, this.speed);
}

class GamePage extends StatefulWidget {
  final AppUser me;
  const GamePage({super.key, required this.me});
  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  static const int lanes = 3;
  static const double gameTime = 30;
  Timer? _timer;
  bool _running = false;
  bool _over = false;
  double _timeLeft = gameTime;
  int _score = 0, _combo = 0, _maxMult = 1;
  final List<_GChoc> _chocs = [];
  double _spawnAcc = 0;
  double _w = 360, _h = 400;
  final _rng = math.Random();
  DateTime _last = DateTime.now();

  int get _mult => 1 + (_combo ~/ 4);

  void _start() {
    _chocs.clear();
    _score = 0;
    _combo = 0;
    _maxMult = 1;
    _timeLeft = gameTime;
    _spawnAcc = 0;
    _over = false;
    _running = true;
    _last = DateTime.now();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 33), _tick);
    setState(() {});
  }

  void _tick(Timer t) {
    final now = DateTime.now();
    final dt = (now.difference(_last).inMilliseconds / 1000).clamp(0.0, 0.05).toDouble();
    _last = now;
    _timeLeft -= dt;
    if (_timeLeft <= 0) {
      _timeLeft = 0;
      _end();
      return;
    }
    _spawnAcc += dt * 1000;
    final interval = math.max(300, 680 - _score * 9).toDouble();
    if (_spawnAcc >= interval) {
      _spawnAcc = 0;
      _spawn();
    }
    for (final c in _chocs) {
      if (c.dead) continue;
      c.x += c.speed * dt;
      if (c.x > _w + 6) {
        c.dead = true;
        if (c.type != 'burnt') _combo = 0;
      }
    }
    _chocs.removeWhere((c) => c.dead);
    if (mounted) setState(() {});
  }

  void _spawn() {
    final lane = _rng.nextInt(lanes);
    final r = _rng.nextDouble();
    String type = 'milk';
    if (_score >= 6 && r < 0.15) {
      type = 'burnt';
    } else if (r > 0.90) {
      type = 'gold';
    }
    _chocs.add(_GChoc(-46, lane, type, math.min(560, 230 + _score * 5).toDouble()));
  }

  void _tap(_GChoc c) {
    if (!_running || c.dead) return;
    if (c.type == 'burnt') {
      c.dead = true;
      _combo = 0;
      _timeLeft = math.max(0, _timeLeft - 2);
      setState(() {});
      return;
    }
    final pts = (c.type == 'gold' ? 3 : 1) * _mult;
    _score += pts;
    _combo++;
    if (_mult > _maxMult) _maxMult = _mult;
    c.dead = true;
    setState(() {});
  }

  void _end() {
    _running = false;
    _over = true;
    _timer?.cancel();
    gameSave(_score);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Color _col(String t) => t == 'gold' ? const Color(0xFFE8B14C) : (t == 'burnt' ? const Color(0xFF222222) : const Color(0xFF5A3824));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('🎮 Oyunlar', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          Text('${widget.me.name} · ${widget.me.roleLabel}', style: const TextStyle(fontSize: 12, color: Color(0xFFADB5BD))),
        ]),
        actions: [...commonActions(widget.me)],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Row(children: [
          _hud('Skor', '$_score'),
          const SizedBox(width: 8),
          _hud('Kombo', 'x$_mult'),
          const SizedBox(width: 8),
          _hud('Süre', _running ? '${_timeLeft.ceil()}' : '30'),
        ]),
        const SizedBox(height: 10),
        AspectRatio(
          aspectRatio: 0.95,
          child: LayoutBuilder(builder: (ctx, bc) {
            _w = bc.maxWidth;
            _h = bc.maxHeight;
            final laneTops = [0.30, 0.52, 0.74].map((f) => _h * f).toList();
            return ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                color: const Color(0xFF241711),
                child: Stack(children: [
                  for (int i = 0; i < lanes; i++)
                    Positioned(left: 0, right: 0, top: laneTops[i], child: Container(height: 18, color: const Color(0xFF7A4E2D))),
                  const Positioned(top: 8, right: 10, child: Text('🧑‍🍳', style: TextStyle(fontSize: 30))),
                  for (final c in _chocs)
                    Positioned(
                      left: c.x,
                      top: laneTops[c.lane] - 30,
                      child: GestureDetector(
                        onTap: () => _tap(c),
                        child: Container(
                          width: 42,
                          height: 34,
                          decoration: BoxDecoration(color: _col(c.type), borderRadius: BorderRadius.circular(8), boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 3))]),
                          alignment: Alignment.center,
                          child: Text(c.type == 'gold' ? '🪙' : (c.type == 'burnt' ? '🔥' : ''), style: const TextStyle(fontSize: 16)),
                        ),
                      ),
                    ),
                  if (!_running)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black.withOpacity(0.55),
                        alignment: Alignment.center,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(_over ? 'Süre doldu!' : 'Çikolata Konveyörü', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                          if (_over) Padding(padding: const EdgeInsets.all(6), child: Text('Skor: $_score · en iyi kombo x$_maxMult', style: const TextStyle(color: Color(0xFFE8B14C), fontWeight: FontWeight.w700))),
                          if (!_over) const Padding(padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8), child: Text('3 bant akar, hızlanır. 30 saniyede en çok puanı topla! Çikolatalara dokun, altın 🪙 bonus, yanık 🔥 −2 sn.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 13))),
                          const SizedBox(height: 8),
                          FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE8B14C), foregroundColor: const Color(0xFF2A1B00)), onPressed: _start, child: Text(_over ? 'Tekrar oyna 🔁' : 'Başla 🍫')),
                        ]),
                      ),
                    ),
                ]),
              ),
            );
          }),
        ),
        const SizedBox(height: 14),
        _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('🏆 Bu haftanın sıralaması', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const Text('Her pazartesi sıfırlanır', style: TextStyle(fontSize: 12, color: kMuted)),
          const SizedBox(height: 8),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db.collection('gameScores').where('week', isEqualTo: gameWeekKey()).snapshots(),
            builder: (context, snap) {
              final list = (snap.data?.docs ?? []).map((d) => d.data()).toList()..sort((a, b) => ((b['score'] ?? 0) as int).compareTo((a['score'] ?? 0) as int));
              if (list.isEmpty) return const Text('Bu hafta henüz skor yok. İlk sen ol! 🍫', style: TextStyle(color: kMuted));
              return Column(children: [
                for (int i = 0; i < list.length && i < 12; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      SizedBox(width: 30, child: Text(i == 0 ? '🥇' : i == 1 ? '🥈' : i == 2 ? '🥉' : '${i + 1}.')),
                      Expanded(child: Text('${list[i]['name'] ?? ''}', style: TextStyle(fontWeight: list[i]['uid'] == widget.me.uid ? FontWeight.w800 : FontWeight.normal))),
                      Text('${list[i]['score'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                  ),
              ]);
            },
          ),
        ])),
      ]),
    );
  }

  Widget _hud(String l, String v) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: const Color(0xFF00000014), borderRadius: BorderRadius.circular(10)),
          alignment: Alignment.center,
          child: Column(children: [Text(l, style: const TextStyle(fontSize: 11, color: kMuted)), Text(v, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))]),
        ),
      );
}
