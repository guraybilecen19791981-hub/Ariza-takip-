part of 'main.dart';

// ---------------------------------------------------------------------------
// Arıza gıda güvenliği onayı (Kalite). Kapanan makine arızaları Kalite'nin onayına düşer.
// Kalite: Uygun / Uygun değil (görsel isteğe bağlı) ya da teknik hizmetten / makine operatöründen
// bilgi ve görsel ister; onlar yorum + görselle cevap verir. Arıza raporlarına ve performansa girmez.
// ---------------------------------------------------------------------------

bool canQc(AppUser? me) => canApprovePhoto(me, const ['kalite']);

class QcOps {
  static DocumentReference<Map<String, dynamic>> get cfg => db.collection('config').doc('qc');
  static CollectionReference<Map<String, dynamic>> notes(String fid) => MFaultOps.col.doc(fid).collection('qcNotes');
  static CollectionReference<Map<String, dynamic>> photos(String fid) => MFaultOps.col.doc(fid).collection('qcPhotos');

  static Future<void> _note(String fid, String kind, String text, List<Uint8List> ps, {List<String> to = const <String>[], String role = ''}) async {
    final n = notes(fid).doc();
    final now = Timestamp.now();
    await n.set({
      'kind': kind, // uygun | uygunsuz | soru | cevap
      'text': text,
      'to': to,
      'role': role,
      'by': currentUser?.name ?? '',
      'byUid': currentUser?.uid ?? '',
      't': now,
      'photoCount': ps.length,
    });
    final ms = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < ps.length; i++) {
      final fields = await photoFields('machineFaults/$fid/qc', ps[i]);
      await photos(fid).add({'i': ms + i, 'noteId': n.id, ...fields, 'by': currentUser?.name ?? '', 't': now});
    }
  }

  static Future<void> decide(MFault f, bool ok, String note, List<Uint8List> ps) async {
    await _note(f.id, ok ? 'uygun' : 'uygunsuz', note, ps, role: 'kalite');
    await MFaultOps.col.doc(f.id).update({
      'qcStatus': ok ? 'uygun' : 'uygunsuz',
      'qcNote': note,
      'qcBy': currentUser?.name ?? '',
      'qcByUid': currentUser?.uid ?? '',
      'qcAt': Timestamp.now(),
      'qcPhotoCount': FieldValue.increment(ps.length),
    });
  }

  // Kalite bilgi / görsel ister: teknik hizmet (atanan teknisyenler) ve / veya makine operatörü (arızayı bildiren)
  static Future<void> ask(MFault f, List<String> uids, List<String> who, String note, List<Uint8List> ps) async {
    await _note(f.id, 'soru', note, ps, to: who, role: 'kalite');
    await MFaultOps.col.doc(f.id).update({
      if (!f.qcDone) 'qcStatus': 'bilgi',
      'qcAskOpen': FieldValue.arrayUnion(uids),
      'qcAskAll': FieldValue.arrayUnion(uids),
      'qcAskAt': Timestamp.now(),
      'qcAskBy': currentUser?.name ?? '',
      'qcAskNote': note,
      'qcPhotoCount': FieldValue.increment(ps.length),
    });
  }

  static String roleOf(MFault f, String uid) =>
      (uid == f.assigneeUid || uid == f.assignee2Uid) ? 'teknik' : (uid == f.reportedByUid ? 'operator' : 'diger');

  static Future<void> reply(MFault f, String text, List<Uint8List> ps) async {
    final uid = currentUser?.uid ?? '';
    await _note(f.id, 'cevap', text, ps, role: roleOf(f, uid));
    await MFaultOps.col.doc(f.id).update({
      'qcAskOpen': FieldValue.arrayRemove([uid]),
      'qcReplyAt': Timestamp.now(),
      'qcReplyBy': currentUser?.name ?? '',
    });
  }
}

const Map<String, String> kQcRole = {'kalite': 'Kalite', 'teknik': 'Teknik hizmet', 'operator': 'Makine operatörü', 'diger': ''};
const Map<String, String> kQcKind = {'uygun': 'Gıda açısından uygun', 'uygunsuz': 'Gıda açısından uygun değil', 'soru': 'Bilgi / görsel istedi', 'cevap': 'Cevap verdi'};

Color qcColor(MFault f) {
  if (f.qcStatus == 'uygun') return const Color(0xFF1B6B2B);
  if (f.qcStatus == 'uygunsuz') return const Color(0xFFC92A2A);
  return const Color(0xFFB35C00);
}

String qcLabel(MFault f) {
  final base = f.qcStatus == 'uygun'
      ? 'Gıda açısından uygun'
      : f.qcStatus == 'uygunsuz'
          ? 'Gıda açısından uygun değil'
          : 'Gıda güvenliği onayı bekliyor';
  return f.qcAskOpen.isEmpty ? base : '$base · bilgi bekleniyor (${f.qcAskOpen.length})';
}

// Yazı + isteğe bağlı görseller alan ortak pencere. who: bilgi istenecek kişiler seçimi (Kalite)
class _QcInput {
  final String text;
  final List<Uint8List> photos;
  final bool ok;
  final Set<String> who;
  _QcInput(this.text, this.photos, this.ok, this.who);
}

Future<_QcInput?> _qcDialog(BuildContext context, String title,
    {bool decision = false, Map<String, String> who = const {}, bool textRequired = false, String textLabel = 'Açıklama'}) async {
  final text = TextEditingController();
  final photos = <Uint8List>[];
  var ok = true;
  final sel = <String>{...who.keys};
  return showDialog<_QcInput>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setS) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (decision) ...[
              RadioListTile<bool>(contentPadding: EdgeInsets.zero, value: true, groupValue: ok, onChanged: (v) => setS(() => ok = true), title: const Text('Gıda açısından uygun (sorun yok)')),
              RadioListTile<bool>(contentPadding: EdgeInsets.zero, value: false, groupValue: ok, onChanged: (v) => setS(() => ok = false), title: const Text('Gıda açısından uygun değil')),
            ],
            if (who.isNotEmpty) ...[
              const Text('Kimden istensin?', style: TextStyle(fontWeight: FontWeight.w700)),
              for (final e in who.entries)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: sel.contains(e.key),
                  title: Text(e.value),
                  onChanged: (v) => setS(() => v == true ? sel.add(e.key) : sel.remove(e.key)),
                ),
            ],
            TextField(
              controller: text,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(labelText: textLabel),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < photos.length; i++)
                Stack(children: [
                  ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(photos[i], width: 72, height: 72, fit: BoxFit.cover)),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: InkWell(
                      onTap: () => setS(() => photos.removeAt(i)),
                      child: Container(color: Colors.black54, child: const Icon(Icons.close, color: Colors.white, size: 18)),
                    ),
                  ),
                ]),
              if (photos.length < 10)
                OutlinedButton.icon(
                  onPressed: () async {
                    final b = await pickPhotoBytes(d);
                    if (b != null) setS(() => photos.add(b));
                  },
                  icon: const Icon(Icons.add_a_photo, size: 18),
                  label: const Text('Görsel (isteğe bağlı)'),
                ),
            ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
          FilledButton(
            onPressed: () {
              final t = text.text.trim();
              if ((textRequired || (decision && !ok)) && t.isEmpty) {
                toast(decision ? 'Uygun değilse açıklama yazın.' : 'Lütfen açıklama yazın.');
                return;
              }
              if (who.isNotEmpty && sel.isEmpty) {
                toast('En az bir kişi seçin.');
                return;
              }
              Navigator.pop(d, _QcInput(t, photos, ok, sel));
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    ),
  );
}

// Kalite: karar ver
Future<void> qcDecideFlow(BuildContext context, MFault f) async {
  final v = await _qcDialog(context, 'Gıda güvenliği onayı · ${f.machineName}', decision: true, textLabel: 'Açıklama (uygun değilse zorunlu)');
  if (v == null) return;
  try {
    toast('Kaydediliyor…');
    await QcOps.decide(f, v.ok, v.text, v.photos);
    toast(v.ok ? 'Gıda güvenliği onayı verildi' : 'Uygun değil olarak kaydedildi');
  } catch (e) {
    toast('Kaydedilemedi: $e');
  }
}

// Kalite: bilgi / görsel iste
Future<void> qcAskFlow(BuildContext context, MFault f) async {
  final who = <String, String>{};
  final techs = <String>[f.assigneeUid, f.assignee2Uid].where((x) => x.isNotEmpty).toList();
  if (techs.isNotEmpty) who['teknik'] = 'Teknik hizmet (${[f.assigneeName, f.assignee2Name].where((x) => x.isNotEmpty).join(' + ')})';
  if (f.reportedByUid.isNotEmpty) who['operator'] = 'Makine operatörü (${f.reportedBy})';
  if (who.isEmpty) {
    toast('Bu arızada bilgi istenecek kişi bulunamadı.');
    return;
  }
  final v = await _qcDialog(context, 'Bilgi / görsel iste · ${f.machineName}', who: who, textRequired: true, textLabel: 'Ne istiyorsunuz? (yorum)');
  if (v == null) return;
  final uids = <String>{
    if (v.who.contains('teknik')) ...techs,
    if (v.who.contains('operator')) f.reportedByUid,
  }..remove(currentUser?.uid);
  if (uids.isEmpty) {
    toast('Seçilen kişi siz olduğunuz için istek gönderilmedi.');
    return;
  }
  try {
    toast('Gönderiliyor…');
    await QcOps.ask(f, uids.toList(), v.who.map((k) => kQcRole[k] ?? k).toList(), v.text, v.photos);
    toast('Bilgi isteği gönderildi');
  } catch (e) {
    toast('Gönderilemedi: $e');
  }
}

// Teknik hizmet / operatör: cevap ver
Future<void> qcReplyFlow(BuildContext context, MFault f) async {
  final v = await _qcDialog(context, 'Kalite\'ye cevap · ${f.machineName}', textRequired: true, textLabel: 'Bilgi / açıklama');
  if (v == null) return;
  try {
    toast('Gönderiliyor…');
    await QcOps.reply(f, v.text, v.photos);
    toast('Cevabınız Kalite\'ye gönderildi');
  } catch (e) {
    toast('Gönderilemedi: $e');
  }
}

// Arızanın gıda güvenliği sayfası: özet, yazışma (yorum + görseller), işlemler
class QcFaultPage extends StatelessWidget {
  final String faultId;
  const QcFaultPage({super.key, required this.faultId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: MFaultOps.col.doc(faultId).snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Scaffold(appBar: AppBar(), body: Center(child: Text('Hata: ${snap.error}')));
        if (!snap.hasData) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        if (!snap.data!.exists) return Scaffold(appBar: AppBar(), body: const Center(child: Text('Arıza kaydı bulunamadı.')));
        final f = MFault.fromDoc(snap.data!);
        final me = currentUser;
        final kalite = canQc(me);
        final asked = me != null && f.qcAskOpen.contains(me.uid);
        final canReply = me != null && f.qcAskAll.contains(me.uid);
        return Scaffold(
          appBar: AppBar(title: Text('Gıda güvenliği · ${f.machineName}')),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border(left: BorderSide(color: qcColor(f), width: 5))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(qcLabel(f), style: TextStyle(color: qcColor(f), fontWeight: FontWeight.w800, fontSize: 16)),
                if (f.qcDone) Text('${f.qcBy} · ${fmtFull(f.qcAt)}${f.qcNote.isEmpty ? '' : ' · ${f.qcNote}'}', style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 6),
                Text('${f.code} · ${f.grp.title}${f.noStop ? ' · duruşsuz' : ''}', style: const TextStyle(color: kMuted, fontSize: 12)),
                Text('${f.machineName}${f.line.isEmpty ? '' : ' · ${f.line}'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(f.desc),
                Text('Yapılan iş: ${f.doneNote.isEmpty ? '—' : f.doneNote}', style: const TextStyle(color: kMuted, fontSize: 13)),
                Text('Teknisyen: ${[f.assigneeName, f.assignee2Name].where((x) => x.isNotEmpty).join(' + ').isEmpty ? '—' : [f.assigneeName, f.assignee2Name].where((x) => x.isNotEmpty).join(' + ')} · Bildiren: ${f.reportedBy}',
                    style: const TextStyle(color: kMuted, fontSize: 13)),
                Text('Arıza kapandı: ${fmtFull(f.approvedAt)}${f.approvedBy.isEmpty ? '' : ' · ${f.approvedBy}'}', style: const TextStyle(color: kMuted, fontSize: 13)),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MFaultDetailPage(faultId: f.id))),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Arıza detayı'),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            if (asked)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: kOrange, minimumSize: const Size.fromHeight(48)),
                onPressed: () => qcReplyFlow(context, f),
                icon: const Icon(Icons.reply),
                label: const Text('Kalite bilgi istiyor · cevap ver (yorum + görsel)'),
              )
            else if (canReply && !kalite)
              OutlinedButton.icon(onPressed: () => qcReplyFlow(context, f), icon: const Icon(Icons.reply), label: const Text('Ek bilgi / görsel gönder')),
            if (kalite && f.status == 'kapandi') ...[
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: kGreen, minimumSize: const Size.fromHeight(46)),
                    onPressed: () => qcDecideFlow(context, f),
                    icon: const Icon(Icons.verified),
                    label: Text(f.qcDone ? 'Kararı değiştir' : 'Onay ver'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    onPressed: () => qcAskFlow(context, f),
                    icon: const Icon(Icons.help_outline),
                    label: const Text('Bilgi / görsel iste'),
                  ),
                ),
              ]),
            ],
            const SizedBox(height: 14),
            const Text('Yazışma', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 6),
            QcThread(faultId: f.id),
          ]),
        );
      },
    );
  }
}

class QcThread extends StatelessWidget {
  final String faultId;
  const QcThread({super.key, required this.faultId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: QcOps.notes(faultId).orderBy('t').snapshots(),
      builder: (context, ns) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: QcOps.photos(faultId).orderBy('i').snapshots(),
        builder: (context, ps) {
          final notes = ns.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
          final photos = ps.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
          final orphan = photos.where((p) => (p.data()['noteId'] ?? '').toString().isEmpty).toList();
          if (notes.isEmpty && orphan.isEmpty) return const Text('Henüz yazışma yok.', style: TextStyle(color: kMuted));
          Widget gallery(List<QueryDocumentSnapshot<Map<String, dynamic>>> l) => Wrap(spacing: 6, runSpacing: 6, children: [
                for (final p in l)
                  GestureDetector(
                    onTap: () => openStoredImage(context, (p.data()['url'] ?? '').toString(), (p.data()['data'] ?? '').toString()),
                    child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: storedImage((p.data()['url'] ?? '').toString(), (p.data()['data'] ?? '').toString(), width: 84, height: 84)),
                  ),
              ]);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final n in notes)
              Builder(builder: (context) {
                final m = n.data();
                final kind = (m['kind'] ?? '').toString();
                final mine = photos.where((p) => p.data()['noteId'] == n.id).toList();
                final to = m['to'] is List ? (m['to'] as List).join(', ') : '';
                final c = kind == 'uygun' ? const Color(0xFF1B6B2B) : (kind == 'uygunsuz' ? const Color(0xFFC92A2A) : (kind == 'soru' ? const Color(0xFFB35C00) : const Color(0xFF1D4ED8)));
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border(left: BorderSide(color: c, width: 4))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${m['by'] ?? ''}${(kQcRole[m['role']] ?? '').isEmpty ? '' : ' (${kQcRole[m['role']]})'} · ${kQcKind[kind] ?? kind}${to.isEmpty ? '' : ' → $to'}',
                        style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 13)),
                    Text(fmtFull(tsToDate(m['t'])), style: const TextStyle(color: kMuted, fontSize: 12)),
                    if ((m['text'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text((m['text'] ?? '').toString())),
                    if (mine.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: gallery(mine)),
                  ]),
                );
              }),
            if (orphan.isNotEmpty) ...[
              const Text('Görseller', style: TextStyle(color: kMuted, fontSize: 12)),
              const SizedBox(height: 4),
              gallery(orphan),
            ],
          ]);
        },
      ),
    );
  }
}

// Onaylar sekmesindeki "Arıza gıda onayı" listesi (Kalite)
class QcList extends StatefulWidget {
  const QcList({super.key});
  @override
  State<QcList> createState() => _QcListState();
}

class _QcListState extends State<QcList> {
  bool _done = false;
  String _q = '';
  final Stream<DocumentSnapshot<Map<String, dynamic>>> _cfg = QcOps.cfg.snapshots();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _cfg,
      builder: (context, cs) {
        final start = tsToDate(cs.data?.data()?['startAt']);
        if (!cs.hasData) return const Center(child: CircularProgressIndicator());
        if (start == null) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Takip henüz başlatılmadı. Admin web panelinde "Görsel onaylar → Arıza gıda onayı" sekmesini bir kez açtığında başlar.',
                textAlign: TextAlign.center, style: TextStyle(color: kMuted)),
          );
        }
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: MFaultOps.col.where('approvedAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start)).snapshots(),
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text('Hata: ${snap.error}'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final all = snap.data!.docs.map((d) => MFault.fromDoc(d)).where((f) => f.status == 'kapandi').toList();
            final pend = all.where((f) => !f.qcDone).toList();
            final done = all.where((f) => f.qcDone).toList();
            final q = _q.toLowerCase();
            final list = (_done ? done : pend)
                .where((f) => q.isEmpty || [f.code, f.machineName, f.line, f.desc, f.doneNote, f.assigneeName, f.qcBy, f.qcNote].join(' ').toLowerCase().contains(q))
                .toList()
              ..sort((a, b) => ((_done ? b.qcAt : b.approvedAt) ?? DateTime(2000)).compareTo((_done ? a.qcAt : a.approvedAt) ?? DateTime(2000)));
            return ListView(padding: const EdgeInsets.all(12), children: [
              SegmentedButton<bool>(
                segments: [ButtonSegment(value: false, label: Text('Bekleyen (${pend.length})')), ButtonSegment(value: true, label: Text('Onaylanan (${done.length})'))],
                selected: {_done},
                onSelectionChanged: (v) => setState(() => _done = v.first),
              ),
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Ara: arıza no, makine, açıklama, kişi', isDense: true),
                onChanged: (v) => setState(() => _q = v),
              ),
              const SizedBox(height: 6),
              const Text('Kapanan makine arızaları gıda güvenliği açısından Kalite\'nin onayına düşer. Arıza raporlarına girmez.',
                  style: TextStyle(color: kMuted, fontSize: 12)),
              const SizedBox(height: 8),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Center(child: Text(_done ? 'Onaylanan arıza yok.' : 'Gıda güvenliği onayı bekleyen arıza yok.', style: const TextStyle(color: kMuted))),
                ),
              for (final f in list)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: qcColor(f), width: 1.5)),
                  child: ListTile(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => QcFaultPage(faultId: f.id))),
                    title: Text('${f.machineName} · ${f.desc}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${qcLabel(f)}\n${f.code} · kapandı ${fmtDT(f.approvedAt)}${f.qcDone ? ' · ${f.qcBy} ${fmtDT(f.qcAt)}' : ''}',
                        style: TextStyle(color: qcColor(f), fontSize: 12)),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
                  ),
                ),
            ]);
          },
        );
      },
    );
  }
}
