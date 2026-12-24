part of 'main.dart';

// ---------------------------------------------------------------------------
// Günlük Sevkler: günlük araç yüklemeleri, gruplara göre palet grafiği
// ---------------------------------------------------------------------------
const Map<String, String> kSevkGrpLabel = {'icpiyasa': 'İç piyasa', 'ihracat': 'İhracat', 'zincir': 'Zincir market', 'diger': 'Diğer'};
const Map<String, Color> kSevkGrpColor = {'icpiyasa': Color(0xFF4472C4), 'ihracat': Color(0xFFED7D31), 'zincir': Color(0xFFA5A5A5), 'diger': Color(0xFFC9C0B2)};
const List<String> kSevkKeys = ['icpiyasa', 'ihracat', 'zincir'];
const List<String> kSevkMonths = ['OCA', 'ŞUB', 'MAR', 'NİS', 'MAY', 'HAZ', 'TEM', 'AĞU', 'EYL', 'EKİ', 'KAS', 'ARA'];

String sevkGrpOf(Map<String, dynamic> r) {
  final g = (r['grup'] ?? '').toString();
  return kSevkKeys.contains(g) ? g : 'diger';
}

double sevkPaletOf(Map<String, dynamic> r) => (r['palet'] is num) ? (r['palet'] as num).toDouble() : double.tryParse('${r['palet']}') ?? 0;

class ShipmentsHome extends StatefulWidget {
  final AppUser me;
  const ShipmentsHome({super.key, required this.me});
  @override
  State<ShipmentsHome> createState() => _ShipmentsHomeState();
}

class _ShipmentsHomeState extends State<ShipmentsHome> {
  String _view = 'ay';
  int _year = DateTime.now().year;
  String _sevkTab = 'bugun'; // bugun | gecmis
  String _sevkDay = dayKey(DateTime.now());

  bool get _canEdit => widget.me.can('sevk', 'gir');
  bool get _isAdmin => widget.me.isAdmin;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('🚚 Günlük Sevkler', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          Text('${widget.me.name} · ${widget.me.roleLabel}', style: const TextStyle(fontSize: 12, color: Color(0xFFADB5BD))),
        ]),
        actions: [...commonActions(widget.me)],
      ),
      floatingActionButton: _canEdit
          ? FloatingActionButton.extended(backgroundColor: kDark, foregroundColor: Colors.white, onPressed: () => _addDialog(null), icon: const Icon(Icons.add), label: const Text('Yeni sevk'))
          : null,
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('shipments').orderBy('gun', descending: true).snapshots(),
        builder: (context, snap) {
          final list = (snap.data?.docs ?? []).map((d) => {'id': d.id, ...d.data()}).toList();
          final yr = DateTime.now().year;
          final tot = {'icpiyasa': 0.0, 'ihracat': 0.0, 'zincir': 0.0};
          for (final r in list) {
            if ((r['gun'] ?? '').toString().startsWith('$yr')) {
              final g = sevkGrpOf(r);
              if (tot.containsKey(g)) tot[g] = tot[g]! + sevkPaletOf(r);
            }
          }
          final grand = kSevkKeys.fold<double>(0, (s, k) => s + tot[k]!);
          final tk = dayKey(DateTime.now());
          final isGec = _sevkTab == 'gecmis';
          final listDay = isGec ? _sevkDay : tk;
          final rows = list.where((r) => r['gun'] == listDay).toList()..sort((a, b) => '${a['saat']}'.compareTo('${b['saat']}'));
          // Geçmişte düzeltme/silme yalnız admin; bugün girme yetkisi olan düzenler
          final rowEdit = isGec ? _isAdmin : _canEdit;
          final rowDel = isGec && _isAdmin;
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              _kpi('Toplam palet ($yr)', _fmt(grand), const Color(0xFFC98F2C)),
              _kpi('İç piyasa', _fmt(tot['icpiyasa']!), kSevkGrpColor['icpiyasa']!),
              _kpi('İhracat', _fmt(tot['ihracat']!), kSevkGrpColor['ihracat']!),
              _kpi('Zincir market', _fmt(tot['zincir']!), kSevkGrpColor['zincir']!),
            ]),
            const SizedBox(height: 12),
            _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('Palet grafiği', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                if (_view == 'ay')
                  DropdownButton<int>(value: _year, underline: const SizedBox(), items: _years(list).map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(), onChanged: (v) => setState(() => _year = v ?? _year)),
                const SizedBox(width: 8),
                DropdownButton<String>(value: _view, underline: const SizedBox(), items: const [DropdownMenuItem(value: 'gun', child: Text('Günlük')), DropdownMenuItem(value: 'ay', child: Text('Aylık')), DropdownMenuItem(value: 'yil', child: Text('Yıllık'))], onChanged: (v) => setState(() => _view = v ?? _view)),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                for (final k in kSevkKeys) ...[
                  Container(width: 11, height: 11, decoration: BoxDecoration(color: kSevkGrpColor[k], borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 4),
                  Text(kSevkGrpLabel[k]!, style: const TextStyle(fontSize: 12, color: kMuted)),
                  const SizedBox(width: 12),
                ],
              ]),
              const SizedBox(height: 8),
              _chart(list),
            ])),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: Text(isGec ? 'Geçmiş sevkler · ${rows.length} araç' : 'Bugünkü sevkler · ${rows.length} araç',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              TextButton.icon(onPressed: () => _export(list), icon: const Icon(Icons.download, size: 18), label: const Text('Excel')),
            ]),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'bugun', label: Text('Bugün')), ButtonSegment(value: 'gecmis', label: Text('Geçmiş'))],
              selected: {_sevkTab},
              onSelectionChanged: (v) => setState(() => _sevkTab = v.first),
            ),
            if (isGec)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text('Tarih: $_sevkDay'),
                  onPressed: () async {
                    final parts = _sevkDay.split('-');
                    final cur = parts.length == 3
                        ? DateTime(int.tryParse(parts[0]) ?? DateTime.now().year, int.tryParse(parts[1]) ?? 1, int.tryParse(parts[2]) ?? 1)
                        : DateTime.now();
                    final d = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(2023), lastDate: DateTime.now());
                    if (d != null) setState(() => _sevkDay = dayKey(d));
                  },
                ),
              ),
            if (isGec && _isAdmin)
              const Padding(padding: EdgeInsets.only(top: 4), child: Text('Geçmiş kayıtları düzeltebilir/silebilirsiniz (admin).', style: TextStyle(fontSize: 11, color: kMuted))),
            const SizedBox(height: 6),
            if (rows.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(isGec ? 'Bu günde kayıt yok.' : 'Bugün kayıt yok.', style: const TextStyle(color: kMuted))),
            for (final r in rows) _rowCard(r, rowEdit, rowDel),
          ]);
        },
      ),
    );
  }

  List<int> _years(List<Map<String, dynamic>> list) {
    final s = <int>{DateTime.now().year};
    for (final r in list) {
      final y = int.tryParse('${r['gun']}'.split('-').first);
      if (y != null) s.add(y);
    }
    final l = s.toList()..sort((a, b) => b.compareTo(a));
    return l;
  }

  String _fmt(double v) => v.round().toString();

  Widget _kpi(String l, String v, Color c) => Container(
        width: 150,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFE6DDCF)), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Container(width: 11, height: 11, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))), const SizedBox(width: 6), Flexible(child: Text(l, style: const TextStyle(fontSize: 12, color: kMuted)))]),
          Text(v, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ]),
      );

  // Gruplanmış çubuk grafik (yan yana), basit Container çubuklarla
  Widget _chart(List<Map<String, dynamic>> list) {
    final series = _series(list);
    double maxV = 1;
    for (final s in series) {
      for (final k in kSevkKeys) {
        maxV = math.max(maxV, (s['d'] as Map)[k] as double);
      }
    }
    return SizedBox(
      height: 200,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final s in series)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final k in kSevkKeys)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        Text(((s['d'] as Map)[k] as double) > 0 ? '${((s['d'] as Map)[k] as double).round()}' : '', style: const TextStyle(fontSize: 8, color: kMuted)),
                        Container(width: 14, height: (((s['d'] as Map)[k] as double) / maxV * 150).clamp(0, 150).toDouble(), decoration: BoxDecoration(color: kSevkGrpColor[k], borderRadius: const BorderRadius.vertical(top: Radius.circular(3)))),
                      ]),
                    ),
                ]),
                const SizedBox(height: 4),
                Text('${s['lab']}', style: const TextStyle(fontSize: 10, color: kMuted)),
              ]),
            ),
        ]),
      ),
    );
  }

  List<Map<String, dynamic>> _series(List<Map<String, dynamic>> list) {
    Map<String, double> zero() => {'icpiyasa': 0, 'ihracat': 0, 'zincir': 0};
    if (_view == 'ay') {
      final by = <int, Map<String, double>>{};
      for (final r in list) {
        final g = '${r['gun']}';
        if (g.startsWith('$_year')) {
          final mi = (int.tryParse(g.split('-')[1]) ?? 1) - 1;
          final m = by.putIfAbsent(mi, zero);
          final gr = sevkGrpOf(r);
          if (m.containsKey(gr)) m[gr] = m[gr]! + sevkPaletOf(r);
        }
      }
      return [for (int i = 0; i < 12; i++) {'lab': kSevkMonths[i], 'd': by[i] ?? zero()}];
    }
    if (_view == 'yil') {
      final by = <String, Map<String, double>>{};
      for (final r in list) {
        final y = '${r['gun']}'.split('-').first;
        if (y.isEmpty) continue;
        final m = by.putIfAbsent(y, zero);
        final gr = sevkGrpOf(r);
        if (m.containsKey(gr)) m[gr] = m[gr]! + sevkPaletOf(r);
      }
      final keys = by.keys.toList()..sort();
      return [for (final y in keys) {'lab': y, 'd': by[y]!}];
    }
    // günlük: son 14 gün
    final out = <Map<String, dynamic>>[];
    for (int i = 13; i >= 0; i--) {
      final k = dayKey(DateTime.now().subtract(Duration(days: i)));
      final d = zero();
      for (final r in list.where((x) => x['gun'] == k)) {
        final gr = sevkGrpOf(r);
        if (d.containsKey(gr)) d[gr] = d[gr]! + sevkPaletOf(r);
      }
      out.add({'lab': '${k.substring(8)}.${k.substring(5, 7)}', 'd': d});
    }
    return out;
  }

  Widget _rowCard(Map<String, dynamic> r, [bool edit = false, bool del = false]) {
    final g = sevkGrpOf(r);
    return _box(Row(children: [
      SizedBox(width: 48, child: Text('${r['saat'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600))),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${r['musteri'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
          Row(children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1), decoration: BoxDecoration(color: kSevkGrpColor[g], borderRadius: BorderRadius.circular(999)), child: Text(kSevkGrpLabel[g]!, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700))),
            const SizedBox(width: 6),
            Text('${r['yer'] ?? ''} · ${r['arac'] ?? ''}', style: const TextStyle(fontSize: 12, color: kMuted)),
          ]),
        ]),
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text('${sevkPaletOf(r).round()} palet', style: const TextStyle(fontWeight: FontWeight.w700)),
        Text('${(r['durum'] ?? '')}', style: const TextStyle(fontSize: 12, color: kMuted)),
      ]),
      if (edit) IconButton(onPressed: () => _addDialog(r), icon: const Icon(Icons.edit, size: 18)),
      if (del) IconButton(onPressed: () => _delete(r), icon: const Icon(Icons.delete_outline, size: 18, color: Color(0xFFC92A2A))),
    ]));
  }

  Future<void> _delete(Map<String, dynamic> r) async {
    if (!await confirm(context, 'Sevk kaydı silinsin mi?', '${r['musteri'] ?? ''} · ${r['gun'] ?? ''} ${r['saat'] ?? ''}', 'Sil')) return;
    try {
      await db.collection('shipments').doc('${r['id']}').delete();
      toast('Silindi');
    } catch (e) {
      toast('Silinemedi: $e');
    }
  }

  Future<void> _addDialog(Map<String, dynamic>? r) async {
    final gun = TextEditingController(text: r != null ? '${r['gun']}' : dayKey(DateTime.now()));
    final saat = TextEditingController(text: r != null ? '${r['saat'] ?? ''}' : '');
    final musteri = TextEditingController(text: r != null ? '${r['musteri'] ?? ''}' : '');
    final yer = TextEditingController(text: r != null ? '${r['yer'] ?? ''}' : '');
    final palet = TextEditingController(text: r != null ? '${sevkPaletOf(r).round()}' : '1');
    final koli = TextEditingController(text: r != null ? '${r['koli'] ?? 0}' : '0');
    final arac = TextEditingController(text: r != null ? '${r['arac'] ?? ''}' : '');
    final sofor = TextEditingController(text: r != null ? '${r['sofor'] ?? ''}' : '');
    final acik = TextEditingController(text: r != null ? '${r['aciklama'] ?? ''}' : '');
    String grup = r != null ? sevkGrpOf(r) : 'icpiyasa';
    String durum = r != null ? '${r['durum'] ?? 'Sevk'}' : 'Sevk';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        return AlertDialog(
          title: Text(r != null ? 'Sevki düzenle' : 'Yeni sevk'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _tf(gun, 'Tarih (YYYY-AA-GG)'),
              _tf(saat, 'Saat (örn. 09:30)'),
              _tf(musteri, 'Müşteri'),
              DropdownButtonFormField<String>(value: grup, decoration: const InputDecoration(labelText: 'Grup'), items: const [DropdownMenuItem(value: 'icpiyasa', child: Text('İç piyasa')), DropdownMenuItem(value: 'ihracat', child: Text('İhracat')), DropdownMenuItem(value: 'zincir', child: Text('Zincir market')), DropdownMenuItem(value: 'diger', child: Text('Diğer'))], onChanged: (v) => grup = v ?? grup),
              _tf(yer, 'Sevk yeri'),
              _tf(palet, 'Palet', num: true),
              _tf(koli, 'Koli adet', num: true),
              _tf(arac, 'Araç'),
              _tf(sofor, 'Şoför adı'),
              DropdownButtonFormField<String>(value: durum, decoration: const InputDecoration(labelText: 'Durum'), items: const [DropdownMenuItem(value: 'Sevk', child: Text('Sevk')), DropdownMenuItem(value: 'Depolama', child: Text('Depolama')), DropdownMenuItem(value: 'Parsiyel', child: Text('Parsiyel'))], onChanged: (v) => durum = v ?? durum),
              _tf(acik, 'Açıklama'),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(r != null ? 'Kaydet' : 'Ekle')),
          ],
        );
      }),
    );
    if (ok != true) return;
    final data = {
      'gun': gun.text.trim(),
      'saat': saat.text.trim(),
      'musteri': musteri.text.trim(),
      'grup': grup,
      'yer': yer.text.trim(),
      'palet': int.tryParse(palet.text.trim()) ?? 0,
      'koli': int.tryParse(koli.text.trim()) ?? 0,
      'arac': arac.text.trim(),
      'sofor': sofor.text.trim(),
      'durum': durum,
      'aciklama': acik.text.trim(),
    };
    try {
      if (r != null) {
        await db.collection('shipments').doc('${r['id']}').update(data);
      } else {
        await db.collection('shipments').add({...data, 'createdBy': widget.me.name, 'createdByUid': widget.me.uid, 'createdAt': FieldValue.serverTimestamp()});
      }
      toast('Kaydedildi');
    } catch (e) {
      toast('Kaydedilemedi: $e');
    }
  }

  Widget _tf(TextEditingController c, String l, {bool num = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TextField(controller: c, keyboardType: num ? TextInputType.number : TextInputType.text, decoration: InputDecoration(labelText: l, isDense: true)),
      );

  Future<void> _export(List<Map<String, dynamic>> list) async {
    try {
      final excel = xl.Excel.createExcel();
      final s = excel['Sevkler'];
      s.appendRow(['Tarih', 'Saat', 'Müşteri', 'Grup', 'Sevk yeri', 'Palet', 'Koli', 'Araç', 'Şoför', 'Durum'].map((e) => xl.TextCellValue(e)).toList());
      final rows = list.toList()..sort((a, b) => '${b['gun']}${b['saat']}'.compareTo('${a['gun']}${a['saat']}'));
      for (final r in rows) {
        s.appendRow([
          xl.TextCellValue('${r['gun'] ?? ''}'),
          xl.TextCellValue('${r['saat'] ?? ''}'),
          xl.TextCellValue('${r['musteri'] ?? ''}'),
          xl.TextCellValue(kSevkGrpLabel[sevkGrpOf(r)] ?? ''),
          xl.TextCellValue('${r['yer'] ?? ''}'),
          xl.IntCellValue(sevkPaletOf(r).round()),
          xl.IntCellValue((r['koli'] is num) ? (r['koli'] as num).toInt() : 0),
          xl.TextCellValue('${r['arac'] ?? ''}'),
          xl.TextCellValue('${r['sofor'] ?? ''}'),
          xl.TextCellValue('${r['durum'] ?? ''}'),
        ]);
      }
      final bytes = excel.encode();
      if (bytes == null) return;
      await shareBytes(bytes, 'gunluk_sevk_${dayKey(DateTime.now())}.xlsx', 'Bind Günlük Sevkler');
    } catch (e) {
      toast('Excel hatası: $e');
    }
  }
}
