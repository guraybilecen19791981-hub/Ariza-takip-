part of 'main.dart';

// ---------------------------------------------------------------------------
// SÜREÇ TAKİBİ (uygulama): web ile aynı veri. Bölümüme gelen talepler, üstlen / bitti / başkasını bekliyor,
// başka bölüme talep, termin önerisi, yorum, süreç açma (fotoğraf ekleriyle), süreç sayfası ve dosyalar.
// ---------------------------------------------------------------------------

class SrDept {
  final String key;
  final String name;
  final List<String> members;
  final List<String> managers;
  const SrDept(this.key, this.name, this.members, this.managers);
  factory SrDept.fromMap(dynamic m) {
    final x = m is Map ? m : <String, dynamic>{};
    List<String> l(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : <String>[];
    return SrDept((x['key'] ?? '').toString(), (x['name'] ?? '').toString(), l(x['members']), l(x['managers']));
  }
}

const List<SrDept> kSrDefDepts = [
  SrDept('ihracat', 'İhracat', [], []),
  SrDept('planlama', 'Planlama', [], []),
  SrDept('arge', 'Ar-Ge', [], []),
  SrDept('satinalma', 'Satınalma', [], []),
  SrDept('tasarim', 'Tasarım', [], []),
  SrDept('depo', 'Depo', [], []),
];
const List<String> kSrOpen = ['bekliyor', 'islemde', 'bekleme'];
const Map<String, String> kSrSt = {
  'bekliyor': 'Sahipsiz · üstlenilmedi',
  'islemde': 'İşlemde',
  'bekleme': 'Başkasını bekliyor',
  'bitti': 'Bitti',
  'red': 'Reddedildi',
  'iptal': 'İptal edildi',
};
const Map<String, String> kSrPst = {'acik': 'Devam ediyor', 'siparis': 'Siparişe döndü', 'iptal': 'İptal'};

Color srColor(String st) => st == 'bekliyor'
    ? const Color(0xFFC92A2A)
    : st == 'islemde'
        ? const Color(0xFF1D4ED8)
        : st == 'bekleme'
            ? const Color(0xFFB35C00)
            : st == 'bitti'
                ? const Color(0xFF1B6B2B)
                : kMuted;

String srDur(double sec) {
  final m = (sec / 60).round();
  if (m < 60) return '$m dk';
  final h = m ~/ 60;
  if (h < 48) return '$h sa${m % 60 > 0 ? ' ${m % 60} dk' : ''}';
  return '${h ~/ 24} gün ${h % 24} sa';
}

class SrTask {
  final String id, procId, procNo, procTitle, fromDept, toDept, title, desc, status, ownerUid, ownerName, createdBy, createdByUid, doneNote, waitNote, parentId;
  final DateTime? termin, createdAt, claimedAt, doneAt, waitStart;
  final int waitSec;
  final Map<String, dynamic>? terminProp;
  SrTask(
      {required this.id,
      required this.procId,
      required this.procNo,
      required this.procTitle,
      required this.fromDept,
      required this.toDept,
      required this.title,
      required this.desc,
      required this.status,
      required this.ownerUid,
      required this.ownerName,
      required this.createdBy,
      required this.createdByUid,
      required this.doneNote,
      required this.waitNote,
      required this.parentId,
      this.termin,
      this.createdAt,
      this.claimedAt,
      this.doneAt,
      this.waitStart,
      this.waitSec = 0,
      this.terminProp});
  factory SrTask.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? <String, dynamic>{};
    String s(String k) => (m[k] ?? '').toString();
    return SrTask(
      id: d.id,
      procId: s('procId'),
      procNo: s('procNo'),
      procTitle: s('procTitle'),
      fromDept: s('fromDept'),
      toDept: s('toDept'),
      title: s('title'),
      desc: s('desc'),
      status: s('status').isEmpty ? 'bekliyor' : s('status'),
      ownerUid: s('ownerUid'),
      ownerName: s('ownerName'),
      createdBy: s('createdBy'),
      createdByUid: s('createdByUid'),
      doneNote: s('doneNote'),
      waitNote: s('waitNote'),
      parentId: s('parentId'),
      termin: tsToDate(m['termin']),
      createdAt: tsToDate(m['createdAt']),
      claimedAt: tsToDate(m['claimedAt']),
      doneAt: tsToDate(m['doneAt']),
      waitStart: tsToDate(m['waitStart']),
      waitSec: _int(m['waitSec']),
      terminProp: m['terminProp'] is Map ? Map<String, dynamic>.from(m['terminProp'] as Map) : null,
    );
  }
  bool get open => kSrOpen.contains(status);
  bool get late {
    final tm = termin;
    if (tm == null) return false;
    final end = doneAt;
    return end != null ? end.isAfter(tm) : (open && DateTime.now().isAfter(tm));
  }

  // Süre parçaları (sn): sahipsiz · işlem · başkasını bekleme · toplam
  ({double unowned, double work, double wait, double total}) get dur {
    final now = DateTime.now();
    final c = createdAt ?? now;
    final end = doneAt ?? now;
    final total = math.max(0, end.difference(c).inSeconds).toDouble();
    final unowned = math.max(0, (claimedAt ?? end).difference(c).inSeconds).toDouble();
    var wait = waitSec.toDouble();
    if (status == 'bekleme' && waitStart != null) wait += math.max(0, now.difference(waitStart!).inSeconds);
    return (unowned: unowned, work: math.max(0, total - unowned - wait).toDouble(), wait: wait, total: total);
  }
}

class SrProc {
  final String id, no, title, customer, logoNo, desc, startDept, status, createdBy, closedBy, closeNote;
  final DateTime? createdAt, closedAt;
  SrProc(
      {required this.id,
      required this.no,
      required this.title,
      required this.customer,
      required this.logoNo,
      required this.desc,
      required this.startDept,
      required this.status,
      required this.createdBy,
      required this.closedBy,
      required this.closeNote,
      this.createdAt,
      this.closedAt});
  factory SrProc.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? <String, dynamic>{};
    String s(String k) => (m[k] ?? '').toString();
    return SrProc(
        id: d.id,
        no: s('no'),
        title: s('title'),
        customer: s('customer'),
        logoNo: s('logoNo'),
        desc: s('desc'),
        startDept: s('startDept'),
        status: s('status').isEmpty ? 'acik' : s('status'),
        createdBy: s('createdBy'),
        closedBy: s('closedBy'),
        closeNote: s('closeNote'),
        createdAt: tsToDate(m['createdAt']),
        closedAt: tsToDate(m['closedAt']));
  }
}

class SurecOps {
  static List<SrDept> depts = List<SrDept>.from(kSrDefDepts);
  static int escalateHours = 4;
  static final ValueNotifier<int> cfgVersion = ValueNotifier<int>(0);
  static CollectionReference<Map<String, dynamic>> get procs => db.collection('processes');
  static CollectionReference<Map<String, dynamic>> get tasks => db.collection('procTasks');

  static Stream<void> cfgStream() => db.collection('config').doc('surec').snapshots().map((s) {
        final x = s.data() ?? <String, dynamic>{};
        final l = x['depts'] is List ? (x['depts'] as List).map(SrDept.fromMap).where((d) => d.key.isNotEmpty).toList() : <SrDept>[];
        depts = l.isEmpty ? List<SrDept>.from(kSrDefDepts) : l;
        escalateHours = _int(x['escalateHours']) > 0 ? _int(x['escalateHours']) : 4;
        cfgVersion.value++;
      });
  static String dn(String k) => depts.where((d) => d.key == k).map((d) => d.name).firstOrNull ?? k;
  static List<String> myDepts(AppUser me) => depts.where((d) => d.members.contains(me.uid) || d.managers.contains(me.uid)).map((d) => d.key).toList();
  static bool yon(AppUser me) => me.isAdmin || me.can('surec', 'yonet');
  static bool canAct(AppUser me, SrTask t) => yon(me) || (me.can('surec', 'gir') && myDepts(me).contains(t.toDept));
  static bool canReq(AppUser me, SrTask t) => yon(me) || (me.can('surec', 'gir') && myDepts(me).contains(t.fromDept));
  static bool isMgr(AppUser me, String dept) => depts.any((d) => d.key == dept && d.managers.contains(me.uid));
  static bool unownedLong(SrTask t) => t.status == 'bekliyor' && DateTime.now().difference(t.createdAt ?? DateTime.now()).inMinutes >= escalateHours * 60;

  static List<SrTask> _conv(QuerySnapshot<Map<String, dynamic>> s) => s.docs.map((d) => SrTask.fromDoc(d)).toList();
  static Stream<List<SrTask>> openTasks() => tasks.where('status', whereIn: kSrOpen).snapshots().map(_conv);
  static Stream<List<SrTask>> tasksOf(String procId) => tasks.where('procId', isEqualTo: procId).snapshots().map((s) => _conv(s)..sort((a, b) => (a.createdAt ?? DateTime(2000)).compareTo(b.createdAt ?? DateTime(2000))));

  static Future<void> log(String procId, String text, {String kind = 'sistem', String taskId = ''}) => procs.doc(procId).collection('log').add({
        't': Timestamp.now(),
        't2': DateTime.now().millisecondsSinceEpoch,
        'by': currentUser?.name ?? '',
        'byUid': currentUser?.uid ?? '',
        'text': text,
        'kind': kind,
        'taskId': taskId,
      });
  static Future<void> touch(String procId) => procs.doc(procId).update({'lastAt': Timestamp.now()});

  static Future<String> nextNo() async {
    final y = DateTime.now().year;
    final ref = db.collection('counters').doc('surec$y');
    final n = await db.runTransaction<int>((tx) async {
      final d = await tx.get(ref);
      final v = (d.exists ? _int(d.data()?['n']) : 0) + 1;
      tx.set(ref, {'n': v});
      return v;
    });
    return 'SR-$y-${n.toString().padLeft(4, '0')}';
  }

  static Future<void> addPhotos(String procId, List<Uint8List> photos, {String taskId = ''}) async {
    final names = <String>[];
    for (var i = 0; i < photos.length; i++) {
      final pf = await photoFields('surec/$procId', photos[i]);
      final name = 'foto_${DateTime.now().millisecondsSinceEpoch}_${i + 1}.jpg';
      await procs.doc(procId).collection('files').add({
        'name': name,
        'size': photos[i].length,
        'type': 'image/jpeg',
        ...pf,
        'taskId': taskId,
        'by': currentUser?.name ?? '',
        'byUid': currentUser?.uid ?? '',
        't': Timestamp.now(),
      });
      names.add(name);
    }
    if (names.isNotEmpty) await log(procId, 'Dosya eklendi: ${names.join(', ')}', kind: 'dosya', taskId: taskId);
  }

  static Future<String> createProcess(String dept, String title, String customer, String logoNo, String desc, List<Uint8List> photos) async {
    final no = await nextNo();
    final ref = procs.doc();
    await ref.set({
      'no': no,
      'title': title,
      'customer': customer,
      'logoNo': logoNo,
      'desc': desc,
      'startDept': dept,
      'status': 'acik',
      'createdBy': currentUser?.name ?? '',
      'createdByUid': currentUser?.uid ?? '',
      'createdAt': Timestamp.now(),
      'lastAt': Timestamp.now(),
      'closedAt': null,
      'closedBy': '',
      'closeNote': '',
    });
    await log(ref.id, 'Süreç başlatıldı (${dn(dept)})');
    if (photos.isNotEmpty) await addPhotos(ref.id, photos);
    return ref.id;
  }

  static Future<void> createTasks(String procId, String procNo, String procTitle, String fromDept, List<String> toDepts, String title, String desc, DateTime? termin,
      {String parentId = ''}) async {
    final b = db.batch();
    for (final td in toDepts) {
      b.set(tasks.doc(), {
        'procId': procId,
        'procNo': procNo,
        'procTitle': procTitle,
        'fromDept': fromDept,
        'toDept': td,
        'title': title,
        'desc': desc,
        'termin': termin == null ? null : Timestamp.fromDate(DateTime(termin.year, termin.month, termin.day, 17)),
        'status': 'bekliyor',
        'ownerUid': '',
        'ownerName': '',
        'createdBy': currentUser?.name ?? '',
        'createdByUid': currentUser?.uid ?? '',
        'createdAt': Timestamp.now(),
        'claimedAt': null,
        'doneAt': null,
        'doneNote': '',
        'waitSec': 0,
        'waitStart': null,
        'waitNote': '',
        'terminProp': null,
        'parentId': parentId,
      });
    }
    await b.commit();
    await log(procId, 'Talep gönderildi: ${dn(fromDept)} → ${toDepts.map(dn).join(', ')} · "$title"${termin == null ? '' : ' · termin ${fmtDay(termin)}'}', kind: 'talep');
    await touch(procId);
  }

  static Future<void> _upd(SrTask t, Map<String, dynamic> data, String text) async {
    await tasks.doc(t.id).update(data);
    await log(t.procId, text, kind: 'talep', taskId: t.id);
    await touch(t.procId);
  }

  static int _waitAdd(SrTask t) => t.status == 'bekleme' && t.waitStart != null ? DateTime.now().difference(t.waitStart!).inSeconds : 0;
  static Future<void> claim(SrTask t) => _upd(t, {'status': 'islemde', 'ownerUid': currentUser?.uid ?? '', 'ownerName': currentUser?.name ?? '', 'claimedAt': t.claimedAt == null ? Timestamp.now() : Timestamp.fromDate(t.claimedAt!)},
      '${dn(t.toDept)}: "${t.title}" talebini ${currentUser?.name ?? ''} üstlendi');
  static Future<void> wait(SrTask t, String note) => _upd(t, {'status': 'bekleme', 'waitStart': Timestamp.now(), 'waitNote': note}, '${dn(t.toDept)}: "${t.title}" başkasını bekliyor · $note');
  static Future<void> resume(SrTask t) => _upd(t, {'status': 'islemde', 'waitStart': null, 'waitSec': t.waitSec + _waitAdd(t)}, '${dn(t.toDept)}: "${t.title}" işleme devam ediyor');
  static Future<void> finish(SrTask t, String note, bool rejected) => _upd(t, {
        'status': rejected ? 'red' : 'bitti',
        'doneAt': Timestamp.now(),
        'doneNote': note,
        'waitStart': null,
        'waitSec': t.waitSec + _waitAdd(t),
        if (t.ownerUid.isEmpty) ...{'ownerUid': currentUser?.uid ?? '', 'ownerName': currentUser?.name ?? '', 'claimedAt': Timestamp.now()},
      }, '${dn(t.toDept)}: "${t.title}" ${rejected ? 'reddedildi' : 'bitti'} · $note');
  static Future<void> cancel(SrTask t, String note) =>
      _upd(t, {'status': 'iptal', 'doneAt': Timestamp.now(), 'doneNote': note, 'waitStart': null}, '${dn(t.fromDept)}: "${t.title}" talebi iptal edildi · $note');
  static Future<void> proposeTermin(SrTask t, DateTime d, String note) => _upd(t, {
        'terminProp': {'t': Timestamp.fromDate(DateTime(d.year, d.month, d.day, 17)), 'by': currentUser?.name ?? '', 'note': note}
      }, '${dn(t.toDept)}: "${t.title}" için yeni termin önerdi: ${fmtDay(d)}${note.isEmpty ? '' : ' · $note'}');
  static Future<void> terminDecide(SrTask t, bool ok) =>
      _upd(t, ok ? {'termin': t.terminProp?['t'], 'terminProp': null} : {'terminProp': null}, '${dn(t.fromDept)}: önerilen termin ${ok ? 'kabul edildi' : 'reddedildi'} ("${t.title}")');
  static Future<void> comment(String procId, String text, {String taskId = ''}) async {
    await log(procId, text, kind: 'yorum', taskId: taskId);
    await touch(procId);
  }

  static Future<void> closeProcess(SrProc p, String status, String note, {String? logoNo}) async {
    await procs.doc(p.id).update({'status': status, 'closedAt': Timestamp.now(), 'closedBy': currentUser?.name ?? '', 'closeNote': note, 'lastAt': Timestamp.now(), if (logoNo != null) 'logoNo': logoNo});
    await log(p.id, 'Süreç kapandı: ${kSrPst[status]}${note.isEmpty ? '' : ' · $note'}');
  }

  static Future<void> reopen(SrProc p) async {
    await procs.doc(p.id).update({'status': 'acik', 'closedAt': null, 'lastAt': Timestamp.now()});
    await log(p.id, 'Süreç yeniden açıldı');
  }
}

// ---- Ortak pencereler
Future<DateTime?> srPickDay(BuildContext context, DateTime? initial) =>
    showDatePicker(context: context, initialDate: initial ?? DateTime.now().add(const Duration(days: 2)), firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime(2100));

class _SrTaskInput {
  final String from;
  final List<String> to;
  final String title, desc;
  final DateTime? termin;
  final bool wait;
  _SrTaskInput(this.from, this.to, this.title, this.desc, this.termin, this.wait);
}

Future<_SrTaskInput?> srTaskDialog(BuildContext context, AppUser me, {String? fromFixed, SrTask? parent}) {
  final froms = fromFixed != null ? [fromFixed] : (SurecOps.yon(me) ? SurecOps.depts.map((d) => d.key).toList() : SurecOps.myDepts(me));
  if (froms.isEmpty) {
    toast('Talep açmak için bir bölüme atanmalısınız (web: Süreç takibi → Bölümler ve ayarlar).');
    return Future.value(null);
  }
  var from = froms.first;
  final to = <String>{};
  final title = TextEditingController(), desc = TextEditingController();
  DateTime? termin;
  var wait = parent != null && parent.status == 'islemde';
  return showDialog<_SrTaskInput>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setS) => AlertDialog(
        title: Text(parent != null ? 'Başka bölüme talep' : 'Yeni talep'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (froms.length > 1)
              DropdownButtonFormField<String>(
                value: from,
                decoration: const InputDecoration(labelText: 'Talep eden bölüm'),
                items: [for (final k in froms) DropdownMenuItem(value: k, child: Text(SurecOps.dn(k)))],
                onChanged: (v) => setS(() => from = v ?? from),
              )
            else
              Text('Talep eden: ${SurecOps.dn(from)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text('Talep edilen bölüm(ler) · her birine ayrı talep gider', style: TextStyle(color: kMuted, fontSize: 12)),
            for (final dp in SurecOps.depts.where((x) => x.key != from))
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: to.contains(dp.key),
                title: Text(dp.name),
                onChanged: (v) => setS(() => v == true ? to.add(dp.key) : to.remove(dp.key)),
              ),
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Ne isteniyor?')),
            TextField(controller: desc, minLines: 1, maxLines: 4, decoration: const InputDecoration(labelText: 'Açıklama')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final x = await srPickDay(d, termin);
                if (x != null) setS(() => termin = x);
              },
              icon: const Icon(Icons.event, size: 18),
              label: Text(termin == null ? 'Termin seç (isteğe bağlı)' : 'Termin: ${fmtDay(termin!)}'),
            ),
            if (parent != null && parent.status == 'islemde')
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: wait,
                title: const Text('Kendi talebim "başkasını bekliyor" olsun'),
                onChanged: (v) => setS(() => wait = v == true),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
          FilledButton(
            onPressed: () {
              if (to.isEmpty) {
                toast('Talep edilecek bölüm seçin.');
                return;
              }
              if (title.text.trim().isEmpty) {
                toast('Ne istendiğini yazın.');
                return;
              }
              Navigator.pop(d, _SrTaskInput(from, to.toList(), title.text.trim(), desc.text.trim(), termin, wait));
            },
            child: const Text('Gönder'),
          ),
        ],
      ),
    ),
  );
}

Future<void> srRun(Future<void> Function() f, String ok) async {
  try {
    await f();
    if (ok.isNotEmpty) toast(ok);
  } catch (e) {
    toast('Kaydedilemedi: $e');
  }
}

// Talep işlemleri
Future<void> srTaskAction(BuildContext context, AppUser me, SrTask t, String a) async {
  switch (a) {
    case 'claim':
      return srRun(() => SurecOps.claim(t), 'Üstlendiniz');
    case 'resume':
      return srRun(() => SurecOps.resume(t), 'İşleme devam');
    case 'wait':
      {
        final n = await askText(context, 'Başkasını bekliyor', 'Ne / kimi bekliyorsunuz?', ok: 'Kaydet', mustFill: true);
        if (n != null) await srRun(() => SurecOps.wait(t, n.trim()), '');
        return;
      }
    case 'done':
    case 'red':
      {
        final n = await askText(context, a == 'done' ? 'Bitti · ${t.title}' : 'Reddet · ${t.title}', a == 'done' ? 'Sonuç / yapılan iş' : 'Red nedeni',
            ok: a == 'done' ? 'Bitti' : 'Reddet', mustFill: true);
        if (n == null) return;
        await srRun(() => SurecOps.finish(t, n.trim(), a == 'red'), a == 'done' ? 'Talep bitti' : 'Talep reddedildi');
        if (a == 'done' && context.mounted && await confirm(context, 'Fotoğraf eklensin mi?', 'İsterseniz sonuca fotoğraf ekleyebilirsiniz.', 'Fotoğraf ekle')) {
          if (!context.mounted) return;
          final b = await pickPhotoBytes(context);
          if (b != null) await srRun(() => SurecOps.addPhotos(t.procId, [b], taskId: t.id), 'Fotoğraf eklendi');
        }
        return;
      }
    case 'cancel':
      {
        final n = await askText(context, 'Talebi iptal et', 'Neden?', ok: 'İptal et', mustFill: true);
        if (n != null) await srRun(() => SurecOps.cancel(t, n.trim()), 'Talep iptal edildi');
        return;
      }
    case 'prop':
      {
        final d = await srPickDay(context, t.termin);
        if (d == null || !context.mounted) return;
        final n = await askText(context, 'Farklı termin: ${fmtDay(d)}', 'Neden? (isteğe bağlı)', ok: 'Öner');
        if (n != null) await srRun(() => SurecOps.proposeTermin(t, d, n.trim()), 'Termin önerildi');
        return;
      }
    case 'tok':
    case 'tno':
      return srRun(() => SurecOps.terminDecide(t, a == 'tok'), a == 'tok' ? 'Termin kabul edildi' : 'Termin reddedildi');
    case 'note':
      {
        final n = await askText(context, 'Yorum · ${t.title}', 'Yorum', ok: 'Kaydet', mustFill: true);
        if (n != null) await srRun(() => SurecOps.comment(t.procId, '${SurecOps.dn(t.toDept)} talebi "${t.title}": ${n.trim()}', taskId: t.id), 'Yorum eklendi');
        return;
      }
    case 'sub':
      {
        final v = await srTaskDialog(context, me, fromFixed: t.toDept, parent: t);
        if (v == null) return;
        await srRun(() async {
          await SurecOps.createTasks(t.procId, t.procNo, t.procTitle, v.from, v.to, v.title, v.desc, v.termin, parentId: t.id);
          if (v.wait && t.status == 'islemde') await SurecOps.wait(t, '${v.to.map(SurecOps.dn).join(', ')} bekleniyor: ${v.title}');
        }, 'Talep gönderildi');
        return;
      }
    case 'proc':
      if (context.mounted) await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SurecProcPage(procId: t.procId)));
      return;
  }
}

class SrTaskCard extends StatelessWidget {
  final SrTask t;
  final AppUser me;
  final bool showProc;
  const SrTaskCard({super.key, required this.t, required this.me, this.showProc = true});

  @override
  Widget build(BuildContext context) {
    final c = srColor(t.status), d = t.dur, act = SurecOps.canAct(me, t), req = SurecOps.canReq(me, t);
    Widget b(String a, String l, {Color? fg, Color? bg}) => Padding(
          padding: const EdgeInsets.only(right: 6, top: 6),
          child: bg != null
              ? FilledButton(style: FilledButton.styleFrom(backgroundColor: bg, visualDensity: VisualDensity.compact), onPressed: () => srTaskAction(context, me, t, a), child: Text(l))
              : OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: fg, visualDensity: VisualDensity.compact), onPressed: () => srTaskAction(context, me, t, a), child: Text(l)),
        );
    final acts = <Widget>[
      if (t.open && act) ...[
        if (t.status == 'bekliyor') b('claim', '✋ Üstlendim', bg: const Color(0xFF1D4ED8)),
        if (t.status == 'islemde') b('wait', '⏸ Bekliyor'),
        if (t.status == 'bekleme') b('resume', '▶ Devam'),
        b('done', '✓ Bitti', fg: const Color(0xFF1B6B2B)),
        b('sub', '↗ Başka bölüm'),
        if (t.terminProp == null) b('prop', '📅 Termin öner'),
        b('red', 'Reddet', fg: const Color(0xFFC92A2A)),
      ],
      if (t.open && req && t.terminProp != null) ...[b('tok', 'Termini kabul et', fg: const Color(0xFF1B6B2B)), b('tno', 'Termini reddet', fg: const Color(0xFFC92A2A))],
      if (t.open && req && !act) b('cancel', 'İptal et', fg: const Color(0xFFC92A2A)),
      b('note', '💬 Yorum'),
      if (showProc) b('proc', 'Süreci aç'),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border(left: BorderSide(color: c, width: 5))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (showProc) Text('${t.procNo} · ${t.procTitle}', style: const TextStyle(color: kMuted, fontSize: 12)),
        Row(children: [
          Expanded(child: Text(t.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(999)),
            child: Text(kSrSt[t.status] ?? t.status, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ]),
        Text('${SurecOps.dn(t.fromDept)} → ${SurecOps.dn(t.toDept)}${t.ownerName.isEmpty ? '' : ' · ${t.ownerName}'} · ${t.createdBy} ${fmtDT(t.createdAt)}', style: const TextStyle(fontSize: 13)),
        if (t.desc.isNotEmpty) Text(t.desc, style: const TextStyle(fontSize: 13)),
        Text(
            t.termin == null ? 'Termin yok' : 'Termin: ${fmtDay(t.termin!)}${t.late ? ' · GECİKTİ' : ''}',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.late ? const Color(0xFFC92A2A) : null)),
        if (t.terminProp != null)
          Text('Önerilen termin: ${fmtDay(tsToDate(t.terminProp!['t']) ?? DateTime.now())} (${t.terminProp!['by'] ?? ''}${(t.terminProp!['note'] ?? '').toString().isEmpty ? '' : ': ${t.terminProp!['note']}'})',
              style: const TextStyle(fontSize: 12, color: Color(0xFFB35C00), fontWeight: FontWeight.w700)),
        if (t.status == 'bekleme') Text('Bekleme nedeni: ${t.waitNote}', style: const TextStyle(fontSize: 12, color: Color(0xFFB35C00))),
        if (SurecOps.unownedLong(t)) Text('⚠ ${srDur(d.unowned)} sahipsiz bekliyor', style: const TextStyle(fontSize: 12, color: Color(0xFFC92A2A), fontWeight: FontWeight.w700)),
        if (!t.open && t.doneNote.isNotEmpty) Text('${t.status == 'bitti' ? 'Sonuç' : 'Not'}: ${t.doneNote} · ${fmtDT(t.doneAt)}', style: const TextStyle(fontSize: 13)),
        Text('Sahipsiz ${srDur(d.unowned)} · işlem ${srDur(d.work)} · bekleme ${srDur(d.wait)} · toplam ${srDur(d.total)}', style: const TextStyle(fontSize: 11, color: kMuted)),
        Wrap(children: acts),
      ]),
    );
  }
}

// ---- Ana ekran
class SurecHome extends StatefulWidget {
  final AppUser me;
  const SurecHome({super.key, required this.me});
  @override
  State<SurecHome> createState() => _SurecHomeState();
}

class _SurecHomeState extends State<SurecHome> {
  StreamSubscription? _cfg;
  String _q = '';
  // akışlar bir kez açılır (her yenilemede yeniden bağlanmasın)
  final Stream<List<SrTask>> _open = SurecOps.openTasks();
  final Stream<QuerySnapshot<Map<String, dynamic>>> _pRecent =
      SurecOps.procs.where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(DateTime.now().subtract(const Duration(days: 60)))).snapshots();
  final Stream<QuerySnapshot<Map<String, dynamic>>> _pOpen = SurecOps.procs.where('status', isEqualTo: 'acik').snapshots();
  @override
  void initState() {
    super.initState();
    _cfg = SurecOps.cfgStream().listen((_) {
      if (mounted) setState(() {});
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _cfg?.cancel();
    super.dispose();
  }

  Future<void> _newProcess() async {
    final me = widget.me;
    final ds = SurecOps.yon(me) ? SurecOps.depts.map((d) => d.key).toList() : SurecOps.myDepts(me);
    if (ds.isEmpty) {
      toast('Süreç başlatmak için bir bölüme atanmalısınız (web: Süreç takibi → Bölümler ve ayarlar).');
      return;
    }
    var dept = ds.first;
    final title = TextEditingController(), cust = TextEditingController(), logo = TextEditingController(), desc = TextEditingController();
    final photos = <Uint8List>[];
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setS) => AlertDialog(
          title: const Text('Yeni süreç'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (ds.length > 1)
                DropdownButtonFormField<String>(
                  value: dept,
                  decoration: const InputDecoration(labelText: 'Başlatan bölüm'),
                  items: [for (final k in ds) DropdownMenuItem(value: k, child: Text(SurecOps.dn(k)))],
                  onChanged: (v) => setS(() => dept = v ?? dept),
                ),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Başlık (ne için?)')),
              TextField(controller: cust, decoration: const InputDecoration(labelText: 'Müşteri')),
              TextField(controller: logo, decoration: const InputDecoration(labelText: 'Logo sipariş no (isteğe bağlı)')),
              TextField(controller: desc, minLines: 1, maxLines: 4, decoration: const InputDecoration(labelText: 'Açıklama')),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final p in photos) ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.memory(p, width: 56, height: 56, fit: BoxFit.cover)),
                OutlinedButton.icon(
                  onPressed: () async {
                    final b = await pickPhotoBytes(d);
                    if (b != null) setS(() => photos.add(b));
                  },
                  icon: const Icon(Icons.add_a_photo, size: 18),
                  label: const Text('Fotoğraf'),
                ),
              ]),
              const Text('PDF / Excel dosyalarını web panelinden ekleyebilirsiniz.', style: TextStyle(color: kMuted, fontSize: 12)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Başlat')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (title.text.trim().isEmpty) {
      toast('Başlık yazın.');
      return;
    }
    try {
      toast('Süreç oluşturuluyor…');
      final id = await SurecOps.createProcess(dept, title.text.trim(), cust.text.trim(), logo.text.trim(), desc.text.trim(), photos);
      if (mounted) await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SurecProcPage(procId: id)));
    } catch (e) {
      toast('Kaydedilemedi: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Süreç takibi'),
          actions: [...commonActions(me)],
          bottom: const TabBar(tabs: [Tab(text: 'Bende'), Tab(text: 'Süreçler'), Tab(text: 'Kimde ne var')]),
        ),
        floatingActionButton: me.can('surec', 'gir')
            ? FloatingActionButton.extended(backgroundColor: kOrange, foregroundColor: Colors.white, onPressed: _newProcess, icon: const Icon(Icons.add), label: const Text('Yeni süreç'))
            : null,
        body: StreamBuilder<List<SrTask>>(
          stream: _open,
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text('Hata: ${snap.error}'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final open = snap.data!;
            return TabBarView(children: [_mine(open), _procs(open), _board(open)]);
          },
        ),
      ),
    );
  }

  Widget _sec(String t, List<SrTask> l, String empty) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(2, 14, 2, 6), child: Text('$t (${l.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
        if (l.isEmpty) Text(empty, style: const TextStyle(color: kMuted)),
        for (final x in l) SrTaskCard(t: x, me: widget.me),
      ]);

  Widget _mine(List<SrTask> open) {
    final me = widget.me, my = SurecOps.myDepts(me), yon = SurecOps.yon(me);
    if (my.isEmpty && !yon) {
      return const Padding(
          padding: EdgeInsets.all(24),
          child: Text('Henüz bir bölüme atanmadınız. Admin web panelinde Süreç takibi → Bölümler ve ayarlar sekmesinden sizi bölümünüze eklemeli.', textAlign: TextAlign.center));
    }
    final mine = open.where((t) => my.contains(t.toDept) || (yon && my.isEmpty)).toList();
    final un = mine.where((t) => t.status == 'bekliyor').toList()..sort((a, b) => (a.createdAt ?? DateTime(2000)).compareTo(b.createdAt ?? DateTime(2000)));
    final own = mine.where((t) => t.status != 'bekliyor' && t.ownerUid == me.uid).toList();
    final other = mine.where((t) => t.status != 'bekliyor' && t.ownerUid != me.uid).toList();
    final out = open.where((t) => my.contains(t.fromDept) && !my.contains(t.toDept)).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 90), children: [
      Text('Bölümleriniz: ${my.isEmpty ? 'tümü (yönetici)' : my.map(SurecOps.dn).join(', ')}', style: const TextStyle(color: kMuted, fontSize: 12)),
      _sec('Bölümüme gelen, sahipsiz', un, 'Sahipsiz talep yok.'),
      _sec('Üstlendiklerim', own, 'Üstlendiğiniz açık talep yok.'),
      _sec('Bölümümde başkalarının üstlendikleri', other, '—'),
      _sec('Bölümümün başka bölümlerden beklediği', out, 'Beklenen talep yok.'),
    ]);
  }

  Widget _procs(List<SrTask> open) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _pRecent,
      builder: (context, s1) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _pOpen,
        builder: (context, s2) {
          final map = <String, SrProc>{};
          for (final d in [...?s1.data?.docs, ...?s2.data?.docs]) {
            map[d.id] = SrProc.fromDoc(d);
          }
          final q = _q.toLowerCase();
          final list = map.values.where((p) => q.isEmpty || [p.no, p.title, p.customer, p.logoNo, p.createdBy].join(' ').toLowerCase().contains(q)).toList()
            ..sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
          return ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 90), children: [
            TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Ara: süreç no, başlık, müşteri…', isDense: true), onChanged: (v) => setState(() => _q = v)),
            const SizedBox(height: 8),
            if (list.isEmpty) const Padding(padding: EdgeInsets.only(top: 30), child: Center(child: Text('Süreç yok.', style: TextStyle(color: kMuted)))),
            for (final p in list)
              Builder(builder: (context) {
                final op = open.where((t) => t.procId == p.id).toList();
                final late = op.where((t) => t.late).length;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SurecProcPage(procId: p.id))),
                    title: Text('${p.no} · ${p.title}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        '${kSrPst[p.status] ?? p.status} · ${SurecOps.dn(p.startDept)}${p.customer.isEmpty ? '' : ' · ${p.customer}'}\n${op.length} açık talep${late > 0 ? ' · $late gecikti' : ''}${op.isEmpty ? '' : ' · şu an: ${op.map((t) => SurecOps.dn(t.toDept)).toSet().join(', ')}'}',
                        style: TextStyle(color: late > 0 ? const Color(0xFFC92A2A) : null)),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
                  ),
                );
              }),
          ]);
        },
      ),
    );
  }

  Widget _board(List<SrTask> open) {
    return ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 90), children: [
      Text('Sahipsiz talep ${SurecOps.escalateHours} saat sonra bölüm yöneticisine çıkar.', style: const TextStyle(color: kMuted, fontSize: 12)),
      const SizedBox(height: 8),
      for (final d in SurecOps.depts)
        Builder(builder: (context) {
          final ts = open.where((t) => t.toDept == d.key).toList();
          final un = ts.where((t) => t.status == 'bekliyor').length, lt = ts.where((t) => t.late).length, wt = ts.where((t) => t.status == 'bekleme').length;
          final bad = un > 0 || lt > 0;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border(top: BorderSide(color: bad ? const Color(0xFFC92A2A) : (ts.isEmpty ? const Color(0xFF1B6B2B) : const Color(0xFF1D4ED8)), width: 4))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('${ts.length} açık talep', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              Text('$un sahipsiz · $lt gecikmiş · $wt başkasını bekliyor', style: TextStyle(fontSize: 13, color: bad ? const Color(0xFFC92A2A) : kMuted)),
            ]),
          );
        }),
    ]);
  }
}

// ---- Süreç sayfası
class SurecProcPage extends StatelessWidget {
  final String procId;
  const SurecProcPage({super.key, required this.procId});

  Future<void> _openFile(Map<String, dynamic> f) async {
    try {
      toast('Dosya açılıyor…');
      final path = (f['path'] ?? '').toString(), name = (f['name'] ?? 'dosya').toString();
      List<int>? bytes;
      if (path.isNotEmpty) {
        bytes = await FirebaseStorage.instance.ref(path).getData(30 * 1024 * 1024);
      } else if ((f['data'] ?? '').toString().isNotEmpty) {
        bytes = base64Decode((f['data'] ?? '').toString());
      }
      if (bytes == null) {
        toast('Dosya okunamadı.');
        return;
      }
      await shareBytes(bytes, name, name);
    } catch (e) {
      toast('Dosya açılamadı: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = currentUser!;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: SurecOps.procs.doc(procId).snapshots(),
      builder: (context, ps) {
        if (!ps.hasData) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        if (!ps.data!.exists) return Scaffold(appBar: AppBar(), body: const Center(child: Text('Süreç bulunamadı.')));
        final p = SrProc.fromDoc(ps.data!);
        final owner = SurecOps.yon(me) || SurecOps.myDepts(me).contains(p.startDept);
        return Scaffold(
          appBar: AppBar(title: Text(p.no)),
          body: StreamBuilder<List<SrTask>>(
            stream: SurecOps.tasksOf(procId),
            builder: (context, ts) {
              final tasks = ts.data ?? const <SrTask>[];
              final byD = <String, double>{};
              for (final t in tasks.where((t) => t.status != 'iptal')) {
                byD[t.toDept] = (byD[t.toDept] ?? 0) + t.dur.total;
              }
              final end = p.closedAt ?? DateTime.now();
              return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 40), children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                    Text('${kSrPst[p.status] ?? p.status} · ${SurecOps.dn(p.startDept)} · ${p.createdBy} ${fmtFull(p.createdAt)}', style: const TextStyle(color: kMuted, fontSize: 13)),
                    if (p.customer.isNotEmpty) Text('Müşteri: ${p.customer}'),
                    if (p.logoNo.isNotEmpty) Text('Logo no: ${p.logoNo}'),
                    if (p.desc.isNotEmpty) Text(p.desc),
                    Text('Toplam süre ${srDur(end.difference(p.createdAt ?? end).inSeconds.toDouble())}', style: const TextStyle(color: kMuted, fontSize: 13)),
                    if (byD.isNotEmpty)
                      Wrap(spacing: 4, runSpacing: 4, children: [
                        for (final e in byD.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
                          Chip(visualDensity: VisualDensity.compact, label: Text('${SurecOps.dn(e.key)}: ${srDur(e.value)}', style: const TextStyle(fontSize: 12))),
                      ]),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      if (me.can('surec', 'gir') && p.status == 'acik')
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: kOrange),
                          onPressed: () async {
                            final froms = SurecOps.myDepts(me);
                            final v = await srTaskDialog(context, me, fromFixed: froms.contains(p.startDept) ? p.startDept : null);
                            if (v != null) await srRun(() => SurecOps.createTasks(p.id, p.no, p.title, v.from, v.to, v.title, v.desc, v.termin), 'Talep gönderildi');
                          },
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Yeni talep'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final b = await pickPhotoBytes(context);
                          if (b != null) await srRun(() => SurecOps.addPhotos(p.id, [b]), 'Fotoğraf eklendi');
                        },
                        icon: const Icon(Icons.add_a_photo, size: 18),
                        label: const Text('Fotoğraf'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final n = await askText(context, 'Yorum', 'Yorum', ok: 'Kaydet', mustFill: true);
                          if (n != null) await srRun(() => SurecOps.comment(p.id, n.trim()), 'Yorum eklendi');
                        },
                        icon: const Icon(Icons.comment_outlined, size: 18),
                        label: const Text('Yorum'),
                      ),
                      if (owner && p.status == 'acik') ...[
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: kGreen),
                          onPressed: () async {
                            final n = await askText(context, 'Siparişe döndü · kapat', 'Logo sipariş no', initial: p.logoNo, ok: 'Kapat');
                            if (n != null) await srRun(() => SurecOps.closeProcess(p, 'siparis', '', logoNo: n.trim()), 'Süreç kapandı');
                          },
                          child: const Text('Siparişe döndü'),
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFC92A2A)),
                          onPressed: () async {
                            final n = await askText(context, 'Süreci iptal et', 'Neden?', ok: 'İptal et', mustFill: true);
                            if (n != null) await srRun(() => SurecOps.closeProcess(p, 'iptal', n.trim()), 'Süreç iptal edildi');
                          },
                          child: const Text('İptal et'),
                        ),
                      ],
                      if (owner && p.status != 'acik') OutlinedButton(onPressed: () => srRun(() => SurecOps.reopen(p), 'Süreç yeniden açıldı'), child: const Text('Yeniden aç')),
                    ]),
                  ]),
                ),
                const SizedBox(height: 12),
                const Text('Dosyalar', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: SurecOps.procs.doc(procId).collection('files').orderBy('t').snapshots(),
                  builder: (context, fs) {
                    final files = fs.data?.docs ?? const [];
                    if (files.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('Dosya yok.', style: TextStyle(color: kMuted)));
                    return Column(children: [
                      for (final f in files)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(((f.data()['type'] ?? '').toString()).startsWith('image') ? Icons.image_outlined : Icons.description_outlined),
                          title: Text((f.data()['name'] ?? '').toString()),
                          subtitle: Text('${f.data()['by'] ?? ''} · ${fmtDT(tsToDate(f.data()['t']))}'),
                          trailing: const Icon(Icons.open_in_new, size: 18),
                          onTap: () => _openFile(f.data()),
                        ),
                    ]);
                  },
                ),
                const SizedBox(height: 8),
                Text('Talepler (${tasks.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 6),
                if (tasks.isEmpty) const Text('Henüz talep yok.', style: TextStyle(color: kMuted)),
                for (final t in tasks) SrTaskCard(t: t, me: me, showProc: false),
                const SizedBox(height: 8),
                const Text('Geçmiş ve yorumlar', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: SurecOps.procs.doc(procId).collection('log').orderBy('t2', descending: true).limit(200).snapshots(),
                  builder: (context, ls) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final e in ls.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text.rich(TextSpan(children: [
                          TextSpan(text: '${fmtFull(tsToDate(e.data()['t']))}  ', style: const TextStyle(color: kMuted, fontSize: 12)),
                          TextSpan(
                              text: '${e.data()['kind'] == 'yorum' ? '💬 ' : ''}${e.data()['text'] ?? ''}',
                              style: TextStyle(fontWeight: e.data()['kind'] == 'yorum' ? FontWeight.w700 : FontWeight.w400)),
                          TextSpan(text: ' · ${e.data()['by'] ?? ''}', style: const TextStyle(color: kMuted, fontSize: 12)),
                        ])),
                      ),
                  ]),
                ),
              ]);
            },
          ),
        );
      },
    );
  }
}
