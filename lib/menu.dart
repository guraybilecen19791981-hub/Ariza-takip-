part of 'main.dart';

// ---------------------------------------------------------------------------
// Ana menü: bölümler gruplu kutular halinde (web ile aynı gruplar). Kişi sadece yetkili olduğu bölümleri görür.
// Kutudaki kırmızı rozet yalnız dikkat gereken sayıyı gösterir (duruş / arıza, açık arıza, onay, sahipsiz talep).
// ---------------------------------------------------------------------------

const List<MapEntry<String, List<String>>> kMenuGroups = [
  MapEntry('Üretim', ['hat', 'uretim', 'tesis', 'teknik']),
  MapEntry('Paketleme ve depo', ['paketleme', 'paletleme', 'kolipalet', 'sevk']),
  MapEntry('Kalite ve onay', ['onay', 'malkabul']),
  MapEntry('Ofis ve süreçler', ['surec', 'lojistik']),
  MapEntry('Mola', ['oyun']),
  MapEntry('Yönetim', ['yonetim', 'ariza']),
];
const Map<String, String> kMenuTitle = {
  'hat': 'Sargı makineleri',
  'uretim': 'Üretim makineleri',
  'tesis': 'Tesis ekipmanları',
  'teknik': 'Arızalar',
  'paketleme': 'Paketleme',
  'paletleme': 'Paletleme',
  'kolipalet': 'Koli / palet hesabı',
  'sevk': 'Günlük sevkler',
  'malkabul': 'Mal kabul',
  'lojistik': 'Lojistik maliyet',
  'oyun': 'Oyunlar',
  'onay': 'Görsel onaylar',
  'surec': 'Süreç takibi',
  'yonetim': 'Kullanıcılar',
  'ariza': 'Arıza',
};
const Map<String, IconData> kMenuIcon = {
  'hat': Icons.precision_manufacturing_outlined,
  'uretim': Icons.factory_outlined,
  'tesis': Icons.settings_input_component_outlined,
  'teknik': Icons.build_circle_outlined,
  'paketleme': Icons.inventory_2_outlined,
  'paletleme': Icons.layers_outlined,
  'kolipalet': Icons.straighten,
  'sevk': Icons.local_shipping_outlined,
  'malkabul': Icons.move_to_inbox_outlined,
  'lojistik': Icons.route_outlined,
  'oyun': Icons.videogame_asset_outlined,
  'onay': Icons.fact_check_outlined,
  'surec': Icons.swap_horiz,
  'yonetim': Icons.manage_accounts_outlined,
  'ariza': Icons.build_outlined,
};
const Map<String, Color> kMenuColor = {
  'hat': Color(0xFF2B8A3E),
  'uretim': Color(0xFFC92A2A),
  'tesis': Color(0xFF0B7285),
  'teknik': Color(0xFFC92A2A),
  'paketleme': Color(0xFFC2410C),
  'paletleme': Color(0xFF1D4ED8),
  'kolipalet': Color(0xFF6B4F00),
  'sevk': Color(0xFF1D4ED8),
  'malkabul': Color(0xFF0B7285),
  'lojistik': Color(0xFF0F766E),
  'oyun': Color(0xFFB35C00),
  'onay': Color(0xFFB35C00),
  'surec': Color(0xFF7048E8),
  'yonetim': Color(0xFF374151),
  'ariza': Color(0xFF374151),
};

class AppMenuPage extends StatefulWidget {
  final AppUser me;
  final List<String> modules;
  final void Function(String) open;
  const AppMenuPage({super.key, required this.me, required this.modules, required this.open});
  @override
  State<AppMenuPage> createState() => _AppMenuPageState();
}

class _AppMenuPageState extends State<AppMenuPage> {
  final Map<String, String> _sub = {};
  final Map<String, int> _badge = {};
  final List<StreamSubscription> _subs = [];

  bool _has(String m) => widget.modules.contains(m);

  @override
  void initState() {
    super.initState();
    final me = widget.me;
    // Makineler: duruşta / arızalı sayısı
    if (_has('hat') || _has('uretim') || _has('tesis')) {
      _subs.add(MachineOps.col.snapshots().listen((s) {
        final ms = s.docs.map((d) => LineMachine.fromDoc(d)).toList();
        for (final g in [kSargi, kUretim, kTesis]) {
          final key = g == kSargi ? 'hat' : (g == kUretim ? 'uretim' : 'tesis');
          final l = ms.where((m) => m.group == g.key).toList();
          final stop = l.where((m) => !m.running && !m.off).length, flt = l.where((m) => m.hasFault || m.hasNsFault).length;
          _sub[key] = '${l.length} ${g == kTesis ? 'ekipman' : 'makine'}${stop > 0 ? ' · $stop duruşta' : ''}${flt > 0 ? ' · $flt arızalı' : ''}';
          _badge[key] = stop + flt;
        }
        if (mounted) setState(() {});
      }, onError: (_) {}));
    }
    if (_has('teknik')) {
      _subs.add(MFaultOps.col.where('status', whereIn: kMFaultOpen).snapshots().listen((s) {
        _badge['teknik'] = s.size;
        _sub['teknik'] = s.size > 0 ? '${s.size} açık arıza' : 'Açık arıza yok';
        if (mounted) setState(() {});
      }, onError: (_) {}));
    }
    if (_has('paketleme')) {
      _subs.add(db.collection('packOrders').where('status', whereIn: ['calisiyor', 'durdu']).snapshots().listen((s) {
        final d = s.docs.where((x) => x.data()['status'] == 'durdu').length;
        _sub['paketleme'] = '${s.size} aktif sipariş${d > 0 ? ' · $d durdu' : ''}';
        _badge['paketleme'] = d;
        if (mounted) setState(() {});
      }, onError: (_) {}));
    }
    if (_has('onay')) {
      var p = 0, j = 0;
      void upd() {
        _badge['onay'] = p + j;
        _sub['onay'] = p + j > 0 ? '${p + j} onay bekliyor' : 'Onay bekleyen yok';
        if (mounted) setState(() {});
      }

      int sum(QuerySnapshot<Map<String, dynamic>> s) => s.docs.fold(0, (a, d) => a + _int(d.data()['pendingApprovals']));
      _subs.add(db.collection('packOrders').where('pendingApprovals', isGreaterThan: 0).snapshots().listen((s) {
        p = sum(s);
        upd();
      }, onError: (_) {}));
      _subs.add(MachineOps.jobs.where('pendingApprovals', isGreaterThan: 0).snapshots().listen((s) {
        j = sum(s);
        upd();
      }, onError: (_) {}));
    }
    if (_has('surec')) {
      _subs.add(SurecOps.cfgStream().listen((_) {}, onError: (_) {}));
      _subs.add(SurecOps.openTasks().listen((l) {
        final my = SurecOps.myDepts(me);
        final un = l.where((t) => t.status == 'bekliyor' && my.contains(t.toDept)).length;
        final op = l.where((t) => my.contains(t.toDept)).length;
        _badge['surec'] = un;
        _sub['surec'] = un > 0 ? '$un sahipsiz talep' : '$op açık talep';
        if (mounted) setState(() {});
      }, onError: (_) {}));
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final groups = <MapEntry<String, List<String>>>[];
    for (final g in kMenuGroups) {
      final l = g.value.where(_has).toList();
      if (l.isNotEmpty) groups.add(MapEntry(g.key, l));
    }
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Bind Takip', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          Text('${me.name} · ${me.roleLabel}', style: const TextStyle(fontSize: 12, color: Color(0xFFADB5BD))),
        ]),
        actions: [...commonActions(me)],
      ),
      body: LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 600 ? 3 : 2);
        return ListView(padding: const EdgeInsets.fromLTRB(14, 6, 14, 24), children: [
          for (final g in groups) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
              child: Text(g.key.toUpperCase(), style: const TextStyle(fontSize: 12, letterSpacing: .8, color: kMuted, fontWeight: FontWeight.w700)),
            ),
            GridView.count(
              crossAxisCount: cols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.45,
              children: [for (final m in g.value) _tile(m)],
            ),
          ],
        ]);
      }),
    );
  }

  Widget _tile(String m) {
    final c = kMenuColor[m] ?? kDark, b = _badge[m] ?? 0, sub = _sub[m] ?? '';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => widget.open(m),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE3E6EA))),
          child: Stack(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: c.withOpacity(.1), borderRadius: BorderRadius.circular(10)),
                child: Icon(kMenuIcon[m] ?? Icons.apps, color: c, size: 24),
              ),
              const Spacer(),
              Text(kMenuTitle[m] ?? m, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
              if (sub.isNotEmpty)
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: b > 0 ? const Color(0xFFC92A2A) : kMuted)),
            ]),
            if (b > 0)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xFFC92A2A), borderRadius: BorderRadius.circular(999)),
                  child: Text('$b', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
