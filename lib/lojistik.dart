part of 'main.dart';

// ---------------------------------------------------------------------------
// Lojistik maliyet (uygulama): web panelle aynı hesap ve kayıtlar (lojistik koleksiyonu,
// config/lojistik ayarları). Hazırlayan bölge bazlı lojistik maliyet % hesaplar, onaya yollar;
// Yönetir yetkili onaylar ya da revize ister. Kayıt anındaki kur / mazot / fiyatlar dondurulur.
// Yetki: Girer = hesap yapar/kaydeder/düzenler · Yönetir = onaylar. Silme herkeste.
// ---------------------------------------------------------------------------

const int kLjKp = 165; // 1 palet = 165 koli (oto palet hesabı)

bool ljCanEdit(AppUser me) => me.isAdmin || me.can('lojistik', 'gir');
bool ljCanApprove(AppUser me) => me.isAdmin || me.can('lojistik', 'yonet');

double ljP(dynamic v) {
  var s = (v ?? '').toString().trim().replaceAll(' ', '');
  if (s.isEmpty) return 0;
  if (s.contains(',') && s.contains('.')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else {
    s = s.replaceAll(',', '.');
  }
  return double.tryParse(s) ?? 0;
}

String _ljGrp(String intPart) {
  final b = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    if (i > 0 && (intPart.length - i) % 3 == 0) b.write('.');
    b.write(intPart[i]);
  }
  return b.toString();
}

String ljF(num n) {
  final v = n.round();
  final neg = v < 0;
  return '₺${neg ? '-' : ''}${_ljGrp(v.abs().toString())}';
}

String ljF2(num n) {
  final r = (n * 100).round() / 100;
  final neg = r < 0;
  final a = r.abs();
  final ip = a.floor();
  final fp = ((a - ip) * 100).round();
  return '${neg ? '-' : ''}${_ljGrp(ip.toString())},${fp.toString().padLeft(2, '0')}';
}

int ljAutoPalet(num koli) {
  if (koli <= 0) return 0;
  final raw = koli / kLjKp;
  final f = raw - raw.floor();
  return raw.floor() + (f > 0.3 ? 1 : 0);
}

String ljNo(dynamic n) => 'No ${(int.tryParse('${n ?? 0}') ?? 0).toString().padLeft(4, '0')}';

// Durum rozet renkleri
const Map<String, List<dynamic>> _ljSt = {
  'bekliyor': ['Onay bekliyor', Color(0xFFFEF9C3), Color(0xFF854D0E)],
  'onay': ['Onaylandı', Color(0xFFDCFCE7), Color(0xFF166534)],
  'revize': ['Revize istendi', Color(0xFFFEE2E2), Color(0xFFB91C1C)],
};
List<dynamic> ljStOf(String s) => _ljSt[s] ?? _ljSt['bekliyor']!;

// Lojistik % rengi: <5 yeşil, <10 sarı, üstü kırmızı
List<Color> ljPcCls(double pc) => pc < 5
    ? const [Color(0xFFDCFCE7), Color(0xFF166534)]
    : pc < 10
        ? const [Color(0xFFFEF9C3), Color(0xFF854D0E)]
        : const [Color(0xFFFEE2E2), Color(0xFFB91C1C)];

double ljUSat(_LjUrun u) => u.koliN * u.koliIciN * u.birimN;

class _LjUrun {
  final urun = TextEditingController();
  final koli = TextEditingController();
  final koliIci = TextEditingController();
  final birim = TextEditingController();
  _LjUrun({String u = '', double k = 0, double ki = 0, double b = 0}) {
    urun.text = u;
    if (k > 0) koli.text = k.round().toString();
    if (ki > 0) koliIci.text = ki.round().toString();
    if (b > 0) birim.text = ljF2(b);
  }
  double get koliN => ljP(koli.text);
  double get koliIciN => ljP(koliIci.text);
  double get birimN => ljP(birim.text);
  Map<String, dynamic> snap() => {'urun': urun.text.trim(), 'koli': koliN, 'koliIci': koliIciN, 'birim': birimN};
  void dispose() {
    urun.dispose();
    koli.dispose();
    koliIci.dispose();
    birim.dispose();
  }
}

class _LjBlock {
  String il;
  double palet;
  bool paletManual;
  String tip; // dis | bind
  final palCtrl = TextEditingController();
  List<_LjUrun> urunler;
  _LjBlock({this.il = '', this.palet = 0, this.paletManual = false, this.tip = 'dis', List<_LjUrun>? urunler}) : urunler = urunler ?? [_LjUrun()] {
    palCtrl.text = palet > 0 ? palet.round().toString() : '0';
  }
  void dispose() {
    palCtrl.dispose();
    for (final u in urunler) {
      u.dispose();
    }
  }
}

class _LjUF {
  final kod = TextEditingController();
  final fiyat = TextEditingController();
  _LjUF({String k = '', double f = 0}) {
    kod.text = k;
    if (f > 0) fiyat.text = ljF2(f);
  }
  double get fiyatN => ljP(fiyat.text);
  void dispose() {
    kod.dispose();
    fiyat.dispose();
  }
}

class LojistikHome extends StatefulWidget {
  final AppUser me;
  const LojistikHome({super.key, required this.me});
  @override
  State<LojistikHome> createState() => _LojistikHomeState();
}

class _LojistikHomeState extends State<LojistikHome> {
  Map<String, dynamic>? _cfg; // null = yükleniyor
  List<Map<String, dynamic>> _list = [];
  List<AppUser> _users = [];
  final List<StreamSubscription> _subs = [];
  final _musteri = TextEditingController();
  final _hazNot = TextEditingController();
  final _search = TextEditingController();
  String _onayHedef = '';
  String _editId = '';
  List<_LjUF> _uf = [];
  List<_LjBlock> _blocks = [];

  AppUser get me => widget.me;

  @override
  void initState() {
    super.initState();
    _subs.add(db.collection('config').doc('lojistik').snapshots().listen((d) {
      if (!mounted) return;
      setState(() => _cfg = d.data() ?? {'kur': 0, 'mazot': 0, 'bindPalet': 0, 'regions': [], 'sarf': []});
    }, onError: (_) {}));
    _subs.add(db.collection('lojistik').orderBy('createdAt', descending: true).limit(500).snapshots().listen((s) {
      if (!mounted) return;
      setState(() => _list = s.docs.map((d) => {'id': d.id, ...d.data()}).toList());
    }, onError: (_) {}));
    _subs.add(db.collection('users').snapshots().listen((s) {
      if (!mounted) return;
      setState(() => _users = s.docs.map((d) => AppUser.fromDoc(d)).toList());
    }, onError: (_) {}));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _musteri.dispose();
    _hazNot.dispose();
    _search.dispose();
    for (final b in _blocks) {
      b.dispose();
    }
    for (final u in _uf) {
      u.dispose();
    }
    super.dispose();
  }

  double get _kur => ljP(_cfg?['kur']);
  double get _mazot => ljP(_cfg?['mazot']);
  double get _bindPalet => ljP(_cfg?['bindPalet']);
  List<Map<String, dynamic>> get _regions => ((_cfg?['regions'] as List?) ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  List<Map<String, dynamic>> get _sarf => ((_cfg?['sarf'] as List?) ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  double get _sarfPP => _sarf.fold<double>(0, (a, s) => a + ljP(s['usd'])) * _kur;
  List<AppUser> get _approvers => _users.where((u) => u.role != 'bekliyor' && (u.isAdmin || u.can('lojistik', 'yonet'))).toList()
    ..sort((a, b) => a.name.compareTo(b.name));

  double _tasima(_LjBlock b) {
    if (b.tip == 'bind') return _bindPalet;
    final r = _regions.where((x) => x['il'] == b.il).firstOrNull;
    return r == null ? 0 : ljP(r['fiyat']);
  }

  // Blok hesabı: {tasima, perPalet, koliTop, loj, sat, pc}; oto palet (elle girilmemişse) burada belirlenir
  Map<String, double> _blockCalc(_LjBlock b) {
    final tasima = _tasima(b);
    final perPalet = tasima + _sarfPP;
    final koliTop = b.urunler.fold<double>(0, (a, u) => a + u.koliN);
    if (!b.paletManual) b.palet = ljAutoPalet(koliTop).toDouble();
    final loj = perPalet * b.palet;
    final sat = b.urunler.fold<double>(0, (a, u) => a + ljUSat(u));
    return {'tasima': tasima, 'perPalet': perPalet, 'koliTop': koliTop, 'loj': loj, 'sat': sat, 'pc': sat > 0 ? loj / sat * 100 : 0};
  }

  void _resetDraft() {
    for (final b in _blocks) {
      b.dispose();
    }
    for (final u in _uf) {
      u.dispose();
    }
    _musteri.clear();
    _hazNot.clear();
    _onayHedef = '';
    _editId = '';
    _uf = [];
    _blocks = [];
  }

  void _addBlock() {
    final regs = _regions;
    setState(() => _blocks.add(_LjBlock(il: regs.isNotEmpty ? '${regs.first['il']}' : '')));
  }

  // Ürün koduna göre bu hesaba özel fiyatı bul (büyük/küçük harf duyarsız)
  void _applyUf(_LjUrun u) {
    final key = u.urun.text.trim().toLowerCase();
    if (key.isEmpty) return;
    final m = _uf.where((x) => x.kod.text.trim().isNotEmpty && x.kod.text.trim().toLowerCase() == key).firstOrNull;
    if (m != null && m.fiyatN > 0) u.birim.text = ljF2(m.fiyatN);
  }

  Future<void> _save() async {
    if (!ljCanEdit(me)) return;
    if (_blocks.isEmpty) {
      toast('Önce bölge ekleyin.');
      return;
    }
    final hedef = _approvers.where((u) => u.uid == _onayHedef).firstOrNull;
    if (hedef == null) {
      toast('Onaya gönderilecek kişiyi seçin.');
      return;
    }
    double tSat = 0, tLoj = 0;
    final snap = <Map<String, dynamic>>[];
    for (final b in _blocks) {
      final c = _blockCalc(b);
      tSat += c['sat']!;
      tLoj += c['loj']!;
      snap.add({'il': b.il, 'palet': b.palet, 'tip': b.tip, 'loj': c['loj'], 'sat': c['sat'], 'pc': c['pc'], 'urunler': b.urunler.map((u) => u.snap()).toList()});
    }
    final common = {
      'musteri': _musteri.text.trim().isEmpty ? '(isimsiz)' : _musteri.text.trim(),
      'status': 'bekliyor',
      'sat': tSat,
      'loj': tLoj,
      'pc': tSat > 0 ? tLoj / tSat * 100 : 0,
      'kur': _kur,
      'mazot': _mazot,
      'bindPalet': _bindPalet,
      'sarfP': _sarfPP,
      'hazNot': _hazNot.text.trim(),
      'onayHedefUid': hedef.uid,
      'onayHedefName': hedef.name,
      'onayBy': '',
      'onayByUid': '',
      'onayNot': '',
      'onayAt': null,
      'blocks': snap,
    };
    try {
      if (_editId.isNotEmpty) {
        await db.collection('lojistik').doc(_editId).update({...common, 'updatedAt': FieldValue.serverTimestamp()});
        toast('Hesap güncellendi, yeniden onaya yollandı');
      } else {
        final no = _list.fold<int>(0, (m, x) => math.max(m, int.tryParse('${x['no'] ?? 0}') ?? 0)) + 1;
        await db.collection('lojistik').add({...common, 'no': no, 'gun': dayKey(DateTime.now()), 'createdBy': me.name, 'createdByUid': me.uid, 'createdAt': FieldValue.serverTimestamp()});
        toast('Hesap kaydedildi, onaya yollandı');
      }
      setState(_resetDraft);
    } catch (e) {
      toast('Kaydedilemedi: $e');
    }
  }

  void _editLoad(Map<String, dynamic> h) {
    if (!(ljCanEdit(me) && me.uid == h['createdByUid'])) {
      toast('Bu kaydı yalnız hazırlayanı düzenleyebilir.');
      return;
    }
    _resetDraft();
    _musteri.text = '${h['musteri'] ?? ''}' == '(isimsiz)' ? '' : '${h['musteri'] ?? ''}';
    _hazNot.text = '${h['hazNot'] ?? ''}';
    _onayHedef = '${h['onayHedefUid'] ?? ''}';
    _editId = '${h['id']}';
    _blocks = ((h['blocks'] as List?) ?? []).whereType<Map>().map((b) {
      return _LjBlock(
        il: '${b['il'] ?? ''}',
        palet: ljP(b['palet']),
        paletManual: true,
        tip: '${b['tip'] ?? 'dis'}',
        urunler: ((b['urunler'] as List?) ?? []).whereType<Map>().map((u) => _LjUrun(u: '${u['urun'] ?? ''}', k: ljP(u['koli']), ki: ljP(u['koliIci']), b: ljP(u['birim']))).toList(),
      );
    }).toList();
    if (_blocks.isEmpty) _blocks = [_LjBlock(il: _regions.isNotEmpty ? '${_regions.first['il']}' : '')];
    setState(() {});
    toast('${ljNo(h['no'])} düzenlemeye açıldı');
  }

  Future<void> _decide(Map<String, dynamic> h, bool ok) async {
    final note = await askText(context, ok ? 'Hesabı onayla' : 'Revize iste', 'Not (isteğe bağlı)', ok: ok ? 'Onayla' : 'Revize iste');
    if (note == null) return;
    try {
      await db.collection('lojistik').doc('${h['id']}').update({
        'status': ok ? 'onay' : 'revize',
        'onayBy': me.name,
        'onayByUid': me.uid,
        'onayNot': note.trim(),
        'onayAt': FieldValue.serverTimestamp(),
      });
      toast(ok ? 'Onaylandı' : 'Revize istendi');
    } catch (e) {
      toast('Kaydedilemedi: $e');
    }
  }

  Future<void> _delete(Map<String, dynamic> h) async {
    if (!await confirm(context, 'Kayıt silinsin mi?', '"${h['musteri'] ?? ''}" (${ljNo(h['no'])}) kalıcı olarak silinir.', 'Sil')) return;
    try {
      await db.collection('lojistik').doc('${h['id']}').delete();
      toast('Silindi');
    } catch (e) {
      toast('Silinemedi: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final appr = ljCanApprove(me);
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('🚚 Lojistik maliyet', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          Text('${me.name} · ${me.roleLabel}', style: const TextStyle(fontSize: 12, color: Color(0xFFADB5BD))),
        ]),
        actions: [
          if (appr) IconButton(tooltip: 'Ayarlar', onPressed: _cfg == null ? null : _openSettings, icon: const Icon(Icons.settings)),
          ...commonActions(me),
        ],
      ),
      body: _cfg == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 40), children: [
              // üst şerit
              Wrap(spacing: 10, runSpacing: 10, children: [
                _kvBox('Dolar kuru (USD/TRY)', '₺${ljF2(_kur)}'),
                _kvBox('Tekirdağ mazot (₺/lt)', '₺${ljF2(_mazot)}'),
                _kvBox('Bind ₺/palet', '₺${ljF2(_bindPalet)}'),
              ]),
              const SizedBox(height: 14),
              if (ljCanEdit(me)) _editCard(),
              _listCard(),
            ]),
    );
  }

  Widget _kvBox(String l, String v) => Container(
        width: 165,
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFEEF0F3)), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l, style: const TextStyle(fontSize: 12, color: kMuted)),
          Text(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _h(String t) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(t.toUpperCase(), style: const TextStyle(fontSize: 11, letterSpacing: .5, color: kMuted, fontWeight: FontWeight.w800)));

  Widget _editCard() {
    final apprs = _approvers;
    double tSat = 0, tLoj = 0;
    for (final b in _blocks) {
      final c = _blockCalc(b);
      tSat += c['sat']!;
      tLoj += c['loj']!;
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFEEF0F3)), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: _h(_editId.isEmpty ? 'Yeni hesap' : '✏️ Hesabı düzenle')),
          if (_editId.isNotEmpty) TextButton(onPressed: () => setState(_resetDraft), child: const Text('yeni hesaba dön')),
        ]),
        TextField(controller: _musteri, decoration: const InputDecoration(labelText: 'Müşteri / sipariş', isDense: true, hintText: 'ör. Migros - çok bölge')),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: apprs.any((u) => u.uid == _onayHedef) ? _onayHedef : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Onaya gönderilecek kişi', isDense: true),
          items: apprs.map((u) => DropdownMenuItem(value: u.uid, child: Text(u.name))).toList(),
          onChanged: (v) => setState(() => _onayHedef = v ?? ''),
        ),
        if (apprs.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 4), child: Text('Önce bir kullanıcıya "Lojistik maliyet: Yönetir" yetkisi verin.', style: TextStyle(fontSize: 11, color: Color(0xFFB91C1C)))),
        const SizedBox(height: 12),
        _h('Ürün fiyat listesi · bu hesaba özel'),
        const Text('Ürün kodu + KDV birim fiyat gir; aşağıda kodu yazınca fiyat otomatik gelir.', style: TextStyle(fontSize: 11, color: kMuted)),
        const SizedBox(height: 6),
        for (var i = 0; i < _uf.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Expanded(flex: 3, child: TextField(controller: _uf[i].kod, decoration: const InputDecoration(labelText: 'Ürün kodu / adı', isDense: true))),
              const SizedBox(width: 6),
              Expanded(flex: 2, child: TextField(controller: _uf[i].fiyat, keyboardType: const TextInputType.numberWithOptions(decimal: true), textAlign: TextAlign.right, decoration: const InputDecoration(labelText: 'Birim ₺', isDense: true))),
              IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _uf.removeAt(i).dispose())),
            ]),
          ),
        OutlinedButton.icon(onPressed: () => setState(() => _uf.add(_LjUF())), icon: const Icon(Icons.add, size: 18), label: const Text('Ürün fiyatı ekle')),
        const SizedBox(height: 12),
        for (var bi = 0; bi < _blocks.length; bi++) _blockWidget(bi),
        OutlinedButton.icon(onPressed: _addBlock, icon: const Icon(Icons.add_location_alt_outlined, size: 18), label: const Text('Bölge ekle')),
        const SizedBox(height: 12),
        TextField(controller: _hazNot, decoration: const InputDecoration(labelText: 'Hazırlayan notu (isteğe bağlı)', isDense: true)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.only(top: 12),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF1F3F5), width: 2))),
          child: Wrap(spacing: 18, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _totCell('Toplam satış', ljF(tSat)),
            _totCell('Toplam lojistik', ljF(tLoj)),
            _totCell('Genel lojistik %', '%${ljF2(tSat > 0 ? tLoj / tSat * 100 : 0)}'),
            FilledButton(style: FilledButton.styleFrom(backgroundColor: kOrange), onPressed: _save, child: const Text('Kaydet ve onaya yolla')),
          ]),
        ),
      ]),
    );
  }

  Widget _totCell(String l, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(l, style: const TextStyle(fontSize: 13, color: kMuted)),
        Text(v, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      ]);

  Widget _blockWidget(int bi) {
    final b = _blocks[bi];
    final c = _blockCalc(b);
    final regs = _regions;
    final pc = ljPcCls(c['pc']!);
    if (!b.paletManual) b.palCtrl.text = b.palet.round().toString();
    final ils = regs.map((r) => '${r['il']}').toList();
    if (b.il.isEmpty && ils.isNotEmpty) b.il = ils.first;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFFAFBFC), border: Border.all(color: const Color(0xFFE5E7EB)), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              value: ils.contains(b.il) ? b.il : (ils.isNotEmpty ? ils.first : null),
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Bölge', isDense: true),
              items: ils.map((il) => DropdownMenuItem(value: il, child: Text(il, overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (v) => setState(() => b.il = v ?? b.il),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(tooltip: 'Bölgeyi sil', icon: const Icon(Icons.close, color: Color(0xFFB91C1C)), onPressed: () => setState(() => _blocks.removeAt(bi).dispose())),
        ]),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          SizedBox(
            width: 92,
            child: TextField(
              controller: b.palCtrl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              decoration: InputDecoration(labelText: 'Palet ${b.paletManual ? '(elle)' : '· oto'}', isDense: true),
              onChanged: (v) => setState(() {
                b.palet = ljP(v);
                b.paletManual = true;
              }),
            ),
          ),
          TextButton(onPressed: () => setState(() => b.paletManual = false), child: const Text('↺ oto', style: TextStyle(fontSize: 12))),
          const Spacer(),
          SizedBox(
            width: 150,
            child: DropdownButtonFormField<String>(
              value: b.tip,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Taşıma', isDense: true),
              items: const [DropdownMenuItem(value: 'dis', child: Text('Dış nakliyeci')), DropdownMenuItem(value: 'bind', child: Text('Bind aracı'))],
              onChanged: (v) => setState(() => b.tip = v ?? b.tip),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        for (var ui = 0; ui < b.urunler.length; ui++) _urunRow(b, ui),
        Row(children: [
          OutlinedButton.icon(onPressed: () => setState(() => b.urunler.add(_LjUrun())), icon: const Icon(Icons.add, size: 16), label: const Text('Ürün ekle')),
        ]),
        const SizedBox(height: 4),
        Text('${c['koliTop']!.round()} koli → ${b.palet.round()} palet${b.paletManual ? ' (elle)' : ' (oto · 165 koli/palet)'} · palet başı ${ljF2(c['perPalet']!)} · bölge satış ${ljF(c['sat']!)}', style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
        const SizedBox(height: 4),
        Row(children: [
          Text('Bölge lojistik: ${ljF(c['loj']!)}', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2), decoration: BoxDecoration(color: pc[0], borderRadius: BorderRadius.circular(999)), child: Text('%${ljF2(c['pc']!)}', style: TextStyle(color: pc[1], fontSize: 12, fontWeight: FontWeight.w700))),
        ]),
      ]),
    );
  }

  Widget _urunRow(_LjBlock b, int ui) {
    final u = b.urunler[ui];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(children: [
        Row(children: [
          Expanded(
            flex: 4,
            child: TextField(
              controller: u.urun,
              decoration: const InputDecoration(labelText: 'Ürün kodu / adı', isDense: true, helperText: 'fiyat listesindeki kodu yazınca birim otomatik gelir'),
              onChanged: (v) => setState(() => _applyUf(u)),
            ),
          ),
          IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => b.urunler.removeAt(ui).dispose())),
        ]),
        Row(children: [
          Expanded(child: TextField(controller: u.koli, keyboardType: TextInputType.number, textAlign: TextAlign.right, decoration: const InputDecoration(labelText: 'Koli adet', isDense: true), onChanged: (_) => setState(() {}))),
          const SizedBox(width: 6),
          Expanded(child: TextField(controller: u.koliIci, keyboardType: TextInputType.number, textAlign: TextAlign.right, decoration: const InputDecoration(labelText: 'Koli içi', isDense: true), onChanged: (_) => setState(() {}))),
          const SizedBox(width: 6),
          Expanded(child: TextField(controller: u.birim, keyboardType: const TextInputType.numberWithOptions(decimal: true), textAlign: TextAlign.right, decoration: const InputDecoration(labelText: 'Birim ₺', isDense: true), onChanged: (_) => setState(() {}))),
        ]),
        Align(alignment: Alignment.centerRight, child: Text('Satış: ${ljF(ljUSat(u))}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kMuted))),
      ]),
    );
  }

  Widget _listCard() {
    final q = _search.text.trim().toLowerCase();
    final list = _list.where((h) {
      if (q.isEmpty) return true;
      final txt = '${h['musteri'] ?? ''} ${h['createdBy'] ?? ''} ${((h['blocks'] as List?) ?? []).map((b) => (b is Map ? b['il'] : '') ?? '').join(' ')}'.toLowerCase();
      return txt.contains(q);
    }).toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFEEF0F3)), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h('Kayıtlar · geçmiş hesaplar'),
        TextField(controller: _search, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Ara: müşteri, bölge, hazırlayan…', isDense: true), onChanged: (_) => setState(() {})),
        const SizedBox(height: 8),
        if (list.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Kayıt yok.', style: TextStyle(color: kMuted))),
        for (final h in list) _rec(h),
      ]),
    );
  }

  Widget _rec(Map<String, dynamic> h) {
    final st = ljStOf('${h['status'] ?? 'bekliyor'}');
    return InkWell(
      onTap: () => _detail(h),
      child: Container(
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFEEF0F3)))),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2), decoration: BoxDecoration(color: st[1], borderRadius: BorderRadius.circular(999)), child: Text(st[0], style: TextStyle(color: st[2], fontSize: 12, fontWeight: FontWeight.w700))),
                const SizedBox(width: 8),
                Text('${ljNo(h['no'])} · %${ljF2(ljP(h['pc']))}', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
              ]),
              const SizedBox(height: 3),
              Text('${h['musteri'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${fmtFull(tsToDate(h['createdAt']))} · ${h['createdBy'] ?? ''}${(h['onayHedefName'] ?? '') != '' ? ' · onay: ${h['onayHedefName']}' : ''}', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
              Text('Satış ${ljF(ljP(h['sat']))} · Lojistik ${ljF(ljP(h['loj']))} · ${((h['blocks'] as List?) ?? []).length} bölge', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
            ]),
          ),
          const Icon(Icons.chevron_right, color: kMuted),
        ]),
      ),
    );
  }

  Future<void> _detail(Map<String, dynamic> h) async {
    final id = '${h['id']}';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final st = ljStOf('${h['status'] ?? 'bekliyor'}');
        final canApp = (me.isAdmin || me.uid == h['onayHedefUid']) && h['status'] == 'bekliyor';
        final canEd = ljCanEdit(me) && me.uid == h['createdByUid'] && (h['status'] == 'bekliyor' || h['status'] == 'revize');
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.88,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
                child: Row(children: [
                  Expanded(child: Text('Hesap detayı', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                ]),
              ),
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
                  Row(children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3), decoration: BoxDecoration(color: st[1], borderRadius: BorderRadius.circular(999)), child: Text(st[0], style: TextStyle(color: st[2], fontSize: 13, fontWeight: FontWeight.w700))),
                    const SizedBox(width: 8),
                    Expanded(child: Text('${ljNo(h['no'])} · ${h['musteri'] ?? ''}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                  ]),
                  const SizedBox(height: 6),
                  Text('Hazırlayan: ${h['createdBy'] ?? ''} · ${fmtFull(tsToDate(h['createdAt']))}${(h['onayHedefName'] ?? '') != '' ? ' · Onaya gönderilen: ${h['onayHedefName']}' : ''}', style: const TextStyle(fontSize: 13, color: kMuted)),
                  Text('🔒 kur ₺${ljF2(ljP(h['kur']))} · mazot ₺${ljF2(ljP(h['mazot']))} · Bind ₺${ljF2(ljP(h['bindPalet']))}/palet · sarf ₺${ljF2(ljP(h['sarfP']))}/palet', style: const TextStyle(fontSize: 12, color: kMuted)),
                  if ((h['hazNot'] ?? '') != '') Padding(padding: const EdgeInsets.only(top: 6), child: Text('📝 Hazırlayan notu: ${h['hazNot']}', style: const TextStyle(fontSize: 13))),
                  if ((h['onayNot'] ?? '') != '') Padding(padding: const EdgeInsets.only(top: 4), child: Text('🗒️ Onay notu (${h['onayBy'] ?? ''}): ${h['onayNot']}', style: const TextStyle(fontSize: 13))),
                  const SizedBox(height: 8),
                  for (final b in ((h['blocks'] as List?) ?? []).whereType<Map>()) _detailBlock(Map<String, dynamic>.from(b)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.only(top: 10),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF1F3F5), width: 2))),
                    child: Wrap(spacing: 18, runSpacing: 8, children: [
                      _totCell('Toplam satış', ljF(ljP(h['sat']))),
                      _totCell('Toplam lojistik', ljF(ljP(h['loj']))),
                      _totCell('Genel %', '%${ljF2(ljP(h['pc']))}'),
                    ]),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: [
                  OutlinedButton.icon(onPressed: () => _export(h), icon: const Icon(Icons.download, size: 18), label: const Text('Excel')),
                  if (canEd) OutlinedButton.icon(onPressed: () { Navigator.pop(ctx); _editLoad(h); }, icon: const Icon(Icons.edit, size: 18), label: const Text('Düzenle')),
                  OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFB91C1C)), onPressed: () { Navigator.pop(ctx); _delete(h); }, icon: const Icon(Icons.delete_outline, size: 18), label: const Text('Sil')),
                  if (canApp) OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFB91C1C)), onPressed: () { Navigator.pop(ctx); _decide(h, false); }, icon: const Icon(Icons.undo, size: 18), label: const Text('Revize iste')),
                  if (canApp) FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: kGreen), onPressed: () { Navigator.pop(ctx); _decide(h, true); }, icon: const Icon(Icons.check, size: 18), label: const Text('Onayla')),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _detailBlock(Map<String, dynamic> b) {
    final urunler = ((b['urunler'] as List?) ?? []).whereType<Map>().toList();
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: const Color(0xFFFAFBFC), border: Border.all(color: const Color(0xFFE5E7EB)), borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${b['il'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
          Text('${ljP(b['palet']).round()} palet · ${b['tip'] == 'dis' ? 'Dış' : 'Bind'} · ${ljF(ljP(b['loj']))} · %${ljF2(ljP(b['pc']))}', style: const TextStyle(fontSize: 12, color: kMuted)),
        ]),
        const SizedBox(height: 4),
        for (final u in urunler)
          Text('• ${u['urun'] ?? ''}: ${ljP(u['koli']).round()} koli × ${ljP(u['koliIci']).round()} × ₺${ljF2(ljP(u['birim']))} = ${ljF(ljP(u['koli']) * ljP(u['koliIci']) * ljP(u['birim']))}', style: const TextStyle(fontSize: 12)),
      ]),
    );
  }

  Future<void> _export(Map<String, dynamic> h) async {
    try {
      final excel = xl.Excel.createExcel();
      xl.CellValue t(String v) => xl.TextCellValue(v);
      xl.CellValue? dv(num? v) => v == null ? null : xl.DoubleCellValue((v * 100).round() / 100);
      final st = ljStOf('${h['status'] ?? 'bekliyor'}');
      final oz = excel['Ozet'];
      oz.appendRow(<xl.CellValue?>[t('Müşteri'), t('${h['musteri'] ?? ''}')]);
      oz.appendRow(<xl.CellValue?>[t('No'), t(ljNo(h['no']))]);
      oz.appendRow(<xl.CellValue?>[t('Durum'), t('${st[0]}')]);
      oz.appendRow(<xl.CellValue?>[t('Hazırlayan'), t('${h['createdBy'] ?? ''}')]);
      oz.appendRow(<xl.CellValue?>[t('Tarih'), t(fmtFull(tsToDate(h['createdAt'])))]);
      oz.appendRow(<xl.CellValue?>[]);
      oz.appendRow(<xl.CellValue?>[t('Kur'), dv(ljP(h['kur'])), t('Mazot'), dv(ljP(h['mazot'])), t('Bind ₺/palet'), dv(ljP(h['bindPalet'])), t('Sarf ₺/palet'), dv(ljP(h['sarfP']))]);
      if ((h['hazNot'] ?? '') != '') oz.appendRow(<xl.CellValue?>[t('Hazırlayan notu'), t('${h['hazNot']}')]);
      if ((h['onayNot'] ?? '') != '') oz.appendRow(<xl.CellValue?>[t('Onay notu (${h['onayBy'] ?? ''})'), t('${h['onayNot']}')]);
      oz.appendRow(<xl.CellValue?>[]);
      oz.appendRow(<xl.CellValue?>[t('TOPLAM SATIŞ'), dv(ljP(h['sat']))]);
      oz.appendRow(<xl.CellValue?>[t('TOPLAM LOJİSTİK'), dv(ljP(h['loj']))]);
      oz.appendRow(<xl.CellValue?>[t('GENEL %'), dv(ljP(h['pc']))]);
      final det = excel['Detay'];
      det.appendRow(['Bölge', 'Palet', 'Taşıma', 'Ürün', 'Koli adet', 'Koli içi', 'Birim fiyat', 'Satış bedeli', 'Bölge lojistik', 'Bölge %'].map((e) => t(e)).toList());
      for (final bm in ((h['blocks'] as List?) ?? []).whereType<Map>()) {
        final b = Map<String, dynamic>.from(bm);
        final urunler = ((b['urunler'] as List?) ?? []).whereType<Map>().toList();
        for (var ui = 0; ui < urunler.length; ui++) {
          final u = Map<String, dynamic>.from(urunler[ui]);
          final sat = ljP(u['koli']) * ljP(u['koliIci']) * ljP(u['birim']);
          det.appendRow(<xl.CellValue?>[
            t(ui == 0 ? '${b['il'] ?? ''}' : ''),
            ui == 0 ? xl.IntCellValue(ljP(b['palet']).round()) : null,
            t(ui == 0 ? (b['tip'] == 'dis' ? 'Dış nakliyeci' : 'Bind aracı') : ''),
            t('${u['urun'] ?? ''}'),
            xl.IntCellValue(ljP(u['koli']).round()),
            xl.IntCellValue(ljP(u['koliIci']).round()),
            dv(ljP(u['birim'])),
            dv(sat),
            ui == 0 ? xl.IntCellValue(ljP(b['loj']).round()) : null,
            ui == 0 ? dv(ljP(b['pc'])) : null,
          ]);
        }
      }
      final bytes = excel.encode();
      if (bytes == null) return;
      await shareBytes(bytes, 'lojistik_${'${h['musteri'] ?? ''}'.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.xlsx', 'Bind Lojistik maliyet');
    } catch (e) {
      toast('Excel hatası: $e');
    }
  }

  // ---- Ayarlar (Yönetir / admin): kur, mazot, bind ₺/palet, bölge fiyat tablosu (toplu), sarf
  Future<void> _openSettings() async {
    if (!ljCanApprove(me)) return;
    final kur = TextEditingController(text: ljF2(_kur));
    final maz = TextEditingController(text: ljF2(_mazot));
    final bind = TextEditingController(text: ljF2(_bindPalet));
    final paste = TextEditingController();
    final regions = _regions.map((r) => {'il': '${r['il'] ?? ''}', 'fiyat': ljP(r['fiyat'])}).toList();
    final sarf = _sarf.map((s) => {'ad': '${s['ad'] ?? ''}', 'usd': ljP(s['usd'])}).toList();
    final rn = TextEditingController(), rp = TextEditingController(), sn = TextEditingController(), su = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        return AlertDialog(
          title: const Text('Lojistik ayarları'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 10, runSpacing: 8, children: [
                  SizedBox(width: 120, child: TextField(controller: kur, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Dolar kuru ₺', isDense: true))),
                  SizedBox(width: 120, child: TextField(controller: maz, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Mazot ₺', isDense: true))),
                  SizedBox(width: 120, child: TextField(controller: bind, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Bind ₺/palet', isDense: true))),
                ]),
                const SizedBox(height: 14),
                const Text('BÖLGE FİYAT TABLOSU', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: kMuted)),
                const Text('Excel\'den İl + ₺/palet yapıştır (her satır bir bölge). Aynı il güncellenir, yoksa eklenir.', style: TextStyle(fontSize: 11, color: kMuted)),
                TextField(controller: paste, maxLines: 3, decoration: const InputDecoration(hintText: 'İstanbul\t1800\nAnkara\t3200', border: OutlineInputBorder(), isDense: true)),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () {
                      var ek = 0, gu = 0;
                      for (final line in paste.text.split('\n')) {
                        if (line.trim().isEmpty) continue;
                        final p = line.split(RegExp(r'\t|;|  +')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
                        if (p.length < 2) continue;
                        final il = p[0], fi = ljP(p[1]);
                        final ex = regions.where((r) => '${r['il']}'.toLowerCase() == il.toLowerCase()).firstOrNull;
                        if (ex != null) {
                          ex['fiyat'] = fi;
                          gu++;
                        } else {
                          regions.add({'il': il, 'fiyat': fi});
                          ek++;
                        }
                      }
                      paste.clear();
                      setD(() {});
                      toast('$ek eklendi, $gu güncellendi');
                    },
                    child: const Text('Yapıştırılanı aktar'),
                  ),
                ),
                for (var i = 0; i < regions.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(children: [
                      Expanded(flex: 3, child: Text('${regions[i]['il']}')),
                      Expanded(flex: 2, child: Text('₺${ljF2(regions[i]['fiyat'] as double)}', textAlign: TextAlign.right)),
                      IconButton(icon: const Icon(Icons.close, size: 16, color: Color(0xFFB91C1C)), onPressed: () => setD(() => regions.removeAt(i))),
                    ]),
                  ),
                Row(children: [
                  Expanded(flex: 3, child: TextField(controller: rn, decoration: const InputDecoration(labelText: 'Yeni il', isDense: true))),
                  const SizedBox(width: 6),
                  Expanded(flex: 2, child: TextField(controller: rp, keyboardType: const TextInputType.numberWithOptions(decimal: true), textAlign: TextAlign.right, decoration: const InputDecoration(labelText: '₺/palet', isDense: true))),
                  IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () {
                      if (rn.text.trim().isEmpty) return;
                      regions.add({'il': rn.text.trim(), 'fiyat': ljP(rp.text)});
                      rn.clear();
                      rp.clear();
                      setD(() {});
                    },
                  ),
                ]),
                const SizedBox(height: 14),
                const Text('SARF MALZEME (palet başı · dolara endeksli)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: kMuted)),
                for (var i = 0; i < sarf.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(children: [
                      Expanded(flex: 3, child: Text('${sarf[i]['ad']}')),
                      Expanded(flex: 2, child: Text('\$${ljF2(sarf[i]['usd'] as double)} · ₺${ljF2((sarf[i]['usd'] as double) * ljP(kur.text))}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
                      IconButton(icon: const Icon(Icons.close, size: 16, color: Color(0xFFB91C1C)), onPressed: () => setD(() => sarf.removeAt(i))),
                    ]),
                  ),
                Row(children: [
                  Expanded(flex: 3, child: TextField(controller: sn, decoration: const InputDecoration(labelText: 'Yeni kalem', isDense: true))),
                  const SizedBox(width: 6),
                  Expanded(flex: 2, child: TextField(controller: su, keyboardType: const TextInputType.numberWithOptions(decimal: true), textAlign: TextAlign.right, decoration: const InputDecoration(labelText: 'USD', isDense: true))),
                  IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () {
                      if (sn.text.trim().isEmpty) return;
                      sarf.add({'ad': sn.text.trim(), 'usd': ljP(su.text)});
                      sn.clear();
                      su.clear();
                      setD(() {});
                    },
                  ),
                ]),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ayarları kaydet')),
          ],
        );
      }),
    );
    if (saved != true) return;
    try {
      await db.collection('config').doc('lojistik').set({
        'kur': ljP(kur.text),
        'mazot': ljP(maz.text),
        'bindPalet': ljP(bind.text),
        'regions': regions,
        'sarf': sarf,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': me.name,
      });
      toast('Ayarlar kaydedildi');
    } catch (e) {
      toast('Kaydedilemedi: $e');
    }
  }
}
