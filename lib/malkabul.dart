part of 'main.dart';

// ---------------------------------------------------------------------------
// Mal Kabul: gelen mal kontrolü, kalite onayı, 2. görüş, tedarikçi raporu
// ---------------------------------------------------------------------------
const Map<String, String> kMkDecLabel = {'bekliyor': 'Bekliyor', 'kabul': 'Kabul', 'sartli': 'Şartlı kabul', 'red': 'Red'};
const Map<String, Color> kMkDecColor = {'bekliyor': Color(0xFF9AA0A6), 'kabul': Color(0xFF2F9E44), 'sartli': Color(0xFFE0A43A), 'red': Color(0xFFC92A2A)};
const double kMkTol = 0.05;

double _mkNum(dynamic v) => (v is num) ? v.toDouble() : double.tryParse('$v') ?? 0;

Map<String, double> mkCalc(Map<String, dynamic> r) {
  final gelen = _mkNum(r['gelen']), siparis = _mkNum(r['siparis']);
  final fazla = gelen - siparis;
  final tol = (siparis * kMkTol).round().toDouble();
  final gelenYuzde = siparis != 0 ? (fazla / siparis * 1000).round() / 10 : 0.0;
  final ustuIade = math.max(0, fazla - tol).toDouble();
  return {'fazla': fazla, 'tol': tol, 'yuzde': gelenYuzde, 'ustu': ustuIade};
}

bool mkCanEdit(AppUser me) => me.can('malkabul', 'gir');
bool mkCanQa(AppUser me) => me.isAdmin || me.role == 'kalite' || me.can('malkabul', 'yonet');
bool mkCanManage(AppUser me) => me.isAdmin || me.can('malkabul', 'yonet');
bool mkGorusTarget(AppUser me, Map<String, dynamic> r) {
  if ((r['gorusKime'] ?? '') == '' || r['gorusDurum'] != 'bekliyor') return false;
  if (me.isAdmin || me.can('malkabul', 'yonet')) return true;
  if (r['gorusKime'] == 'İhracat') return me.role == 'ihracat';
  if (r['gorusKime'] == 'Satınalma') return me.role == 'satinalma' || me.role == 'planlama';
  return false;
}

Widget mkPill(String? o) {
  final k = o ?? 'bekliyor';
  return Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2), decoration: BoxDecoration(color: kMkDecColor[k] ?? kMkDecColor['bekliyor'], borderRadius: BorderRadius.circular(999)), child: Text(kMkDecLabel[k] ?? k, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)));
}

class MalKabulHome extends StatelessWidget {
  final AppUser me;
  const MalKabulHome({super.key, required this.me});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('📥 Mal Kabul', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            Text('${me.name} · ${me.roleLabel}', style: const TextStyle(fontSize: 12, color: Color(0xFFADB5BD))),
          ]),
          actions: [
            if (mkCanManage(me)) IconButton(tooltip: 'Firma / ürün listesi', onPressed: () => _cfgDialog(context), icon: const Icon(Icons.list_alt)),
            ...commonActions(me),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'Kayıtlar'), Tab(text: 'Tedarikçi raporu')], labelColor: Colors.white, unselectedLabelColor: Color(0xFFADB5BD), indicatorColor: kOrange),
        ),
        floatingActionButton: mkCanEdit(me)
            ? FloatingActionButton.extended(backgroundColor: kDark, foregroundColor: Colors.white, onPressed: () => mkAddDialog(context, me, null), icon: const Icon(Icons.add), label: const Text('Yeni'))
            : null,
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: db.collection('malKabul').orderBy('gun', descending: true).snapshots(),
          builder: (context, snap) {
            final list = (snap.data?.docs ?? []).map((d) => {'id': d.id, ...d.data()}).toList();
            return TabBarView(children: [_records(context, list), _report(context, list)]);
          },
        ),
      ),
    );
  }

  // Parça parça gelen aynı sipariş+ürün için kümülatif toplam (birden fazla teslimat varsa)
  Map<String, Map<String, num>> _buildCum(List<Map<String, dynamic>> list) {
    final cum = <String, Map<String, num>>{};
    for (final r in list) {
      final sip = '${r['siparisNo'] ?? ''}'.trim();
      final urun = '${r['urun'] ?? ''}'.trim();
      if (sip.isEmpty || urun.isEmpty) continue;
      final m = cum.putIfAbsent('$sip|$urun', () => {'gelen': 0, 'siparis': 0, 'n': 0});
      m['gelen'] = m['gelen']! + _mkNum(r['gelen']);
      m['siparis'] = math.max(m['siparis']!, _mkNum(r['siparis']));
      m['n'] = m['n']! + 1;
    }
    return cum;
  }

  Widget _records(BuildContext context, List<Map<String, dynamic>> list) {
    final bekle = list.where((r) => (r['onay'] ?? 'bekliyor') == 'bekliyor').length;
    final red = list.where((r) => r['onay'] == 'red').length;
    final cum = _buildCum(list);
    return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        _kpi('Toplam', '${list.length}'),
        _kpi('Karar bekliyor', '$bekle'),
        _kpi('Red', '$red'),
      ]),
      const SizedBox(height: 10),
      if (list.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Kayıt yok.', style: TextStyle(color: kMuted))),
      for (final r in list) _card(context, r, cum),
    ]);
  }

  Widget _card(BuildContext context, Map<String, dynamic> r, Map<String, Map<String, num>> cum) {
    final c = mkCalc(r);
    final sip = '${r['siparisNo'] ?? ''}'.trim(), urun = '${r['urun'] ?? ''}'.trim();
    final g = (sip.isNotEmpty && urun.isNotEmpty) ? cum['$sip|$urun'] : null;
    final cumWidget = (g != null && (g['n'] ?? 0) > 1)
        ? Builder(builder: (_) {
            final gel = g['gelen']!.round(), sipT = g['siparis']!.round();
            final kalan = sipT - gel;
            final yuz = sipT > 0 ? (gel / sipT * 100).round() : 0;
            final tam = gel >= sipT && sipT > 0;
            return Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Σ $gel/$sipT · kalan ${kalan < 0 ? 0 : kalan} · %$yuz (${g['n']!.round()} teslimat)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: tam ? const Color(0xFF2F9E44) : const Color(0xFFB35C00)),
              ),
            );
          })
        : null;
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MalKabulDetail(me: me, id: '${r['id']}'))),
      child: _box(Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('${r['firma'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
              mkPill('${r['onay'] ?? 'bekliyor'}'),
            ]),
            const SizedBox(height: 2),
            Text('${r['urun'] ?? ''}${(r['urunAd'] ?? '') != '' ? ' · ${r['urunAd']}' : ''} · Sip. ${r['siparisNo'] ?? '-'} · ${r['gun'] ?? ''}', style: const TextStyle(fontSize: 12, color: kMuted)),
            Text('Gelen ${_mkNum(r['gelen']).round()}/${_mkNum(r['siparis']).round()} · %${c['yuzde']} · İade ${_mkNum(r['iade']).round()}${(r['onayBy'] ?? '') != '' ? ' · ${r['onayBy']}' : ''}', style: const TextStyle(fontSize: 12)),
            if (cumWidget != null) cumWidget,
            if ((r['gorusKime'] ?? '') != '')
              Text('2. görüş: ${r['gorusKime']} · ${r['gorusDurum'] == 'bekliyor' ? '⏳ bekliyor' : r['gorusDurum'] == 'kabul' ? '✔ kabul' : '✖ red'}', style: const TextStyle(fontSize: 12, color: kMuted)),
          ]),
        ),
        const Icon(Icons.chevron_right, color: kMuted),
      ])),
    );
  }

  Widget _kpi(String l, String v) => Container(
        width: 110,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFE6DDCF)), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l, style: const TextStyle(fontSize: 12, color: kMuted)), Text(v, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))]),
      );

  // ---- Tedarikçi raporu ----
  List<Map<String, dynamic>> _agg(List<Map<String, dynamic>> list) {
    final m = <String, Map<String, dynamic>>{};
    for (final r in list) {
      final f = '${r['firma'] ?? '(firma yok)'}';
      final a = m.putIfAbsent(f, () => {'firma': f, 'n': 0, 'gelen': 0.0, 'iade': 0.0, 'kabul': 0, 'sartli': 0, 'red': 0, 'sebep': <String, int>{}});
      a['n'] = (a['n'] as int) + 1;
      a['gelen'] = (a['gelen'] as double) + _mkNum(r['gelen']);
      a['iade'] = (a['iade'] as double) + _mkNum(r['iade']);
      final o = '${r['onay'] ?? 'bekliyor'}';
      if (a.containsKey(o)) a[o] = (a[o] as int) + 1;
      if (o == 'red' && (r['redSebebi'] ?? '') != '') {
        final s = a['sebep'] as Map<String, int>;
        s['${r['redSebebi']}'] = (s['${r['redSebebi']}'] ?? 0) + 1;
      }
    }
    final out = m.values.map((a) {
      final gelen = a['gelen'] as double, iade = a['iade'] as double;
      a['oran'] = gelen != 0 ? (iade / gelen * 1000).round() / 10 : 0.0;
      final s = a['sebep'] as Map<String, int>;
      String top = (a['red'] as int) > 0 ? '—' : 'Sorun yok';
      if (s.isNotEmpty) {
        top = (s.entries.toList()..sort((x, y) => y.value.compareTo(x.value))).first.key;
      }
      a['top'] = top;
      return a;
    }).toList()
      ..sort((x, y) => (y['oran'] as double).compareTo(x['oran'] as double));
    return out;
  }

  Widget _report(BuildContext context, List<Map<String, dynamic>> list) {
    final A = _agg(list);
    final maxO = A.fold<double>(5, (p, a) => math.max(p, a['oran'] as double));
    return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
      Row(children: [
        const Expanded(child: Text('İade oranı (%) — firmaya göre', style: TextStyle(fontWeight: FontWeight.w700))),
        TextButton.icon(onPressed: () => _export(list), icon: const Icon(Icons.download, size: 18), label: const Text('Excel')),
      ]),
      const SizedBox(height: 8),
      SizedBox(
        height: 180,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final a in A)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('%${a['oran']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  Container(width: 40, height: ((a['oran'] as double) / maxO * 130).clamp(2, 130).toDouble(), decoration: BoxDecoration(color: (a['oran'] as double) > 5 ? const Color(0xFFC92A2A) : (a['oran'] as double) > 0 ? const Color(0xFFE0A43A) : const Color(0xFF2F9E44), borderRadius: const BorderRadius.vertical(top: Radius.circular(4)))),
                  const SizedBox(height: 4),
                  SizedBox(width: 64, child: Text('${a['firma']}', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: kMuted))),
                ]),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      for (final a in A)
        _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${a['firma']}', style: const TextStyle(fontWeight: FontWeight.w700))),
            Text('İade %${a['oran']}', style: TextStyle(fontWeight: FontWeight.w700, color: (a['oran'] as double) > 5 ? const Color(0xFFC92A2A) : const Color(0xFF2F9E44))),
          ]),
          Text('Teslimat ${a['n']} · gelen ${(a['gelen'] as double).round()} · iade ${(a['iade'] as double).round()}', style: const TextStyle(fontSize: 12, color: kMuted)),
          Text('Kabul ${a['kabul']} · Şartlı ${a['sartli']} · Red ${a['red']} · En sık: ${a['top']}', style: const TextStyle(fontSize: 12)),
        ])),
    ]);
  }

  Future<void> _export(List<Map<String, dynamic>> list) async {
    try {
      final excel = xl.Excel.createExcel();
      final s = excel['Mal kabul'];
      s.appendRow(['Tarih', 'Saat', 'Firma', 'Sipariş No', 'Ürün kodu', 'Ürün adı', 'Birim', 'Gelen', 'Sipariş', 'Fazla/Eksik', '%5 dahil', 'Gelen %', '%5 üstü iade', 'İade', 'Açıklama', 'Kalite onayı', 'Kalite', 'Red sebebi', '2. görüş', '2. görüş sonucu'].map((e) => xl.TextCellValue(e) as xl.CellValue).toList());
      final rows = list.toList()..sort((a, b) => '${b['gun']}${b['saat']}'.compareTo('${a['gun']}${a['saat']}'));
      for (final r in rows) {
        final c = mkCalc(r);
        s.appendRow(<xl.CellValue?>[
          xl.TextCellValue('${r['gun'] ?? ''}'),
          xl.TextCellValue('${r['saat'] ?? ''}'),
          xl.TextCellValue('${r['firma'] ?? ''}'),
          xl.TextCellValue('${r['siparisNo'] ?? ''}'),
          xl.TextCellValue('${r['urun'] ?? ''}'),
          xl.TextCellValue('${r['urunAd'] ?? ''}'),
          xl.TextCellValue('${r['birim'] ?? ''}'),
          xl.IntCellValue(_mkNum(r['gelen']).round()),
          xl.IntCellValue(_mkNum(r['siparis']).round()),
          xl.IntCellValue((c['fazla'] as double).round()),
          xl.IntCellValue((c['tol'] as double).round()),
          xl.DoubleCellValue(c['yuzde'] as double),
          xl.IntCellValue((c['ustu'] as double).round()),
          xl.IntCellValue(_mkNum(r['iade']).round()),
          xl.TextCellValue('${r['aciklama'] ?? ''}'),
          xl.TextCellValue(kMkDecLabel['${r['onay'] ?? 'bekliyor'}'] ?? ''),
          xl.TextCellValue('${r['onayBy'] ?? ''}'),
          xl.TextCellValue('${r['redSebebi'] ?? ''}'),
          xl.TextCellValue('${r['gorusKime'] ?? ''}'),
          xl.TextCellValue(r['gorusDurum'] != null && r['gorusDurum'] != '' ? (kMkDecLabel['${r['gorusDurum']}'] ?? '${r['gorusDurum']}') : ''),
        ]);
      }
      final rep = excel['Tedarikci raporu'];
      rep.appendRow(['Firma', 'Teslimat', 'Toplam gelen', 'Toplam iade', 'İade %', 'Kabul', 'Şartlı', 'Red', 'En sık sorun'].map((e) => xl.TextCellValue(e) as xl.CellValue).toList());
      for (final a in _agg(list)) {
        rep.appendRow(<xl.CellValue?>[xl.TextCellValue('${a['firma']}'), xl.IntCellValue(a['n'] as int), xl.IntCellValue((a['gelen'] as double).round()), xl.IntCellValue((a['iade'] as double).round()), xl.DoubleCellValue(a['oran'] as double), xl.IntCellValue(a['kabul'] as int), xl.IntCellValue(a['sartli'] as int), xl.IntCellValue(a['red'] as int), xl.TextCellValue('${a['top']}')]);
      }
      final bytes = excel.encode();
      if (bytes == null) return;
      await shareBytes(bytes, 'mal_kabul_${dayKey(DateTime.now())}.xlsx', 'Bind Mal Kabul');
    } catch (e) {
      toast('Excel hatası: $e');
    }
  }

  Future<void> _cfgDialog(BuildContext context) async {
    final doc = await db.collection('config').doc('malKabul').get();
    final data = doc.data() ?? {};
    final firms = TextEditingController(text: ((data['firms'] as List?)?.join('\n')) ?? '');
    // Ürün kodu + ürün adı: kayıtlı prodMap'ten "kod<TAB>ad" satırları; yoksa eski kod listesi
    final pm = (data['prodMap'] is Map) ? Map<String, dynamic>.from(data['prodMap'] as Map) : <String, dynamic>{};
    String prodText;
    if (pm.isNotEmpty) {
      prodText = pm.entries.map((e) => '${e.key}\t${e.value}').join('\n');
    } else {
      prodText = ((data['products'] as List?)?.join('\n')) ?? '';
    }
    final prods = TextEditingController(text: prodText);
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Firma / ürün listesi'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Her satıra bir firma yazın.', style: TextStyle(fontSize: 12, color: kMuted)),
          const SizedBox(height: 8),
          TextField(controller: firms, maxLines: 4, decoration: const InputDecoration(labelText: 'Firmalar', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          const Text('Ürün kodu + ürün adı (Excel\'den yapıştır)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const Text('Her satıra: ürün kodu, sonra TAB/boşluk, sonra ürün adı. Kayıtta kodu girince adı otomatik gelir.', style: TextStyle(fontSize: 11, color: kMuted)),
          const SizedBox(height: 6),
          TextField(controller: prods, maxLines: 7, decoration: const InputDecoration(labelText: 'Ürün kodu + adı', border: OutlineInputBorder(), hintText: '20000034\tBOOK OF LOVE')),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet'))],
      ),
    );
    if (ok != true) return;
    List<String> parseFirms(String s) => s.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final products = <String>[];
    final prodMap = <String, String>{};
    for (final line in prods.text.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) continue;
      final parts = t.split(RegExp(r'\t|;|  +')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      if (parts.isEmpty) continue;
      final kod = parts[0];
      final ad = parts.length > 1 ? parts.sublist(1).join(' ') : '';
      if (!products.contains(kod)) products.add(kod);
      if (ad.isNotEmpty) prodMap[kod] = ad;
    }
    try {
      await db.collection('config').doc('malKabul').set({'firms': parseFirms(firms.text), 'products': products, 'prodMap': prodMap});
      toast('Liste kaydedildi');
    } catch (e) {
      toast('Kaydedilemedi: $e');
    }
  }
}

Future<void> mkAddDialog(BuildContext context, AppUser me, Map<String, dynamic>? r) async {
  final cfg = await db.collection('config').doc('malKabul').get();
  final firms = ((cfg.data()?['firms'] as List?)?.map((e) => '$e').toList()) ?? <String>[];
  final prods = ((cfg.data()?['products'] as List?)?.map((e) => '$e').toList()) ?? <String>[];
  final prodMap = (cfg.data()?['prodMap'] is Map) ? (cfg.data()!['prodMap'] as Map).map((k, v) => MapEntry('$k', '$v')) : <String, String>{};
  final gun = TextEditingController(text: r != null ? '${r['gun']}' : dayKey(DateTime.now()));
  final saat = TextEditingController(text: r != null ? '${r['saat'] ?? ''}' : '');
  final firmaTxt = TextEditingController(text: r != null ? '${r['firma'] ?? ''}' : '');
  final urunTxt = TextEditingController(text: r != null ? '${r['urun'] ?? ''}' : '');
  final urunAd = TextEditingController(text: r != null ? '${r['urunAd'] ?? ''}' : '');
  final sip = TextEditingController(text: r != null ? '${r['siparisNo'] ?? ''}' : '');
  final gelen = TextEditingController(text: r != null ? '${_mkNum(r['gelen']).round()}' : '0');
  final siparis = TextEditingController(text: r != null ? '${_mkNum(r['siparis']).round()}' : '0');
  final iade = TextEditingController(text: r != null ? '${_mkNum(r['iade']).round()}' : '0');
  final irs = TextEditingController(text: r != null ? '${r['iadeIrs'] ?? ''}' : '');
  final acik = TextEditingController(text: r != null ? '${r['aciklama'] ?? ''}' : '');
  String firma = firms.isNotEmpty ? (r != null && firms.contains(r['firma']) ? '${r['firma']}' : firms.first) : '';
  String urun = prods.isNotEmpty ? (r != null && prods.contains(r['urun']) ? '${r['urun']}' : prods.first) : '';
  String birim = r != null ? '${r['birim'] ?? 'ADET'}' : 'ADET';
  // Yeni kayıtta seçili ürün koduna karşılık gelen adı otomatik doldur
  if (r == null && urun.isNotEmpty && urunAd.text.isEmpty && (prodMap[urun] ?? '').isNotEmpty) urunAd.text = prodMap[urun]!;
  if (!context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
      Widget tf(TextEditingController c, String l, {bool n = false}) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: TextField(controller: c, keyboardType: n ? TextInputType.number : TextInputType.text, decoration: InputDecoration(labelText: l, isDense: true)));
      return AlertDialog(
        title: Text(r != null ? 'Mal kabul düzenle' : 'Yeni mal kabul'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          tf(gun, 'Tarih (YYYY-AA-GG)'),
          tf(saat, 'Saat'),
          if (firms.isNotEmpty) DropdownButtonFormField<String>(value: firma, isExpanded: true, decoration: const InputDecoration(labelText: 'Firma'), items: firms.map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(), onChanged: (v) => firma = v ?? firma) else tf(firmaTxt, 'Firma'),
          tf(sip, 'Sipariş No'),
          if (prods.isNotEmpty)
            DropdownButtonFormField<String>(
                value: urun,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ürün kodu'),
                items: prods.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                onChanged: (v) {
                  urun = v ?? urun;
                  final nm = prodMap[urun];
                  if (nm != null && nm.isNotEmpty) setD(() => urunAd.text = nm);
                })
          else
            TextField(
                controller: urunTxt,
                decoration: const InputDecoration(labelText: 'Ürün kodu', isDense: true),
                onChanged: (v) {
                  final nm = prodMap[v.trim()];
                  if (nm != null && nm.isNotEmpty) urunAd.text = nm;
                }),
          tf(urunAd, 'Ürün adı'),
          DropdownButtonFormField<String>(value: birim, decoration: const InputDecoration(labelText: 'Birim'), items: const [DropdownMenuItem(value: 'ADET', child: Text('ADET')), DropdownMenuItem(value: 'KG', child: Text('KG')), DropdownMenuItem(value: 'KOLİ', child: Text('KOLİ')), DropdownMenuItem(value: 'PALET', child: Text('PALET')), DropdownMenuItem(value: 'LT', child: Text('LT'))], onChanged: (v) => birim = v ?? birim),
          tf(gelen, 'Gelen miktar', n: true),
          tf(siparis, 'Sipariş miktar', n: true),
          tf(iade, 'İade miktar', n: true),
          tf(irs, 'İade irsaliye no'),
          tf(acik, 'Açıklama'),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(r != null ? 'Kaydet' : 'Ekle'))],
      );
    }),
  );
  if (ok != true) return;
  final data = {
    'gun': gun.text.trim(),
    'saat': saat.text.trim(),
    'firma': firms.isNotEmpty ? firma : firmaTxt.text.trim(),
    'siparisNo': sip.text.trim(),
    'urun': prods.isNotEmpty ? urun : urunTxt.text.trim(),
    'urunAd': urunAd.text.trim(),
    'birim': birim,
    'gelen': int.tryParse(gelen.text.trim()) ?? 0,
    'siparis': int.tryParse(siparis.text.trim()) ?? 0,
    'iade': int.tryParse(iade.text.trim()) ?? 0,
    'iadeIrs': irs.text.trim(),
    'aciklama': acik.text.trim(),
  };
  try {
    if (r != null) {
      await db.collection('malKabul').doc('${r['id']}').update(data);
    } else {
      await db.collection('malKabul').add({...data, 'onay': 'bekliyor', 'onayBy': '', 'redSebebi': '', 'kaliteNot': '', 'gorusKime': '', 'gorusDurum': '', 'photoCount': 0, 'createdBy': me.name, 'createdByUid': me.uid, 'createdAt': FieldValue.serverTimestamp()});
    }
    toast('Kaydedildi');
  } catch (e) {
    toast('Kaydedilemedi: $e');
  }
}

class MalKabulDetail extends StatelessWidget {
  final AppUser me;
  final String id;
  const MalKabulDetail({super.key, required this.me, required this.id});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mal kabul detayı')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: db.collection('malKabul').doc(id).snapshots(),
        builder: (context, snap) {
          if (!snap.hasData || !snap.data!.exists) return const Center(child: Text('Kayıt bulunamadı'));
          final r = {'id': id, ...snap.data!.data()!};
          final c = mkCalc(r);
          final canQa = mkCanQa(me), canEdit = mkCanEdit(me), target = mkGorusTarget(me, r);
          return ListView(padding: const EdgeInsets.all(12), children: [
            Row(children: [Expanded(child: Text('${r['firma'] ?? ''} · ${r['urun'] ?? ''}${(r['urunAd'] ?? '') != '' ? ' · ${r['urunAd']}' : ''}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))), mkPill('${r['onay'] ?? 'bekliyor'}')]),
            Text('${r['gun'] ?? ''} ${r['saat'] ?? ''} · Sip. ${r['siparisNo'] ?? '-'} · ${r['birim'] ?? ''}', style: const TextStyle(color: kMuted)),
            const SizedBox(height: 10),
            _box(Wrap(spacing: 16, runSpacing: 6, children: [
              _cell('Gelen', '${_mkNum(r['gelen']).round()}'),
              _cell('Sipariş', '${_mkNum(r['siparis']).round()}'),
              _cell('Fazla/Eksik', '${(c['fazla'] as double).round()}'),
              _cell('%5 dahil', '${(c['tol'] as double).round()}'),
              _cell('Gelen %', '${c['yuzde']}%'),
              _cell('%5 üstü iade', '${(c['ustu'] as double).round()}'),
              _cell('İade', '${_mkNum(r['iade']).round()}${(r['iadeIrs'] ?? '') != '' ? ' (irs. ${r['iadeIrs']})' : ''}'),
            ])),
            if ((r['aciklama'] ?? '') != '') Padding(padding: const EdgeInsets.only(top: 8), child: Text('Açıklama: ${r['aciklama']}')),
            const SizedBox(height: 10),
            _MkPhotos(id: id, canEdit: canEdit, me: me),
            if (r['onay'] == 'red' && (r['redSebebi'] ?? '') != '') Padding(padding: const EdgeInsets.only(top: 8), child: Text('Red sebebi: ${r['redSebebi']}', style: const TextStyle(color: Color(0xFFC92A2A), fontWeight: FontWeight.w700))),
            if ((r['kaliteNot'] ?? '') != '') Padding(padding: const EdgeInsets.only(top: 6), child: Text('Kalite notu: ${r['kaliteNot']}')),
            if ((r['onayBy'] ?? '') != '') Padding(padding: const EdgeInsets.only(top: 6), child: Text('Onaylayan: ${r['onayBy']}${r['onayAt'] != null ? ' · ${fmtFull((r['onayAt'] as Timestamp?)?.toDate())}' : ''}', style: const TextStyle(fontSize: 12, color: kMuted))),
            if (canQa) ...[
              const SizedBox(height: 12),
              _MkDecision(r: r, me: me, onDecide: (dec) => _decide(context, r, dec)),
            ],
            _mkHist(r),
            const SizedBox(height: 12),
            const Text('2. görüş', style: TextStyle(fontSize: 12, color: kMuted)),
            if ((r['gorusKime'] ?? '') != '')
              Text('${r['gorusKime']} · ${r['gorusDurum'] == 'bekliyor' ? '⏳ bekliyor' : r['gorusDurum'] == 'kabul' ? '✔ Kabul' : '✖ Red'}${(r['gorusBy'] ?? '') != '' ? ' · ${r['gorusBy']}' : ''}${(r['gorusNot'] ?? '') != '' ? ' · ${r['gorusNot']}' : ''}')
            else
              const Text('İstenmedi', style: TextStyle(color: kMuted)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              if (canQa) OutlinedButton(onPressed: () => _gorus(context, r), child: const Text('2. görüş iste')),
              if (target) ...[
                OutlinedButton(onPressed: () => _gorusAns(context, r, 'kabul'), child: const Text('Görüş: Kabul', style: TextStyle(color: Color(0xFF2F9E44)))),
                OutlinedButton(onPressed: () => _gorusAns(context, r, 'red'), child: const Text('Görüş: Red', style: TextStyle(color: Color(0xFFC92A2A)))),
              ],
            ]),
            if (canEdit) ...[const SizedBox(height: 14), OutlinedButton.icon(onPressed: () => mkAddDialog(context, me, r), icon: const Icon(Icons.edit, size: 18), label: const Text('Düzenle'))],
          ]);
        },
      ),
    );
  }

  Widget _cell(String l, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(l, style: const TextStyle(fontSize: 11, color: kMuted)), Text(v, style: const TextStyle(fontWeight: FontWeight.w700))]);

  // Karar geçmişi: tüm kabul/şartlı/red düzenlemeleri (son karar yukarıda, geçmişte hepsi)
  Widget _mkHist(Map<String, dynamic> r) {
    final log = ((r['onayLog'] as List?) ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    if (log.isEmpty) return const SizedBox.shrink();
    log.sort((a, b) => ((b['at'] as Timestamp?)?.millisecondsSinceEpoch ?? 0).compareTo((a['at'] as Timestamp?)?.millisecondsSinceEpoch ?? 0));
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Karar geçmişi (tüm düzenlemeler)', style: TextStyle(fontSize: 12, color: kMuted)),
        const SizedBox(height: 4),
        for (final e in log)
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.only(left: 8),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: kMkDecColor['${e['dec']}'] ?? kMuted, width: 3))),
            child: Text(
              '${kMkDecLabel['${e['dec']}'] ?? e['dec']} · ${e['by'] ?? ''} · ${fmtFull((e['at'] as Timestamp?)?.toDate())}${(e['red'] ?? '') != '' ? ' · ${e['red']}' : ''}${(e['not'] ?? '') != '' ? ' · ${e['not']}' : ''}',
              style: const TextStyle(fontSize: 13),
            ),
          ),
      ]),
    );
  }

  Future<void> _decide(BuildContext context, Map<String, dynamic> r, String dec) async {
    final red = TextEditingController(text: '${r['redSebebi'] ?? ''}');
    final notu = TextEditingController(text: '${r['kaliteNot'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(kMkDecLabel[dec] ?? dec),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (dec == 'red') TextField(controller: red, decoration: const InputDecoration(labelText: 'Red sebebi')),
          TextField(controller: notu, decoration: const InputDecoration(labelText: 'Kalite notu (isteğe bağlı)')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet'))],
      ),
    );
    if (ok != true) return;
    if (dec == 'red' && red.text.trim().isEmpty) {
      toast('Red sebebi gerekli');
      return;
    }
    try {
      final entry = {'dec': dec, 'by': me.name, 'byUid': me.uid, 'at': Timestamp.now(), 'not': notu.text.trim(), 'red': dec == 'red' ? red.text.trim() : ''};
      await db.collection('malKabul').doc(id).update({'onay': dec, 'onayBy': me.name, 'onayByUid': me.uid, 'onayAt': FieldValue.serverTimestamp(), 'kaliteNot': notu.text.trim(), 'redSebebi': dec == 'red' ? red.text.trim() : '', 'onayLog': FieldValue.arrayUnion([entry])});
      toast('Karar kaydedildi');
    } catch (e) {
      toast('Kaydedilemedi: $e');
    }
  }

  Future<void> _gorus(BuildContext context, Map<String, dynamic> r) async {
    String kime = '${r['gorusKime'] ?? 'Satınalma'}';
    if (kime != 'Satınalma' && kime != 'İhracat') kime = 'Satınalma';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
            title: const Text('2. görüş iste'),
            content: DropdownButtonFormField<String>(value: kime, decoration: const InputDecoration(labelText: 'Kime'), items: const [DropdownMenuItem(value: 'Satınalma', child: Text('Satınalma')), DropdownMenuItem(value: 'İhracat', child: Text('İhracat'))], onChanged: (v) => kime = v ?? kime),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Bildir'))],
          )),
    );
    if (ok != true) return;
    try {
      await db.collection('malKabul').doc(id).update({'gorusKime': kime, 'gorusDurum': 'bekliyor', 'gorusReqBy': me.name, 'gorusReqAt': FieldValue.serverTimestamp(), 'gorusBy': '', 'gorusNot': ''});
      toast('Bildirim gönderildi');
    } catch (e) {
      toast('Gönderilemedi: $e');
    }
  }

  Future<void> _gorusAns(BuildContext context, Map<String, dynamic> r, String dec) async {
    final notu = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(dec == 'kabul' ? 'Görüş: Kabul' : 'Görüş: Red'),
        content: TextField(controller: notu, decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Gönder'))],
      ),
    );
    if (ok != true) return;
    try {
      await db.collection('malKabul').doc(id).update({'gorusDurum': dec, 'gorusBy': me.name, 'gorusByUid': me.uid, 'gorusNot': notu.text.trim(), 'gorusAt': FieldValue.serverTimestamp()});
      toast('Görüşünüz kaydedildi');
    } catch (e) {
      toast('Kaydedilemedi: $e');
    }
  }
}

// Kalite kararı: karar verilince 3 tuş gizlenir, "Son karar" + "Kararı düzenle" görünür
class _MkDecision extends StatefulWidget {
  final Map<String, dynamic> r;
  final AppUser me;
  final Future<void> Function(String dec) onDecide;
  const _MkDecision({required this.r, required this.me, required this.onDecide});
  @override
  State<_MkDecision> createState() => _MkDecisionState();
}

class _MkDecisionState extends State<_MkDecision> {
  bool _editing = false;
  @override
  Widget build(BuildContext context) {
    final onay = '${widget.r['onay'] ?? 'bekliyor'}';
    final decided = onay != 'bekliyor';
    final buttons = Wrap(spacing: 8, children: [
      FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2F9E44)), onPressed: () => widget.onDecide('kabul'), child: const Text('Kabul')),
      FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE0A43A)), onPressed: () => widget.onDecide('sartli'), child: const Text('Şartlı kabul')),
      FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC92A2A)), onPressed: () => widget.onDecide('red'), child: const Text('Red')),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Kalite kararı', style: TextStyle(fontSize: 12, color: kMuted)),
      const SizedBox(height: 4),
      if (decided && !_editing)
        Row(children: [
          Expanded(child: Text('Son karar: ${kMkDecLabel[onay] ?? onay}${(widget.r['onayBy'] ?? '') != '' ? ' · ${widget.r['onayBy']}' : ''}', style: TextStyle(fontWeight: FontWeight.w700, color: kMkDecColor[onay]))),
          OutlinedButton(onPressed: () => setState(() => _editing = true), child: const Text('Kararı düzenle')),
        ])
      else
        buttons,
    ]);
  }
}

class _MkPhotos extends StatelessWidget {
  final String id;
  final bool canEdit;
  final AppUser me;
  const _MkPhotos({required this.id, required this.canEdit, required this.me});

  Future<void> _add(BuildContext context) async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1280, maxHeight: 1280, imageQuality: 60);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 700000) {
        toast('Fotoğraf çok büyük, tekrar deneyin.');
        return;
      }
      await db.collection('malKabul').doc(id).collection('photos').add({'data': base64Encode(bytes), 't': FieldValue.serverTimestamp(), 'by': me.name});
      await db.collection('malKabul').doc(id).update({'photoCount': FieldValue.increment(1)});
      toast('Görsel eklendi');
    } catch (e) {
      toast('Görsel eklenemedi: $e');
    }
  }

  Future<void> _del(BuildContext context, String pid) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Görsel sil'),
        content: const Text('Bu görsel kalıcı olarak silinsin mi?'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil'))],
      ),
    );
    if (ok != true) return;
    try {
      await db.collection('malKabul').doc(id).collection('photos').doc(pid).delete();
      await db.collection('malKabul').doc(id).update({'photoCount': FieldValue.increment(-1)});
    } catch (e) {
      toast('Silinemedi: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('malKabul').doc(id).collection('photos').orderBy('t').snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? [];
        return _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Görseller (${docs.length})', style: const TextStyle(fontWeight: FontWeight.w600))),
            if (canEdit) TextButton.icon(onPressed: () => _add(context), icon: const Icon(Icons.add_a_photo, size: 18), label: const Text('Ekle')),
          ]),
          if (docs.isEmpty) const Text('Görsel yok.', style: TextStyle(color: kMuted)),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in docs)
              Stack(children: [
                GestureDetector(
                  onTap: () => openStoredImage(context, '${d.data()['url'] ?? ''}', '${d.data()['data'] ?? ''}'),
                  child: ClipRRect(borderRadius: BorderRadius.circular(8), child: storedImage('${d.data()['url'] ?? ''}', '${d.data()['data'] ?? ''}', width: 90, height: 90)),
                ),
                if (canEdit)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: GestureDetector(
                      onTap: () => _del(context, d.id),
                      child: Container(
                        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                        padding: const EdgeInsets.all(2),
                        child: const Icon(Icons.close, size: 16, color: Colors.white),
                      ),
                    ),
                  ),
              ]),
          ]),
        ]));
      },
    );
  }
}
