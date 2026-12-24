import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:excel/excel.dart' as xl;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

part 'pack.dart';
part 'pallet.dart';
part 'machine.dart';
part 'mfault.dart';
part 'account.dart';
part 'notes.dart';
part 'trash.dart';
part 'fperf.dart';
part 'approvals.dart';
part 'qc.dart';
part 'menu.dart';
part 'surec.dart';
part 'kolipalet.dart';
part 'shipments.dart';
part 'malkabul.dart';
part 'lojistik.dart';
part 'game.dart';

// ---------------------------------------------------------------------------
// Ayarlar
// ---------------------------------------------------------------------------

const String kAdminEmail = 'guraybilecen19791981@gmail.com';
const int kMaxPhotos = 30; // kayıt başına en fazla görsel

// Web sürümü (iPhone / tarayıcı) panelle aynı web uygulama kimliğini kullanır.
const FirebaseOptions kWebFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyDBP2FfIl7lVdktLFpEhZkr9hHGkvq3Qzo',
  appId: '1:360683668152:web:40dc7c04eec57a42edaa4d',
  messagingSenderId: '360683668152',
  projectId: 'ariza-takip-3bce3',
  authDomain: 'ariza-takip-3bce3.firebaseapp.com',
  storageBucket: 'ariza-takip-3bce3.firebasestorage.app',
);

FirebaseOptions get kFirebaseOptions => kIsWeb ? kWebFirebaseOptions : kAndroidFirebaseOptions;

const FirebaseOptions kAndroidFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyD1W2Y4eH-OfoZH5GK7L1CpzP1SxiAhGEM',
  appId: '1:360683668152:android:80ef3e57f06392c4edaa4d',
  messagingSenderId: '360683668152',
  projectId: 'ariza-takip-3bce3',
  storageBucket: 'ariza-takip-3bce3.firebasestorage.app',
);

const List<String> kDefaultMachines = ['Hakos', 'Bühler', 'Kabuk hattı'];

const Color kDark = Color(0xFF16191D);
const Color kOrange = Color(0xFFC2410C);
const Color kBg = Color(0xFFF2F3F5);
const Color kMuted = Color(0xFF5B636E);
const Color kGreen = Color(0xFF2B8A3E);

const Map<String, String> kRoleLabels = {
  'bekliyor': 'Onay bekliyor',
  'bildiren': 'Bildiren',
  'sef': 'Teknik Müdür',
  'teknisyen': 'Teknisyen',
  'admin': 'Admin',
  'paketci': 'Paketleme sorumlusu',
  'kalite': 'Kalite',
  'vardiya': 'Vardiya amiri',
  'ihracat': 'İhracat',
  'planlama': 'Planlama',
  'depo': 'Depo / palet sorumlusu',
  'izleyen': 'İzleyen',
};

// Panel yetkileri: yok < gor < gir < yonet
const List<String> kPermLevels = ['yok', 'gor', 'gir', 'yonet'];
const Map<String, String> kPermLabels = {'yok': 'Yok', 'gor': 'Görür', 'gir': 'Girer / düzenler', 'yonet': 'Yönetir / onaylar'};
// Arıza paneli kaldırıldı (kayıtlar veritabanında duruyor; ileride diğer panellerle birleştirilecek).
const bool kArizaPanel = false;
const Map<String, String> kModules = {
  if (kArizaPanel) 'ariza': 'Arıza',
  'paketleme': 'Paketleme',
  'paletleme': 'Paletleme',
  'hat': 'Sargı makineleri',
  'uretim': 'Üretim makineleri',
  'tesis': 'Tesis ekipmanları',
  'teknik': 'Teknik hizmet',
  'onay': 'Görsel onaylar',
  'surec': 'Süreç takibi',
  'kolipalet': 'Koli / palet hesabı',
  'sevk': 'Günlük sevk',
  'malkabul': 'Mal kabul',
  'lojistik': 'Lojistik maliyet',
  'rapor': 'Raporlar / Excel',
};

// Süreç takibi varsayılanları (web ile aynı); koli / palet hesabı varsayılan kapalı (admin kişi bazında açar)
const Map<String, String> kSurecDefault = {'admin': 'yonet', 'ihracat': 'gir', 'planlama': 'gir', 'depo': 'gir', 'kalite': 'gor', 'sef': 'gor', 'vardiya': 'gor'};

// Görsel onaylar varsayılan yetkileri: Görür = paneli görür; Girer = kendi rolüne istenen görselleri onaylar;
// Yönetir = istenen rol fark etmeksizin tüm görselleri onaylar. Admin kişi bazında değiştirir.
const Map<String, String> kOnayDefault = {
  'admin': 'yonet',
  'kalite': 'gir',
  'ihracat': 'gir',
};

// Tesis ekipmanları varsayılan yetkileri (hat başlarındaki operatörler de arıza bildirebilsin)
const Map<String, String> kTesisDefault = {
  'admin': 'yonet',
  'sef': 'yonet',
  'teknisyen': 'gir',
  'vardiya': 'yonet',
  'paketci': 'gir',
  'bildiren': 'gir',
  'kalite': 'gor',
  'ihracat': 'gor',
  'planlama': 'gor',
  'izleyen': 'gor',
};

// Teknik hizmet (makine arızaları) varsayılan yetkileri
const Map<String, String> kTechDefault = {
  'admin': 'yonet',
  'sef': 'yonet',
  'teknisyen': 'gir',
  'vardiya': 'gor',
  'kalite': 'gor',
  'ihracat': 'gor',
  'planlama': 'gor',
  'izleyen': 'gor',
};

// ---------------------------------------------------------------------------
// Özel roller (web panelinden ya da uygulamadan admin tanımlar; config/roles belgesinde)
// ---------------------------------------------------------------------------
class CustomRole {
  final String key;
  final String label;
  final Map<String, String> perms;
  final bool approver; // paketlemede görsel onayı verebilir
  final bool packAlerts; // paketleme duruş uyarısı alır
  const CustomRole(this.key, this.label, this.perms, this.approver, this.packAlerts);

  factory CustomRole.fromMap(dynamic m) {
    final x = (m is Map) ? m : <String, dynamic>{};
    final p = <String, String>{for (final k in kModules.keys) k: 'yok'};
    final raw = x['perms'];
    if (raw is Map) raw.forEach((k, v) => p[k.toString()] = v.toString());
    // eski özel roller: "onay veren" işaretliyse görsel onay yetkisi varsayılan Girer
    if (!(raw is Map && raw.containsKey('onay'))) p['onay'] = x['approver'] == true ? 'gir' : 'yok';
    return CustomRole((x['key'] ?? '').toString(), (x['label'] ?? '').toString(), p, x['approver'] == true, x['packAlerts'] == true);
  }

  Map<String, dynamic> toMap() => {'key': key, 'label': label, 'perms': perms, 'approver': approver, 'packAlerts': packAlerts};
}

// ---------------------------------------------------------------------------
// Geçmiş: açık kayıtlar her zaman canlı; bitmiş kayıtlar seçilen aralık kadar geriye yüklenir
// ---------------------------------------------------------------------------
const Map<int, String> kHistOpts = {7: 'Son 7 gün', 30: 'Son 30 gün', 90: 'Son 3 ay', 180: 'Son 6 ay', 365: 'Son 1 yıl', 730: 'Son 2 yıl', 3650: 'Tüm geçmiş'};
final ValueNotifier<int> gHistDays = ValueNotifier<int>(30);
Timestamp histFrom() => Timestamp.fromDate(DateTime.now().subtract(Duration(days: gHistDays.value)));

// Birden çok canlı listeyi tek listede birleştirir (aynı kayıt bir kez)
Stream<List<T>> mergeLists<T>(List<Stream<List<T>>> streams, String Function(T) id) {
  late StreamController<List<T>> c;
  final latest = List<List<T>?>.filled(streams.length, null);
  final subs = <StreamSubscription<List<T>>>[];
  void emit() {
    if (latest.any((e) => e == null)) return;
    final m = <String, T>{};
    for (final l in latest) {
      for (final x in l!) {
        m[id(x)] = x;
      }
    }
    c.add(m.values.toList());
  }

  c = StreamController<List<T>>(onListen: () {
    for (var i = 0; i < streams.length; i++) {
      final idx = i;
      subs.add(streams[idx].listen((v) {
        latest[idx] = v;
        emit();
      }, onError: c.addError));
    }
  }, onCancel: () async {
    for (final s in subs) {
      await s.cancel();
    }
  });
  return c.stream;
}

// Seçili aralık dışındaki eski bir kaydı numarasıyla bulur (tam eşleşme)
Future<List<DocumentSnapshot<Map<String, dynamic>>>> findInHistory(String col, String field, String val) async {
  final v = val.trim();
  if (v.isEmpty) return [];
  final out = <String, DocumentSnapshot<Map<String, dynamic>>>{};
  for (final x in {v, v.toUpperCase()}) {
    final s = await db.collection(col).where(field, isEqualTo: x).get();
    for (final d in s.docs) {
      out[d.id] = d;
    }
  }
  return out.values.toList();
}

class HistBar extends StatelessWidget {
  final VoidCallback? onFind;
  const HistBar({super.key, this.onFind});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: gHistDays,
      builder: (context, days, _) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          const Text('Geçmiş: ', style: TextStyle(color: kMuted)),
          DropdownButton<int>(
            value: kHistOpts.containsKey(days) ? days : 30,
            underline: const SizedBox.shrink(),
            items: kHistOpts.entries.map((e) => DropdownMenuItem<int>(value: e.key, child: Text(e.value))).toList(),
            onChanged: (v) {
              if (v == null) return;
              gHistDays.value = v;
              if (v >= 365) toast('Uzun geçmiş yükleniyor, liste biraz geç açılabilir.');
            },
          ),
          const Spacer(),
          if (onFind != null) TextButton.icon(onPressed: onFind, icon: const Icon(Icons.manage_search, size: 18), label: const Text('Tüm geçmişte ara')),
        ]),
      ),
    );
  }
}

Map<String, CustomRole> gCustomRoles = {};
final ValueNotifier<int> roleVersion = ValueNotifier<int>(0);
StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _roleSub;

void ensureRoleListener() {
  _roleSub ??= db.collection('config').doc('roles').snapshots().listen((s) {
    final raw = s.data()?['items'];
    final m = <String, CustomRole>{};
    if (raw is List) {
      for (final e in raw) {
        final r = CustomRole.fromMap(e);
        if (r.key.isNotEmpty) m[r.key] = r;
      }
    }
    gCustomRoles = m;
    roleVersion.value++;
  }, onError: (_) {});
}

Map<String, String> allRoleLabels() => {...kRoleLabels, for (final r in gCustomRoles.values) r.key: r.label};

Map<String, dynamic> roleFlags(String role) {
  final c = gCustomRoles[role];
  return {'approver': c?.approver ?? false, 'packAlerts': c?.packAlerts ?? false};
}

Map<String, String> defaultPerms(String role) {
  final custom = gCustomRoles[role];
  if (custom != null) return Map<String, String>.from(custom.perms);
  Map<String, String> p(String a, String pk, String pl, String h, String r) =>
      {'ariza': a, 'paketleme': pk, 'paletleme': pl, 'hat': h, 'uretim': h, 'tesis': kTesisDefault[role] ?? 'yok', 'teknik': kTechDefault[role] ?? 'yok', 'onay': kOnayDefault[role] ?? 'yok', 'surec': kSurecDefault[role] ?? 'yok', 'kolipalet': role == 'admin' ? 'yonet' : 'yok', 'sevk': const {'depo': 'gir', 'ihracat': 'gir', 'planlama': 'gor', 'vardiya': 'gor'}[role] ?? 'yok', 'malkabul': const {'depo': 'gir', 'kalite': 'gir', 'ihracat': 'gor', 'planlama': 'gor'}[role] ?? 'yok', 'lojistik': role == 'admin' ? 'yonet' : (const {'ihracat': 'gir', 'planlama': 'gir'}[role] ?? 'yok'), 'rapor': r};
  switch (role) {
    case 'admin':
      return p('yonet', 'yonet', 'yonet', 'yonet', 'yonet');
    case 'sef':
      return p('yonet', 'gor', 'yok', 'gor', 'gor');
    case 'teknisyen':
      return p('gir', 'yok', 'yok', 'gor', 'yok');
    case 'bildiren':
      return p('gir', 'yok', 'yok', 'yok', 'yok');
    case 'paketci':
      return p('gir', 'gir', 'gor', 'gir', 'yok');
    case 'vardiya':
      return p('gir', 'yonet', 'gor', 'yonet', 'gor');
    case 'kalite':
    case 'ihracat':
    case 'planlama':
    case 'izleyen':
      return p('gor', 'gor', 'gor', 'gor', 'gor');
    case 'depo':
      return p('gir', 'gor', 'gir', 'yok', 'yok');
  }
  return p('yok', 'yok', 'yok', 'yok', 'yok');
}

int permRank(String? p) {
  final i = kPermLevels.indexOf(p ?? 'yok');
  return i < 0 ? 0 : i;
}

const Map<String, String> kStatusLabels = {
  'acik': 'Açık',
  'basladi': 'Başlandı',
  'parca': 'Parça bekliyor',
  'destek': 'Teknik destek gelecek',
  'giderildi': 'Arıza giderildi',
};

const Map<String, String> kResultLabels = {
  'giderildi': 'Arıza giderildi',
  'parca': 'Parça bekliyor',
  'destek': 'Teknik destek gelecek',
};

final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
final FlutterLocalNotificationsPlugin notif = FlutterLocalNotificationsPlugin();
const MethodChannel keepAlive = MethodChannel('ariza/keepalive');

FirebaseFirestore get db => FirebaseFirestore.instance;
AppUser? currentUser;
String? pendingFaultId;

// ---------------------------------------------------------------------------
// Yardımcılar
// ---------------------------------------------------------------------------

String two(int n) => n.toString().padLeft(2, '0');

String fmtDT(DateTime? d) {
  if (d == null) return '-';
  final now = DateTime.now();
  final hm = '${two(d.hour)}:${two(d.minute)}';
  if (d.year == now.year && d.month == now.month && d.day == now.day) return hm;
  return '${two(d.day)}.${two(d.month)}.${d.year} $hm';
}

String fmtFull(DateTime? d) {
  if (d == null) return '';
  return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
}

String fmtMin(int m) => m >= 60 ? '${m ~/ 60} sa ${m % 60} dk' : '$m dk';

DateTime? tsToDate(dynamic v) => v is Timestamp ? v.toDate() : null;

// Mevcut kayıtları düzeltme ve silme yalnız admin'de (tüm paneller). Yeni giriş herkesin kendi yetkisiyle.
bool canFixRecords([AppUser? u]) => (u ?? currentUser)?.isAdmin ?? false;

Color statusBg(String s) {
  switch (s) {
    case 'acik':
      return const Color(0xFFFFF3BF);
    case 'basladi':
      return const Color(0xFFDBE8FF);
    case 'parca':
    case 'destek':
      return const Color(0xFFFFE3D0);
    case 'giderildi':
      return const Color(0xFFD3F9D8);
  }
  return const Color(0xFFE9ECEF);
}

Color statusFg(String s) {
  switch (s) {
    case 'acik':
      return const Color(0xFF6B4F00);
    case 'basladi':
      return const Color(0xFF1D4ED8);
    case 'parca':
    case 'destek':
      return const Color(0xFF9A3412);
    case 'giderildi':
      return const Color(0xFF1B6B2B);
  }
  return kMuted;
}

void toast(String msg) {
  final ctx = navKey.currentContext;
  if (ctx == null) return;
  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(msg)));
}

Map<String, dynamic> logEntry(String text) => {'t': Timestamp.now(), 't2': DateTime.now().millisecondsSinceEpoch, 'text': text};

// ---------------------------------------------------------------------------
// Modeller
// ---------------------------------------------------------------------------

class AppUser {
  final String uid;
  final String name;
  final String email;
  final String role;
  final bool alarm;
  final bool machineAlarm;
  final bool approverFlag;
  final bool packAlertsFlag;
  final List<String> lines;
  final Map<String, String> perms;
  final DateTime? lastSeen;
  final bool active;
  final String via;
  final bool faultClaim;  // arızayı kendi başına üstlenebilir / başlatabilir
  final bool faultReport; // arıza bildirebilir (varsayılan açık)
  final bool faultAssign; // teknisyenlere arıza atayabilir
  final bool owner;       // sistem sahibi (kurucu) — başka admin askıya alamaz/silemez

  AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.alarm,
    this.machineAlarm = false,
    this.approverFlag = false,
    this.packAlertsFlag = false,
    this.lines = const [],
    required this.perms,
    this.lastSeen,
    this.active = false,
    this.via = '',
    this.faultClaim = false,
    this.faultReport = true,
    this.faultAssign = false,
    this.owner = false,
  });

  // Son 10 dakika içinde uygulamayı/paneli kullanıyorsa çevrimiçi sayılır
  bool get isOnline => active && lastSeen != null && DateTime.now().difference(lastSeen!).inMinutes < 10;
  String get presenceText {
    if (isOnline) return 'Çevrimiçi${via.isEmpty ? '' : ' · $via'}';
    if (lastSeen == null) return 'Henüz görülmedi';
    return 'Son görülme: ${fmtDT(lastSeen)}${via.isEmpty ? '' : ' · $via'}';
  }

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? <String, dynamic>{};
    final role = (m['role'] ?? 'bekliyor').toString();
    final perms = Map<String, String>.from(defaultPerms(role));
    final raw = m['perms'];
    if (raw is Map) {
      raw.forEach((k, v) => perms[k.toString()] = v.toString());
    }
    if (role == 'admin') perms.updateAll((k, v) => 'yonet');
    return AppUser(
      uid: d.id,
      name: (m['name'] ?? '').toString(),
      email: (m['email'] ?? '').toString(),
      role: role,
      alarm: m['alarm'] == true,
      machineAlarm: m['machineAlarm'] == true,
      approverFlag: m['approver'] == true,
      packAlertsFlag: m['packAlerts'] == true,
      lines: (m['lines'] is List) ? (m['lines'] as List).map((e) => e.toString()).toList() : const <String>[],
      perms: perms,
      lastSeen: m['lastSeen'] is Timestamp ? (m['lastSeen'] as Timestamp).toDate() : null,
      active: m['active'] == true,
      via: (m['lastSeenVia'] ?? '').toString(),
      faultClaim: m['faultClaim'] == true,
      faultReport: m['faultReport'] != false,
      faultAssign: m['faultAssign'] == true,
      owner: m['owner'] == true,
    );
  }

  String perm(String module) => perms[module] ?? 'yok';
  bool can(String module, String level) => permRank(perm(module)) >= permRank(level);
  bool get isAdmin => role == 'admin';
  // Teknik hizmet yetkileri (kullanıcı bazında, admin verir)
  bool get canClaimFault => isAdmin || can('teknik', 'yonet') || faultClaim;
  bool get canAssignFault => isAdmin || can('teknik', 'yonet') || faultAssign;
  bool get canReportFault => isAdmin || faultReport;
  bool get getsAlarm => role == 'sef' || alarm;
  bool get getsPackAlerts =>
      role == 'kalite' || role == 'vardiya' || role == 'admin' || role == 'ihracat' || role == 'planlama' || packAlertsFlag || approverFlag || can('onay', 'gir');
  bool get canManage => role == 'sef' || role == 'admin' || can('ariza', 'yonet');
  String get roleLabel => allRoleLabels()[role] ?? role;
}

class Fault {
  final String id;
  final String code;
  final String machine;
  final String desc;
  final String reporterUid;
  final String reporterName;
  final DateTime? createdAt;
  final String status;
  final String? assigneeUid;
  final String? assigneeName;
  final DateTime? startedAt;
  final DateTime? firstStartedAt;
  final DateTime? endedAt;
  final int totalMinutes;
  final int photoCount;
  final List<Map<String, dynamic>> log;
  final List<Map<String, dynamic>> works;

  Fault({
    required this.id,
    required this.code,
    required this.machine,
    required this.desc,
    required this.reporterUid,
    required this.reporterName,
    required this.createdAt,
    required this.status,
    required this.assigneeUid,
    required this.assigneeName,
    required this.startedAt,
    required this.firstStartedAt,
    required this.endedAt,
    required this.totalMinutes,
    required this.photoCount,
    required this.log,
    required this.works,
  });

  static List<Map<String, dynamic>> _maps(dynamic v) {
    if (v is! List) return <Map<String, dynamic>>[];
    return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  factory Fault.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? <String, dynamic>{};
    final log = _maps(m['log']);
    log.sort((a, b) => ((a['t2'] as num?) ?? 0).compareTo((b['t2'] as num?) ?? 0));
    final works = _maps(m['works']);
    works.sort((a, b) => ((a['t2'] as num?) ?? 0).compareTo((b['t2'] as num?) ?? 0));
    final assignee = m['assigneeUid'];
    return Fault(
      id: d.id,
      code: (m['code'] ?? '').toString(),
      machine: (m['machine'] ?? '').toString(),
      desc: (m['desc'] ?? '').toString(),
      reporterUid: (m['reporterUid'] ?? '').toString(),
      reporterName: (m['reporterName'] ?? '').toString(),
      createdAt: tsToDate(m['createdAt']),
      status: (m['status'] ?? 'acik').toString(),
      assigneeUid: assignee == null ? null : assignee.toString(),
      assigneeName: m['assigneeName']?.toString(),
      startedAt: tsToDate(m['startedAt']),
      firstStartedAt: tsToDate(m['firstStartedAt']),
      endedAt: tsToDate(m['endedAt']),
      totalMinutes: ((m['totalMinutes'] as num?) ?? 0).toInt(),
      photoCount: ((m['photoCount'] as num?) ?? 0).toInt(),
      log: log,
      works: works,
    );
  }

  String get statusLabel {
    if (status == 'acik') return assigneeUid == null ? 'Açık · atanmadı' : 'Açık · atandı';
    return kStatusLabels[status] ?? status;
  }

  bool get isClosed => status == 'giderildi';
  bool get isWaiting => status == 'parca' || status == 'destek';
  String get assigneeLine => assigneeName == null ? 'Henüz atanmadı' : 'Teknisyen: $assigneeName';
  String get lastWork => works.isEmpty ? '' : (works.last['text'] ?? '').toString();
}

int statusOrder(Fault f) {
  if (f.status == 'acik' && f.assigneeUid == null) return 0;
  switch (f.status) {
    case 'basladi':
      return 1;
    case 'acik':
      return 2;
    case 'parca':
    case 'destek':
      return 3;
  }
  return 4;
}

// ---------------------------------------------------------------------------
// Bildirimler ve alarm
// ---------------------------------------------------------------------------

class Notifier {
  static const String alarmChannel = 'ariza_alarm_v1';
  static const String infoChannel = 'ariza_bilgi_v1';

  static Future<void> init() async {
    const settings = InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'));
    await notif.initialize(settings, onDidReceiveNotificationResponse: (NotificationResponse r) {
      final id = r.payload;
      if (id != null && id.isNotEmpty) {
        if (!id.startsWith('pack:') && !id.startsWith('mjob:') && !id.startsWith('qc:') && !id.startsWith('sr:')) cancel(id);
        openPayload(id);
      }
    });
    try {
      final launch = await notif.getNotificationAppLaunchDetails();
      if (launch != null && launch.didNotificationLaunchApp) {
        pendingFaultId = launch.notificationResponse?.payload;
      }
    } catch (_) {}
  }

  static Future<void> requestPermissions() async {
    final a = notif.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (a == null) return;
    try {
      await a.requestNotificationsPermission();
      await a.requestFullScreenIntentPermission();
    } catch (_) {}
  }

  static int idFor(String faultId) => faultId.hashCode & 0x7fffffff;

  static Future<void> alarm(Fault f) async {
    final details = AndroidNotificationDetails(
      alarmChannel,
      'Arıza alarmı',
      channelDescription: 'Yeni arıza bildirildiğinde susturulana kadar çalar',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      fullScreenIntent: true,
      playSound: true,
      sound: UriAndroidNotificationSound('content://settings/system/alarm_alert'),
      audioAttributesUsage: AudioAttributesUsage.alarm,
      enableVibration: true,
      additionalFlags: Int32List.fromList(<int>[4]), // FLAG_INSISTENT: susturulana kadar çalar
      ongoing: true,
      autoCancel: true,
      visibility: NotificationVisibility.public,
    );
    await notif.show(
      idFor(f.id),
      'YENİ ARIZA: ${f.machine}',
      '${f.desc} · ${f.reporterName}',
      NotificationDetails(android: details),
      payload: f.id,
    );
  }

  static Future<void> info(String faultId, String title, String body) async {
    const details = AndroidNotificationDetails(
      infoChannel,
      'Arıza bilgileri',
      channelDescription: 'Size atanan arızalar',
      importance: Importance.high,
      priority: Priority.high,
    );
    await notif.show(idFor(faultId) ^ 0x1000, title, body, const NotificationDetails(android: details), payload: faultId);
  }

  static Future<void> packAlert(String orderId, String title, String body) async {
    const details = AndroidNotificationDetails(
      'paket_uyari_v1',
      'Paketleme uyarıları',
      channelDescription: 'Ürün yok / kalite onayı bekleniyor duruşları',
      importance: Importance.max,
      priority: Priority.max,
      enableVibration: true,
    );
    await notif.show(DateTime.now().millisecondsSinceEpoch & 0x3fffffff, title, body,
        const NotificationDetails(android: details), payload: 'pack:$orderId');
  }

  // Paletleme kalite onayı / reddi
  static Future<void> palletInfo(String orderId, String title, String body) async {
    const details = AndroidNotificationDetails(
      'paket_uyari_v1',
      'Paketleme uyarıları',
      channelDescription: 'Ürün yok / kalite onayı bekleniyor duruşları',
      importance: Importance.max,
      priority: Priority.max,
      enableVibration: true,
    );
    await notif.show(DateTime.now().millisecondsSinceEpoch & 0x3fffffff, title, body,
        const NotificationDetails(android: details), payload: 'pal:$orderId');
  }

  // Mal kabul bilgisi (kalite kararı bekliyor / 2. görüş istendi)
  static Future<void> mkInfo(String id, String title, String body) async {
    const details = AndroidNotificationDetails(
      'paket_uyari_v1',
      'Paketleme uyarıları',
      channelDescription: 'Ürün yok / kalite onayı bekleniyor duruşları',
      importance: Importance.max,
      priority: Priority.max,
      enableVibration: true,
    );
    await notif.show(DateTime.now().millisecondsSinceEpoch & 0x3fffffff, title, body,
        const NotificationDetails(android: details), payload: 'mk:$id');
  }

  // Makine siparişine onay amaçlı görsel eklendi (Kalite / İhracat)
  static Future<void> jobPhoto(String jobId, String title, String body) async {
    const details = AndroidNotificationDetails(
      'paket_uyari_v1',
      'Paketleme uyarıları',
      channelDescription: 'Ürün yok / kalite onayı bekleniyor duruşları',
      importance: Importance.max,
      priority: Priority.max,
      enableVibration: true,
    );
    await notif.show(DateTime.now().millisecondsSinceEpoch & 0x3fffffff, title, body,
        const NotificationDetails(android: details), payload: 'mjob:$jobId');
  }

  static Future<void> machineAlert(String id, String title, String body, [String group = 'sargi']) async {
    final details = AndroidNotificationDetails(
      'makine_alarm_v1',
      'Makine duruş alarmı',
      channelDescription: 'Hat makinesi durduğunda susturulana kadar çalar',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      playSound: true,
      sound: UriAndroidNotificationSound('content://settings/system/alarm_alert'),
      audioAttributesUsage: AudioAttributesUsage.alarm,
      enableVibration: true,
      additionalFlags: Int32List.fromList(<int>[4]),
      autoCancel: true,
      visibility: NotificationVisibility.public,
    );
    await notif.show(id.hashCode & 0x3fffffff, title, body, NotificationDetails(android: details), payload: 'mach:$group|$id');
  }

  // Makine arızası bilgisi (atama, onay isteği)
  static Future<void> faultInfo(String id, String title, String body) async {
    const details = AndroidNotificationDetails(
      'makine_ariza_v1',
      'Makine arızaları',
      channelDescription: 'Size atanan arızalar ve onayınızı bekleyen arızalar',
      importance: Importance.max,
      priority: Priority.max,
      enableVibration: true,
    );
    await notif.show(id.hashCode & 0x3fffffff, title, body, const NotificationDetails(android: details), payload: 'mfault:$id');
  }

  // Süreç takibi: yeni talep, termin önerisi, talep sonuçlandı, sahipsiz talep (yönetici)
  static Future<void> srInfo(String procId, String title, String body) async {
    const details = AndroidNotificationDetails(
      'surec_v1',
      'Süreç takibi',
      channelDescription: 'Bölümünüze gelen talepler ve talep sonuçları',
      importance: Importance.max,
      priority: Priority.max,
      enableVibration: true,
    );
    await notif.show(DateTime.now().millisecondsSinceEpoch & 0x3fffffff, title, body, const NotificationDetails(android: details), payload: 'sr:$procId');
  }

  // Gıda güvenliği onayı (Kalite) ve Kalite'nin bilgi / görsel istekleri
  static Future<void> qcInfo(String faultId, String title, String body) async {
    const details = AndroidNotificationDetails(
      'makine_ariza_v1',
      'Makine arızaları',
      channelDescription: 'Size atanan arızalar ve onayınızı bekleyen arızalar',
      importance: Importance.max,
      priority: Priority.max,
      enableVibration: true,
    );
    await notif.show(DateTime.now().millisecondsSinceEpoch & 0x3fffffff, title, body, const NotificationDetails(android: details), payload: 'qc:$faultId');
  }

  static Future<void> cancel(String faultId) async {
    try {
      await notif.cancel(idFor(faultId));
    } catch (_) {}
  }
}

void openFault(String id) => openPayload(id);

void openPayload(String payload) {
  if (currentUser == null) {
    pendingFaultId = payload;
    return;
  }
  if (payload.startsWith('mfault:')) {
    final id = payload.substring(7);
    navKey.currentState?.push(MaterialPageRoute(builder: (_) => MFaultDetailPage(faultId: id)));
    return;
  }
  if (payload.startsWith('mach:')) {
    // mach:<grup>|<alarm id>  (eski bildirimlerde grup yok)
    final rest = payload.substring(5);
    final g = mGroupOf(rest.contains('|') ? rest.split('|').first : 'sargi');
    navKey.currentState?.push(MaterialPageRoute(
        builder: (_) => Scaffold(appBar: AppBar(title: Text(g.title)), body: MachineLive(group: g))));
    return;
  }
  if (payload.startsWith('sr:')) {
    final id = payload.substring(3);
    navKey.currentState?.push(MaterialPageRoute(builder: (_) => SurecProcPage(procId: id)));
    return;
  }
  if (payload.startsWith('qc:')) {
    final id = payload.substring(3);
    navKey.currentState?.push(MaterialPageRoute(builder: (_) => QcFaultPage(faultId: id)));
    return;
  }
  if (payload.startsWith('mjob:')) {
    final id = payload.substring(5);
    MachineOps.jobs.doc(id).get().then((d) {
      final m = d.data() ?? <String, dynamic>{};
      navKey.currentState?.push(MaterialPageRoute(
          builder: (_) => JobPhotosPage(jobId: id, orderNo: (m['orderNo'] ?? '').toString(), group: mGroupOf((m['group'] ?? '').toString()))));
    }).catchError((_) {});
    return;
  }
  if (payload.startsWith('pal:')) {
    final id = payload.substring(4);
    navKey.currentState?.push(MaterialPageRoute(builder: (_) => PalletDetailPage(orderId: id)));
    return;
  }
  if (payload.startsWith('mk:')) {
    final id = payload.substring(3);
    final me = currentUser;
    if (me != null) navKey.currentState?.push(MaterialPageRoute(builder: (_) => MalKabulDetail(me: me, id: id)));
    return;
  }
  if (payload.startsWith('pack:')) {
    final id = payload.substring(5);
    navKey.currentState?.push(MaterialPageRoute(builder: (_) => PackDetailPage(orderId: id)));
  } else {
    navKey.currentState?.push(MaterialPageRoute(builder: (_) => FaultDetailPage(faultId: payload)));
  }
}

List<Widget> commonActions(AppUser me) {
  return [
    if (!kIsWeb && ((kArizaPanel && me.getsAlarm) || me.getsPackAlerts || me.machineAlarm))
      IconButton(
        tooltip: 'Bildirimler için pil ayarı',
        icon: const Icon(Icons.battery_alert),
        onPressed: () => keepAlive.invokeMethod('batterySettings').catchError((_) => null),
      ),
    Builder(
      builder: (c) => IconButton(onPressed: () => changeOwnPasswordDialog(c), icon: const Icon(Icons.key), tooltip: 'Şifremi değiştir'),
    ),
    IconButton(onPressed: signOut, icon: const Icon(Icons.logout), tooltip: 'Çıkış'),
  ];
}

final Set<String> _alarmPagesOpen = <String>{};

void showAlarmPage(String id) {
  if (_alarmPagesOpen.contains(id)) return;
  _alarmPagesOpen.add(id);
  navKey.currentState?.push(MaterialPageRoute(builder: (_) => AlarmPage(faultId: id)));
}

class Watchers {
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _alarmSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _assignSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _packSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _machSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _fAssignSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _fApproveSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _fHelperSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _fMgrSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _qcCloseSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _qcReplySub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _qcAskSub;
  static StreamSubscription? _srCfgSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _srOpenSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _srDoneSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _palQaSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _palRejSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _mkNewSub;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _mkGorusSub;
  static Timer? _srTimer;
  static String _key = '';
  static final Set<String> _seen = <String>{};

  static Future<void> ensure(AppUser u) async {
    final key = '${u.uid}|${u.role}|${u.alarm}|${u.machineAlarm}|${u.approverFlag}|${u.packAlertsFlag}|${u.perm('teknik')}|${u.perm('hat')}|${u.perm('uretim')}|${u.perm('tesis')}|${u.perm('onay')}|${u.perm('surec')}|${u.perm('paletleme')}|${u.perm('malkabul')}|${u.lines.join(',')}';
    if (key == _key) return;
    await stop();
    _key = key;

    if (kArizaPanel && u.getsAlarm) {
      final since = Timestamp.fromDate(DateTime.now().subtract(const Duration(seconds: 10)));
      _alarmSub = db.collection('faults').where('createdAt', isGreaterThan: since).snapshots().listen((s) {
        for (final c in s.docChanges) {
          if (c.type != DocumentChangeType.added) continue;
          final f = Fault.fromDoc(c.doc);
          if (f.reporterUid == u.uid) continue;
          if (!_seen.add(f.id)) continue;
          Notifier.alarm(f);
          showAlarmPage(f.id);
        }
      }, onError: (_) {});
    }

    if (kArizaPanel && (u.role == 'teknisyen' || u.role == 'sef' || u.role == 'admin')) {
      bool first = true;
      final known = <String>{};
      _assignSub = db.collection('faults').where('assigneeUid', isEqualTo: u.uid).snapshots().listen((s) {
        for (final d in s.docs) {
          final f = Fault.fromDoc(d);
          if (!known.contains(f.id)) {
            known.add(f.id);
            if (!first && !f.isClosed) {
              Notifier.info(f.id, 'Size yeni arıza atandı', '${f.code} · ${f.machine}');
            }
          }
        }
        first = false;
      }, onError: (_) {});
    }

    if (u.getsPackAlerts) {
      final since = Timestamp.fromDate(DateTime.now().subtract(const Duration(seconds: 10)));
      _packSub = db.collection('packAlerts').where('createdAt', isGreaterThan: since).snapshots().listen((s) {
        for (final c in s.docChanges) {
          if (c.type != DocumentChangeType.added) continue;
          final m = c.doc.data() ?? <String, dynamic>{};
          if (!_seen.add('alert:${c.doc.id}')) continue;
          final type = (m['type'] ?? 'durus').toString();
          if (type == 'monay') {
            final targets = (m['targetRoles'] is List) ? (m['targetRoles'] as List).map((e) => e.toString()).toList() : <String>[];
            if (!canApprovePhoto(u, targets)) continue;
            Notifier.jobPhoto(
              (m['jobId'] ?? '').toString(),
              'Görsel onayı bekleniyor: ${m['machineName'] ?? ''}',
              'Sipariş ${m['orderNo'] ?? ''} · ${m['productCode'] ?? ''} · ${m['by'] ?? ''}',
            );
          } else if (type == 'onay') {
            final targets = (m['targetRoles'] is List) ? (m['targetRoles'] as List).map((e) => e.toString()).toList() : <String>[];
            if (!canApprovePhoto(u, targets)) continue;
            Notifier.packAlert(
              (m['orderId'] ?? '').toString(),
              'Görsel onayı bekleniyor',
              'Sipariş ${m['orderNo'] ?? ''} · ${m['productCode'] ?? ''} · ${m['by'] ?? ''}',
            );
          } else {
            if (!(u.role == 'kalite' || u.role == 'vardiya' || u.isAdmin || u.packAlertsFlag)) continue;
            Notifier.packAlert(
              (m['orderId'] ?? '').toString(),
              'Paketleme durdu: ${m['reasonLabel'] ?? ''}',
              'Sipariş ${m['orderNo'] ?? ''} · ${m['productCode'] ?? ''} · ${m['by'] ?? ''}',
            );
          }
        }
      }, onError: (_) {});
    }

    // Makine bildirimleri: teknik hizmet tüm arızaları alır; makine alarmı açık kişiler yalnız kendi hat/bölgelerini (admin hepsi)
    final techBoss = !u.isAdmin && u.can('teknik', 'yonet');
    final techSeesAll = u.isAdmin || techBoss || u.can('teknik', 'gir');
    if (u.machineAlarm || techSeesAll) {
      final since = Timestamp.fromDate(DateTime.now().subtract(const Duration(seconds: 10)));
      _machSub = db.collection('machineAlerts').where('createdAt', isGreaterThan: since).snapshots().listen((s) {
        for (final c in s.docChanges) {
          if (c.type != DocumentChangeType.added) continue;
          final m = c.doc.data() ?? <String, dynamic>{};
          final isFault = m['fault'] == true;
          final line = (m['line'] ?? '').toString();
          final lineOk = u.isAdmin || u.lines.isEmpty || u.lines.contains(line); // boş hat = hepsi
          final techSees = isFault && techSeesAll;      // teknik hizmet / admin: tüm arızalar
          final alarmSees = u.machineAlarm && lineOk;    // makine alarmı açık + kendi hattı (duruş + arıza)
          if (!techSees && !alarmSees) continue;
          if (!_seen.add('mach:${c.doc.id}')) continue;
          Notifier.machineAlert(
            c.doc.id,
            '${m['fault'] == true ? 'MAKİNE ARIZASI' : 'MAKİNE DURDU'}: ${m['machineName'] ?? ''}',
            '${m['label'] ?? ''}${(m['note'] ?? '').toString().isEmpty ? '' : ' · ${m['note']}'}${(m['line'] ?? '').toString().isEmpty ? '' : ' · ${m['line']}'} · ${m['by'] ?? ''}',
            mGroupOf((m['group'] ?? '').toString()).key,
          );
        }
      }, onError: (_) {});
    }

    // Teknisyene arıza atanınca
    if (u.can('teknik', 'gir') || u.isAdmin) {
      var first = true;
      _fAssignSub = MFaultOps.col.where('assigneeOpen', isEqualTo: u.uid).snapshots().listen((s) {
        if (!first) {
          for (final c in s.docChanges) {
            if (c.type != DocumentChangeType.added) continue;
            final f = MFault.fromDoc(c.doc);
            if (f.assignedBy == u.name) continue; // kendisi üstlendiyse bildirim gerekmez
            Notifier.faultInfo(f.id, 'Size arıza atandı: ${f.machineName}', '${f.desc} · ${f.reportedBy}');
          }
        }
        first = false;
      }, onError: (_) {});
    }
    // 2. teknisyen (yardımcı) olarak eklenince
    if (u.can('teknik', 'gir') || u.isAdmin) {
      var first = true;
      _fHelperSub = MFaultOps.col.where('assignee2Open', isEqualTo: u.uid).snapshots().listen((s) {
        if (!first) {
          for (final c in s.docChanges) {
            if (c.type != DocumentChangeType.added) continue;
            final f = MFault.fromDoc(c.doc);
            Notifier.faultInfo(f.id, '2. teknisyen olarak eklendiniz: ${f.machineName}', '${f.desc} · ${f.assigneeName}');
          }
        }
        first = false;
      }, onError: (_) {});
    }
    // Panel yöneticisine: Girer yetkilinin açtığı arıza / düzenleme onay bekliyor
    if (u.isAdmin || canMachineManage(u, kSargi) || canMachineManage(u, kUretim) || canMachineManage(u, kTesis)) {
      var first = true;
      try {
        final ms = await MachineOps.col.get();
        rememberMachineGroups(ms.docs.map((d) => LineMachine.fromDoc(d)));
      } catch (_) {}
      _fMgrSub = MFaultOps.col.where('mgrPending', isEqualTo: true).snapshots().listen((s) {
        if (!first) {
          for (final c in s.docChanges) {
            if (c.type != DocumentChangeType.added) continue;
            final f = MFault.fromDoc(c.doc);
            if (!canMgrApprove(u, f)) continue;
            if (f.status == 'yonay') {
              Notifier.faultInfo(f.id, 'Arıza onayınızı bekliyor: ${f.machineName}', '${f.desc} · ${f.reportedBy}');
            } else if (f.hasPendingEdit) {
              Notifier.faultInfo(f.id, 'Arıza düzenlemesi onay bekliyor: ${f.machineName}', '${f.pendingEdit!['desc'] ?? ''} · ${f.pendingEdit!['by'] ?? ''}');
            }
          }
        }
        first = false;
      }, onError: (_) {});
    }
    // Arızayı açana: teknisyen bitirdi, onay bekleniyor
    {
      var first = true;
      _fApproveSub = MFaultOps.col.where('awaitApproval', isEqualTo: u.uid).snapshots().listen((s) {
        if (!first) {
          for (final c in s.docChanges) {
            if (c.type != DocumentChangeType.added) continue;
            final f = MFault.fromDoc(c.doc);
            Notifier.faultInfo(f.id, 'Arıza giderildi, onayınız bekleniyor: ${f.machineName}', '${f.doneNote} · ${f.assigneeName}');
          }
        }
        first = false;
      }, onError: (_) {});
    }

    // Gıda güvenliği (Kalite): arıza kapandı → onay bekleniyor; istenen bilgiye cevap geldi
    if (canQc(u)) {
      final since = Timestamp.fromDate(DateTime.now().subtract(const Duration(seconds: 10)));
      _qcCloseSub = MFaultOps.col.where('approvedAt', isGreaterThan: since).snapshots().listen((s) {
        for (final c in s.docChanges) {
          if (c.type != DocumentChangeType.added) continue;
          final f = MFault.fromDoc(c.doc);
          if (f.status != 'kapandi' || f.qcDone || !_seen.add('qc:${f.id}')) continue;
          Notifier.qcInfo(f.id, 'Arıza kapandı, gıda güvenliği onayı bekleniyor: ${f.machineName}', '${f.desc} · ${f.doneNote}');
        }
      }, onError: (_) {});
      _qcReplySub = MFaultOps.col.where('qcReplyAt', isGreaterThan: since).snapshots().listen((s) {
        for (final c in s.docChanges) {
          if (c.type == DocumentChangeType.removed) continue;
          final m = c.doc.data() ?? <String, dynamic>{};
          final at = tsToDate(m['qcReplyAt']);
          if (at == null || !_seen.add('qcr:${c.doc.id}:${at.millisecondsSinceEpoch}')) continue;
          Notifier.qcInfo(c.doc.id, 'Gıda güvenliği sorusuna cevap geldi: ${m['machineName'] ?? ''}', '${m['qcReplyBy'] ?? ''}');
        }
      }, onError: (_) {});
    }
    // Teknik hizmet / operatör: Kalite sizden bilgi / görsel istiyor
    {
      var first = true;
      _qcAskSub = MFaultOps.col.where('qcAskOpen', arrayContains: u.uid).snapshots().listen((s) {
        if (!first) {
          for (final c in s.docChanges) {
            if (c.type != DocumentChangeType.added) continue;
            final m = c.doc.data() ?? <String, dynamic>{};
            Notifier.qcInfo(c.doc.id, 'Kalite sizden bilgi / görsel istiyor: ${m['machineName'] ?? ''}', '${m['qcAskNote'] ?? ''} · ${m['qcAskBy'] ?? ''}');
          }
        }
        first = false;
      }, onError: (_) {});
    }

    // Süreç takibi: bölümüme yeni talep, bölümümün talebine termin önerisi / sonuç, sahipsiz talep (bölüm yöneticisine)
    if (u.can('surec', 'gor')) {
      _srCfgSub = SurecOps.cfgStream().listen((_) {}, onError: (_) {});
      final since = Timestamp.fromDate(DateTime.now().subtract(const Duration(seconds: 10)));
      Map<String, SrTask> prev = {};
      var first = true;
      _srOpenSub = SurecOps.tasks.where('status', whereIn: kSrOpen).snapshots().listen((s) {
        final my = SurecOps.myDepts(u);
        final now = {for (final d in s.docs) d.id: SrTask.fromDoc(d)};
        if (!first) {
          for (final t in now.values) {
            final o = prev[t.id];
            if (o == null && t.status == 'bekliyor' && my.contains(t.toDept) && t.createdByUid != u.uid && _seen.add('srn:${t.id}')) {
              Notifier.srInfo(t.procId, 'Yeni talep · ${SurecOps.dn(t.toDept)}: ${t.title}',
                  '${t.procNo} · ${SurecOps.dn(t.fromDept)} · ${t.createdBy}${t.termin == null ? '' : ' · termin ${fmtDay(t.termin!)}'}');
            }
            if (o != null && t.terminProp != null && o.terminProp == null && my.contains(t.fromDept)) {
              Notifier.srInfo(t.procId, 'Yeni termin önerildi: ${t.title}', '${SurecOps.dn(t.toDept)} · ${t.terminProp!['by'] ?? ''}');
            }
          }
        }
        prev = now;
        first = false;
      }, onError: (_) {});
      _srDoneSub = SurecOps.tasks.where('doneAt', isGreaterThan: since).snapshots().listen((s) {
        final my = SurecOps.myDepts(u);
        for (final c in s.docChanges) {
          if (c.type == DocumentChangeType.removed) continue;
          final t = SrTask.fromDoc(c.doc);
          if (t.open || !my.contains(t.fromDept) || t.ownerUid == u.uid || !_seen.add('srd:${t.id}')) continue;
          Notifier.srInfo(t.procId, 'Talep sonuçlandı: ${t.title}', '${t.procNo} · ${SurecOps.dn(t.toDept)} · ${kSrSt[t.status] ?? t.status}');
        }
      }, onError: (_) {});
      // sahipsiz talep belirlenen saati geçince bölüm yöneticisine (5 dakikada bir kontrol)
      _srTimer = Timer.periodic(const Duration(minutes: 5), (_) {
        for (final t in prev.values) {
          if (SurecOps.unownedLong(t) && SurecOps.isMgr(u, t.toDept) && _seen.add('sre:${t.id}')) {
            Notifier.srInfo(t.procId, 'Sahipsiz talep · ${SurecOps.dn(t.toDept)}: ${t.title}', '${t.procNo} · ${srDur(t.dur.unowned)} kimse üstlenmedi');
          }
        }
      });
    }

    // Paletleme kalite onayı: Kalite rolüne "onay bekliyor"
    if (u.isAdmin || u.role == 'kalite') {
      final since = Timestamp.fromDate(DateTime.now().subtract(const Duration(seconds: 10)));
      _palQaSub = db.collection('palletOrders').where('qaReqAt', isGreaterThan: since).snapshots().listen((s) {
        for (final c in s.docChanges) {
          if (c.type != DocumentChangeType.added) continue;
          final m = c.doc.data() ?? <String, dynamic>{};
          if ((m['qa'] ?? '') != 'bekliyor' || (m['qaReqBy'] ?? '') == u.name) continue;
          if (!_seen.add('plqa:${c.doc.id}:${(m['qaReqAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0}')) continue;
          Notifier.palletInfo(c.doc.id, 'Paletleme kalite onayı bekliyor: ${m['orderNo'] ?? ''}', '${m['customer'] ?? ''} · ${m['qaReqBy'] ?? ''}');
        }
      }, onError: (_) {});
    }
    // Paletleme reddi: paletleme ekibine (açık siparişe döndü)
    if (u.can('paletleme', 'gir')) {
      final since = Timestamp.fromDate(DateTime.now().subtract(const Duration(seconds: 10)));
      _palRejSub = db.collection('palletOrders').where('qaRejectAt', isGreaterThan: since).snapshots().listen((s) {
        for (final c in s.docChanges) {
          if (c.type != DocumentChangeType.added) continue;
          final m = c.doc.data() ?? <String, dynamic>{};
          if ((m['qaRejectBy'] ?? '') == u.name) continue;
          if (!_seen.add('plrej:${c.doc.id}:${(m['qaRejectAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0}')) continue;
          Notifier.palletInfo(c.doc.id, 'Paletleme kalite reddetti: ${m['orderNo'] ?? ''}', '${m['qaRejectNote'] ?? ''} · ${m['qaRejectBy'] ?? ''}');
        }
      }, onError: (_) {});
    }

    // Mal kabul: yeni kayıt girilince kaliteye "karar bekliyor"
    if (u.isAdmin || u.role == 'kalite' || u.can('malkabul', 'yonet')) {
      final since = Timestamp.fromDate(DateTime.now().subtract(const Duration(seconds: 10)));
      _mkNewSub = db.collection('malKabul').where('createdAt', isGreaterThan: since).snapshots().listen((s) {
        for (final c in s.docChanges) {
          if (c.type != DocumentChangeType.added) continue;
          final m = c.doc.data() ?? <String, dynamic>{};
          if ((m['onay'] ?? 'bekliyor') != 'bekliyor' || (m['createdByUid'] ?? '') == u.uid) continue;
          if (!_seen.add('mk:${c.doc.id}')) continue;
          Notifier.mkInfo(c.doc.id, 'Mal kabul · kalite kararı bekliyor: ${m['firma'] ?? ''}', '${m['urun'] ?? ''} · ${m['createdBy'] ?? ''}');
        }
      }, onError: (_) {});
    }
    // Mal kabul: 2. görüş istendiğinde ilgili bölümdeki kişiye
    if (u.isAdmin || u.can('malkabul', 'gor')) {
      final since = Timestamp.fromDate(DateTime.now().subtract(const Duration(seconds: 10)));
      _mkGorusSub = db.collection('malKabul').where('gorusReqAt', isGreaterThan: since).snapshots().listen((s) {
        for (final c in s.docChanges) {
          if (c.type != DocumentChangeType.added) continue;
          final m = c.doc.data() ?? <String, dynamic>{};
          if ((m['gorusDurum'] ?? '') != 'bekliyor') continue;
          final kime = '${m['gorusKime'] ?? ''}';
          final tgt = u.isAdmin || u.can('malkabul', 'yonet') || (kime == 'İhracat' && u.role == 'ihracat') || (kime == 'Satınalma' && (u.role == 'satinalma' || u.role == 'planlama'));
          if (!tgt) continue;
          if (!_seen.add('mkg:${c.doc.id}:${(m['gorusReqAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0}')) continue;
          Notifier.mkInfo(c.doc.id, 'Mal kabul · 2. görüş istendi ($kime): ${m['firma'] ?? ''}', '${m['urun'] ?? ''} · ${m['gorusReqBy'] ?? ''}');
        }
      }, onError: (_) {});
    }

    if (kIsWeb) return; // web sürümünde arka plan servisi yok
    try {
      final machineUser = u.can('hat', 'gir') || u.can('uretim', 'gir') || u.can('tesis', 'gir') || u.can('teknik', 'gir') || u.can('surec', 'gir') || u.can('paletleme', 'gir');
      if (!u.machineAlarm && !u.getsPackAlerts && !machineUser && !(kArizaPanel && u.getsAlarm)) {
        await keepAlive.invokeMethod('stop');
      } else {
        await keepAlive.invokeMethod('start');
      }
    } catch (_) {}
  }

  static Future<void> stop() async {
    await _alarmSub?.cancel();
    await _assignSub?.cancel();
    await _packSub?.cancel();
    await _machSub?.cancel();
    await _fAssignSub?.cancel();
    await _fApproveSub?.cancel();
    await _fHelperSub?.cancel();
    await _fMgrSub?.cancel();
    await _qcCloseSub?.cancel();
    await _qcReplySub?.cancel();
    await _qcAskSub?.cancel();
    await _srCfgSub?.cancel();
    await _srOpenSub?.cancel();
    await _srDoneSub?.cancel();
    await _mkNewSub?.cancel();
    await _mkGorusSub?.cancel();
    await _palQaSub?.cancel();
    await _palRejSub?.cancel();
    _srTimer?.cancel();
    _srCfgSub = null;
    _srOpenSub = null;
    _srDoneSub = null;
    _palQaSub = null;
    _palRejSub = null;
    _srTimer = null;
    _qcCloseSub = null;
    _qcReplySub = null;
    _qcAskSub = null;
    _fHelperSub = null;
    _fMgrSub = null;
    _fAssignSub = null;
    _fApproveSub = null;
    _packSub = null;
    _machSub = null;
    _alarmSub = null;
    _assignSub = null;
    _key = '';
  }
}

// ---------------------------------------------------------------------------
// Uygulama
// ---------------------------------------------------------------------------

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: kFirebaseOptions);
  } catch (_) {}
  try {
    await Notifier.init();
  } catch (_) {}
  runApp(const ArizaApp());
}

class ArizaApp extends StatelessWidget {
  const ArizaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navKey,
      title: 'Bind Takip',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kOrange, primary: kOrange),
        scaffoldBackgroundColor: kBg,
        appBarTheme: const AppBarTheme(backgroundColor: kDark, foregroundColor: Colors.white),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const LoadingPage();
        final user = snap.data;
        if (user == null) return const LoginPage();
        return UserGate(key: ValueKey(user.uid), user: user);
      },
    );
  }
}

class LoadingPage extends StatelessWidget {
  const LoadingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

Map<String, dynamic> newUserData(String email, String name) {
  final e = email.trim().toLowerCase();
  final isAdmin = e == kAdminEmail;
  return {
    'name': name.trim().isEmpty ? e.split('@').first : name.trim(),
    'email': e,
    'role': isAdmin ? 'admin' : 'bekliyor',
    'alarm': isAdmin,
    'perms': defaultPerms(isAdmin ? 'admin' : 'bekliyor'),
    'createdAt': FieldValue.serverTimestamp(),
  };
}

// ---------------------------------------------------------------------------
// Giriş / kayıt
// ---------------------------------------------------------------------------

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _name = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _error;

  String _msg(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'E-posta adresi geçersiz.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'E-posta ya da şifre hatalı.';
      case 'email-already-in-use':
        return 'Bu e-posta ile zaten bir hesap var. Giriş yapın.';
      case 'weak-password':
        return 'Şifre en az 6 karakter olmalı.';
      case 'network-request-failed':
        return 'İnternet bağlantısı yok.';
    }
    return 'Hata: ${e.message ?? e.code}';
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final email = _email.text.trim();
      final pass = _pass.text;
      if (_register) {
        if (_name.text.trim().isEmpty) {
          setState(() => _error = 'Lütfen adınızı yazın.');
          return;
        }
        final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email, password: pass);
        await cred.user?.updateDisplayName(_name.text.trim());
        await db.collection('users').doc(cred.user!.uid).set(newUserData(email, _name.text));
      } else {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: pass);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = _msg(e));
    } catch (e) {
      if (mounted) setState(() => _error = 'Hata: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 40),
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: kOrange, borderRadius: BorderRadius.circular(18)),
                child: const Icon(Icons.notifications_active, color: Colors.white, size: 40),
              ),
            ),
            const SizedBox(height: 16),
            const Center(child: Text('Bind Takip', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700))),
            const SizedBox(height: 32),
            if (_register) ...[
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'Adınız Soyadınız')),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'E-posta'),
            ),
            const SizedBox(height: 12),
            TextField(controller: _pass, obscureText: true, decoration: const InputDecoration(labelText: 'Şifre')),
            const SizedBox(height: 16),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, style: const TextStyle(color: Color(0xFFC92A2A))),
              ),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? 'Lütfen bekleyin…' : (_register ? 'Hesap oluştur' : 'Giriş yap')),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _busy ? null : () => setState(() => _register = !_register),
              child: Text(_register ? 'Hesabım var, giriş yap' : 'Hesabım yok, yeni hesap oluştur'),
            ),
          ],
        ),
      ),
    );
  }
}

class UserGate extends StatefulWidget {
  final User user;
  const UserGate({super.key, required this.user});

  @override
  State<UserGate> createState() => _UserGateState();
}

class _UserGateState extends State<UserGate> {
  bool _creating = false;

  Future<void> _ensureDoc() async {
    if (_creating) return;
    _creating = true;
    await Future<void>.delayed(const Duration(seconds: 2));
    final ref = db.collection('users').doc(widget.user.uid);
    try {
      final snap = await ref.get();
      if (!snap.exists) {
        await ref.set(newUserData(widget.user.email ?? '', widget.user.displayName ?? ''));
      }
    } catch (_) {
      // Admin hesabı kalıcı sildiyse profil yeniden açılamaz: oturumu kapat
      toast('Hesabınız silinmiş. Yöneticinizle görüşün.');
      await signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db.collection('users').doc(widget.user.uid).snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return SimpleMessagePage(
            title: 'Bağlantı hatası',
            text: 'Veritabanına erişilemedi. Firestore kurallarının yayınlandığından emin olun.\n\n${snap.error}',
          );
        }
        if (!snap.hasData) return const LoadingPage();
        final doc = snap.data!;
        if (!doc.exists) {
          _ensureDoc();
          return const LoadingPage();
        }
        final me = AppUser.fromDoc(doc);
        if (me.role == 'bekliyor') {
          currentUser = null;
          return SimpleMessagePage(
            title: 'Hesabınız onay bekliyor',
            text: 'Merhaba ${me.name}. Admin hesabınıza bir rol verdiğinde uygulama otomatik açılacak.',
          );
        }
        return HomePage(me: me);
      },
    );
  }
}

// Çevrimiçi durumu: uygulama ekrandayken 5 dakikada bir "buradayım" yazar
class Presence with WidgetsBindingObserver {
  static final Presence I = Presence._();
  Presence._();
  Timer? _timer;
  String? _uid;
  bool _observing = false;

  void start(String uid) {
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    if (_uid == uid && _timer != null) return;
    _uid = uid;
    _beat(true);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => _beat(true));
  }

  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    await _beat(false);
    _uid = null;
  }

  Future<void> _beat(bool active) async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await db.collection('users').doc(uid).update({'lastSeen': FieldValue.serverTimestamp(), 'active': active, 'lastSeenVia': kIsWeb ? 'Web uygulama' : 'Telefon'});
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final uid = _uid;
    if (uid == null) return;
    if (state == AppLifecycleState.resumed) {
      if (_timer == null) {
        _beat(true);
        _timer = Timer.periodic(const Duration(minutes: 5), (_) => _beat(true));
      }
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
      _timer = null;
      _beat(false);
    }
  }
}

// ---------------------------------------------------------------------------
// Fotoğraflar: yeni kayıtlar Cloud Storage'da (url + path), eski kayıtlar Firestore'da (base64 data)
// ---------------------------------------------------------------------------

Future<Map<String, String>> uploadPhoto(String folder, Uint8List bytes) async {
  final path = 'photos/$folder/${DateTime.now().millisecondsSinceEpoch}_${math.Random().nextInt(1 << 30)}.jpg';
  final ref = FirebaseStorage.instance.ref(path);
  await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
  final url = await ref.getDownloadURL();
  return {'url': url, 'path': path};
}

// Storage açıksa oraya yükler; açık değilse (ücretsiz plan) eskisi gibi veritabanına kaydeder
Future<Map<String, dynamic>> photoFields(String folder, Uint8List bytes) async {
  try {
    final up = await uploadPhoto(folder, bytes).timeout(const Duration(seconds: 25));
    return {'url': up['url'], 'path': up['path']};
  } catch (_) {
    return {'data': base64Encode(bytes)};
  }
}

Future<void> deleteStoredPhoto(dynamic path) async {
  final p = (path ?? '').toString();
  if (p.isEmpty) return;
  try {
    await FirebaseStorage.instance.ref(p).delete();
  } catch (_) {}
}

Widget storedImage(String url, String data, {double? width, double? height, BoxFit fit = BoxFit.cover}) {
  Widget empty() => Container(
        width: width,
        height: height,
        color: const Color(0xFFE9ECEF),
        child: const Icon(Icons.broken_image_outlined, color: kMuted),
      );
  if (url.isNotEmpty) {
    return Image.network(
      url,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => empty(),
      loadingBuilder: (c, child, p) => p == null
          ? child
          : SizedBox(width: width, height: height, child: const Center(child: CircularProgressIndicator(strokeWidth: 2))),
    );
  }
  try {
    return Image.memory(base64Decode(data), width: width, height: height, fit: fit);
  } catch (_) {
    return empty();
  }
}

/// Excel vb. dosyayı paylaşır. Telefonda paylaş menüsü açılır; web sürümünde
/// (iPhone Safari) paylaş menüsü açılabiliyorsa açılır, açılamazsa dosya indirilir.
Future<void> shareBytes(List<int> bytes, String name, String text) async {
  if (kIsWeb) {
    final data = Uint8List.fromList(bytes);
    await Share.shareXFiles(
      [XFile.fromData(data, name: name, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
      text: text,
      fileNameOverrides: [name],
    );
    return;
  }
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  await Share.shareXFiles([XFile(file.path)], text: text);
}

void openStoredImage(BuildContext context, String url, String data) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black),
      body: Center(child: InteractiveViewer(child: storedImage(url, data, fit: BoxFit.contain))),
    ),
  ));
}

Future<void> signOut() async {
  await Presence.I.stop();
  await Watchers.stop();
  if (!kIsWeb) {
    try {
      await keepAlive.invokeMethod('stop');
    } catch (_) {}
  }
  currentUser = null;
  await FirebaseAuth.instance.signOut();
}

class SimpleMessagePage extends StatelessWidget {
  final String title;
  final String text;
  const SimpleMessagePage({super.key, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bind Takip'), actions: [
        IconButton(onPressed: signOut, icon: const Icon(Icons.logout), tooltip: 'Çıkış'),
      ]),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.hourglass_top, size: 56, color: kMuted),
            const SizedBox(height: 16),
            Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: kMuted)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Ana sayfa
// ---------------------------------------------------------------------------

class HomePage extends StatefulWidget {
  final AppUser me;
  const HomePage({super.key, required this.me});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _askedPermissions = false;
  // Koli / palet: yetkisi olmayan kişiyle kayıt paylaşılmışsa bölüm menüde açılır
  bool _kpShared = false;
  String _kpKey = '';
  StreamSubscription? _kpSub;

  void _kpWatch() {
    final me = widget.me;
    final key = me.can('kolipalet', 'gir') ? '' : me.uid;
    if (key == _kpKey) return;
    _kpKey = key;
    _kpSub?.cancel();
    _kpSub = null;
    _kpShared = false;
    if (key.isEmpty) return;
    _kpSub = db.collection('koliPalet').where('vis.$key', isEqualTo: true).limit(1).snapshots().listen((s) {
      if (s.size > 0 != _kpShared && mounted) setState(() => _kpShared = s.size > 0);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _kpSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _setup();
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _setup();
  }

  void _setup() {
    currentUser = widget.me;
    _kpWatch();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!_askedPermissions) {
        _askedPermissions = true;
        await Notifier.requestPermissions();
        if (widget.me.role == 'admin') await ensureMachines();
      }
      ensureRoleListener();
      await Watchers.ensure(widget.me);
      Presence.I.start(widget.me.uid);
      final p = pendingFaultId;
      if (p != null) {
        pendingFaultId = null;
        openPayload(p);
      }
    });
  }

  // Ana menü: bölümler gruplu kutular; tek bölüm yetkisi olan doğrudan o bölümü görür
  List<String> _modules(AppUser me) {
    final out = <String>[];
    void add(String k, bool ok) {
      if (ok) out.add(k);
    }

    add('hat', me.can('hat', 'gor'));
    add('uretim', me.can('uretim', 'gor'));
    add('tesis', me.can('tesis', 'gor'));
    add('teknik', !me.isAdmin && me.can('teknik', 'gor'));
    add('paketleme', me.can('paketleme', 'gor'));
    add('paletleme', me.can('paletleme', 'gor'));
    add('kolipalet', me.can('kolipalet', 'gor') || _kpShared);
    add('sevk', me.can('sevk', 'gor'));
    add('malkabul', me.can('malkabul', 'gor'));
    add('lojistik', me.can('lojistik', 'gor'));
    add('onay', me.can('onay', 'gor'));
    add('surec', me.can('surec', 'gor'));
    add('oyun', true);
    add('ariza', kArizaPanel && me.can('ariza', 'gor'));
    add('yonetim', me.isAdmin && !kArizaPanel);
    return out;
  }

  Widget moduleWidget(BuildContext context, AppUser me, String m) {
    switch (m) {
      case 'paketleme':
        return PackHome(me: me);
      case 'paletleme':
        return PalletHome(me: me);
      case 'hat':
        return MachineHome(key: const ValueKey('mh-sargi'), me: me, group: kSargi);
      case 'uretim':
        return MachineHome(key: const ValueKey('mh-uretim'), me: me, group: kUretim);
      case 'tesis':
        return MachineHome(key: const ValueKey('mh-tesis'), me: me, group: kTesis);
      case 'yonetim':
        return _adminScaffold(context, me, null);
      case 'teknik':
        return TechHome(me: me);
      case 'onay':
        return ApprovalsHome(me: me);
      case 'surec':
        return SurecHome(me: me);
      case 'kolipalet':
        return KoliPaletPage(me: me);
      case 'sevk':
        return ShipmentsHome(me: me);
      case 'malkabul':
        return MalKabulHome(me: me);
      case 'lojistik':
        return LojistikHome(me: me);
      case 'oyun':
        return GamePage(me: me);
    }
    return _arizaScaffold(context, me, null);
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final modules = _modules(me);
    if (modules.isEmpty) {
      return const SimpleMessagePage(
        title: 'Panel yetkiniz yok',
        text: 'Admin size bir panel yetkisi verdiğinde ekranlar açılacak.',
      );
    }
    if (modules.length == 1) return moduleWidget(context, me, modules.first);
    return AppMenuPage(me: me, modules: modules, open: (m) => Navigator.of(context).push(MaterialPageRoute(builder: (c) => moduleWidget(c, me, m))));
  }

  // Admin: kullanıcılar ve roller (arıza paneli kaldırıldığı için ayrı sekme)
  Widget _adminScaffold(BuildContext context, AppUser me, Widget? nav) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Bind · Yönetim', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            Text('${me.name} · ${me.roleLabel}', style: const TextStyle(fontSize: 12, color: Color(0xFFADB5BD))),
          ],
        ),
        actions: [...commonActions(me)],
      ),
      bottomNavigationBar: nav,
      body: const UsersView(),
    );
  }

  Widget _arizaScaffold(BuildContext context, AppUser me, Widget? nav) {
    final List<Tab> tabs;
    final List<Widget> views;
    final String mode = me.isAdmin
        ? 'admin'
        : (me.role == 'teknisyen'
            ? 'teknisyen'
            : (me.can('ariza', 'yonet') ? 'sef' : (me.can('ariza', 'gir') ? 'bildiren' : 'izle')));
    switch (mode) {
      case 'izle':
        tabs = const [Tab(text: 'Açık'), Tab(text: 'Arşiv')];
        views = [
          FaultList(filter: (f) => !f.isClosed, sortOpen: true, empty: 'Açık arıza yok.'),
          FaultList(filter: (f) => f.isClosed, empty: 'Arşiv boş.', hist: true),
        ];
        break;
      case 'sef':
        tabs = const [Tab(text: 'Açık'), Tab(text: 'Arşiv')];
        views = [
          FaultList(filter: (f) => !f.isClosed, sortOpen: true, empty: 'Açık arıza yok.'),
          FaultList(filter: (f) => f.isClosed, empty: 'Arşiv boş.', hist: true),
        ];
        break;
      case 'admin':
        tabs = const [Tab(text: 'Özet'), Tab(text: 'Arızalar'), Tab(text: 'Kullanıcılar'), Tab(text: 'Makineler')];
        views = [
          const SummaryView(),
          FaultList(filter: (f) => true, sortOpen: true, empty: 'Henüz arıza yok.', hist: true),
          const UsersView(),
          const MachinesView(),
        ];
        break;
      case 'teknisyen':
        tabs = const [Tab(text: 'İşlerim'), Tab(text: 'Giderdiklerim')];
        views = [
          FaultList(filter: (f) => f.assigneeUid == me.uid && !f.isClosed, sortOpen: true, empty: 'Size atanmış açık arıza yok.'),
          FaultList(filter: (f) => f.assigneeUid == me.uid && f.isClosed, empty: 'Henüz giderilen arıza yok.', hist: true),
        ];
        break;
      default:
        tabs = const [Tab(text: 'Bildirdiklerim')];
        views = [
          FaultList(filter: (f) => f.reporterUid == me.uid, empty: 'Henüz arıza bildirmediniz.', hist: true),
        ];
    }

    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Bind · Arıza', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              Text('${me.name} · ${me.roleLabel}', style: const TextStyle(fontSize: 12, color: Color(0xFFADB5BD))),
            ],
          ),
          actions: [
            ...commonActions(me),
          ],
          bottom: tabs.length > 1
              ? TabBar(
                  tabs: tabs,
                  isScrollable: tabs.length > 3,
                  labelColor: Colors.white,
                  unselectedLabelColor: const Color(0xFFADB5BD),
                  indicatorColor: kOrange,
                )
              : null,
        ),
        floatingActionButton: me.can('ariza', 'gir')
            ? FloatingActionButton.extended(
                backgroundColor: kOrange,
                foregroundColor: Colors.white,
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => NewFaultPage(me: me))),
                icon: const Icon(Icons.add),
                label: const Text('Arıza Bildir'),
              )
            : null,
        bottomNavigationBar: nav,
        body: TabBarView(children: views),
      ),
    );
  }
}

Stream<List<Fault>> faultsStream() {
  final active = db
      .collection('faults')
      .where('status', whereIn: ['acik', 'basladi', 'parca', 'destek'])
      .snapshots()
      .map((s) => s.docs.map((d) => Fault.fromDoc(d)).toList());
  final closed = db
      .collection('faults')
      .where('endedAt', isGreaterThanOrEqualTo: histFrom())
      .snapshots()
      .map((s) => s.docs.map((d) => Fault.fromDoc(d)).where((f) => f.isClosed).toList());
  return mergeLists<Fault>([active, closed], (f) => f.id).map((l) {
    l.sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
    return l;
  });
}

class FaultList extends StatefulWidget {
  final bool Function(Fault) filter;
  final bool sortOpen;
  final String empty;
  final bool hist;
  const FaultList({super.key, required this.filter, required this.empty, this.sortOpen = false, this.hist = false});

  @override
  State<FaultList> createState() => _FaultListState();
}

class _FaultListState extends State<FaultList> {
  Stream<List<Fault>>? _s;
  int _sd = -1;
  final List<Fault> _extra = [];

  Stream<List<Fault>> get _stream {
    if (_s == null || _sd != gHistDays.value) {
      _sd = gHistDays.value;
      _s = faultsStream();
    }
    return _s!;
  }

  Future<void> _find() async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Tüm geçmişte ara'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Arıza numarası (ör. A-0012)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Ara')),
        ],
      ),
    );
    if (v == null || v.trim().isEmpty) return;
    try {
      final r = await findInHistory('faults', 'code', v);
      setState(() {
        _extra.removeWhere((x) => r.any((d) => d.id == x.id));
        _extra.addAll(r.map((d) => Fault.fromDoc(d)));
      });
      toast(r.isEmpty ? 'Bu numarayla arıza bulunamadı.' : '${r.length} kayıt bulundu');
    } catch (e) {
      toast('Arama yapılamadı: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(valueListenable: gHistDays, builder: (context, _, __) => _build(context));
  }

  Widget _build(BuildContext context) {
    final filter = widget.filter;
    final sortOpen = widget.sortOpen;
    final empty = widget.empty;
    return StreamBuilder<List<Fault>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Hata: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final ids = snap.data!.map((f) => f.id).toSet();
        final list = [...snap.data!, ..._extra.where((x) => !ids.contains(x.id))].where(filter).toList();
        if (sortOpen) {
          list.sort((a, b) {
            final o = statusOrder(a).compareTo(statusOrder(b));
            if (o != 0) return o;
            return (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now());
          });
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            if (widget.hist) HistBar(onFind: _find),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Center(child: Text(empty, style: const TextStyle(color: kMuted, fontSize: 15))),
              ),
            for (final f in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: FaultCard(f: f)),
          ],
        );
      },
    );
  }
}

class StatusChip extends StatelessWidget {
  final Fault f;
  const StatusChip({super.key, required this.f});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: statusBg(f.status), borderRadius: BorderRadius.circular(999)),
      child: Text(f.statusLabel, style: TextStyle(color: statusFg(f.status), fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class FaultCard extends StatelessWidget {
  final Fault f;
  const FaultCard({super.key, required this.f});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFFE3E6EA))),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openFault(f.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('${f.code} · ${fmtDT(f.createdAt)}', style: const TextStyle(color: kMuted, fontSize: 12)),
                  ),
                  StatusChip(f: f),
                ],
              ),
              const SizedBox(height: 6),
              Text(f.machine, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(f.desc, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kMuted)),
              const SizedBox(height: 4),
              Text(
                f.isClosed ? '${f.assigneeName ?? ''} · Süre: ${fmtMin(f.totalMinutes)}' : f.assigneeLine,
                style: const TextStyle(color: kMuted, fontSize: 13),
              ),
              if (f.status == 'basladi' && f.startedAt != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    const Text('Süre: ', style: TextStyle(color: kMuted, fontSize: 13)),
                    Elapsed(start: f.startedAt!, style: const TextStyle(color: kMuted, fontSize: 13)),
                  ]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class Elapsed extends StatefulWidget {
  final DateTime start;
  final TextStyle? style;
  const Elapsed({super.key, required this.start, this.style});

  @override
  State<Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<Elapsed> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var d = DateTime.now().difference(widget.start);
    if (d.isNegative) d = Duration.zero;
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    final text = h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
    return Text(text, style: widget.style);
  }
}

// ---------------------------------------------------------------------------
// Yeni arıza
// ---------------------------------------------------------------------------

class NewFaultPage extends StatefulWidget {
  final AppUser me;
  const NewFaultPage({super.key, required this.me});

  @override
  State<NewFaultPage> createState() => _NewFaultPageState();
}

class _NewFaultPageState extends State<NewFaultPage> {
  String? _machine;
  final _desc = TextEditingController();
  final List<Uint8List> _photos = <Uint8List>[];
  bool _busy = false;

  Future<void> _addPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Fotoğraf çek'),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Galeriden seç'),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final picked = await ImagePicker().pickImage(source: source, maxWidth: 1024, maxHeight: 1024, imageQuality: 60);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 700000) {
        toast('Fotoğraf çok büyük, lütfen tekrar deneyin.');
        return;
      }
      setState(() => _photos.add(bytes));
    } catch (e) {
      toast('Fotoğraf alınamadı: $e');
    }
  }

  Future<void> _submit() async {
    if (_machine == null) {
      toast('Lütfen makineyi seçin.');
      return;
    }
    if (_desc.text.trim().isEmpty) {
      toast('Lütfen arıza detayını yazın.');
      return;
    }
    setState(() => _busy = true);
    try {
      final me = widget.me;
      final counterRef = db.collection('counters').doc('faults');
      final faultRef = db.collection('faults').doc();
      String code = '';
      await db.runTransaction((tx) async {
        final c = await tx.get(counterRef);
        final n = ((c.data()?['next'] as num?) ?? 1).toInt();
        code = 'A-${n.toString().padLeft(4, '0')}';
        tx.set(counterRef, {'next': n + 1});
        tx.set(faultRef, {
          'no': n,
          'code': code,
          'machine': _machine,
          'desc': _desc.text.trim(),
          'reporterUid': me.uid,
          'reporterName': me.name,
          'createdAt': FieldValue.serverTimestamp(),
          'status': 'acik',
          'assigneeUid': null,
          'assigneeName': null,
          'totalMinutes': 0,
          'photoCount': _photos.length,
          'log': [logEntry('Bildirildi · ${me.name}')],
          'works': <Map<String, dynamic>>[],
        });
      });
      for (var i = 0; i < _photos.length; i++) {
        final up = await photoFields('faults/${faultRef.id}', _photos[i]);
        await faultRef.collection('photos').doc('$i').set({'i': i, ...up});
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      toast('$code numarasıyla bildirildi. Teknik müdüre alarm gitti.');
    } catch (e) {
      toast('Gönderilemedi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Yeni arıza bildir')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('machines').orderBy('name').snapshots(),
        builder: (context, snap) {
          final machines = snap.hasData ? snap.data!.docs.map((d) => (d.data()['name'] ?? '').toString()).toList() : <String>[];
          if (_machine != null && !machines.contains(_machine)) machines.add(_machine!);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Makine adı', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                value: _machine,
                hint: const Text('Makine seçin'),
                items: machines.map((m) => DropdownMenuItem<String>(value: m, child: Text(m))).toList(),
                onChanged: (v) => setState(() => _machine = v),
              ),
              const SizedBox(height: 16),
              const Text('Arıza detayı', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextField(
                controller: _desc,
                minLines: 4,
                maxLines: 8,
                decoration: const InputDecoration(hintText: 'Ne oldu? Ses, koku, hata kodu…'),
              ),
              const SizedBox(height: 16),
              const Text('Fotoğraf (varsa, en fazla $kMaxPhotos)', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _photos.length; i++)
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(_photos[i], width: 90, height: 90, fit: BoxFit.cover),
                        ),
                        Positioned(
                          right: 0,
                          top: 0,
                          child: IconButton(
                            style: IconButton.styleFrom(backgroundColor: Colors.black54, foregroundColor: Colors.white),
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => setState(() => _photos.removeAt(i)),
                          ),
                        ),
                      ],
                    ),
                  if (_photos.length < kMaxPhotos)
                    InkWell(
                      onTap: _addPhoto,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 90,
                        height: 90,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF868E96)),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [Icon(Icons.photo_camera), SizedBox(height: 4), Text('Ekle', style: TextStyle(fontSize: 12))],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'Gönderiliyor…' : 'Arızayı Gönder'),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Arıza detayı
// ---------------------------------------------------------------------------

class FaultDetailPage extends StatelessWidget {
  final String faultId;
  const FaultDetailPage({super.key, required this.faultId});

  DocumentReference<Map<String, dynamic>> get ref => db.collection('faults').doc(faultId);

  Future<void> _assign(BuildContext context, Fault f) async {
    final snap = await db.collection('users').where('role', isEqualTo: 'teknisyen').get();
    final techs = snap.docs.map((d) => AppUser.fromDoc(d)).toList();
    if (!context.mounted) return;
    if (techs.isEmpty) {
      toast('Teknisyen rolünde kullanıcı yok. Admin, Kullanıcılar sekmesinden rol verebilir.');
      return;
    }
    final picked = await showModalBottomSheet<AppUser>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Teknisyen seçin', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            for (final t in techs)
              ListTile(
                leading: CircleAvatar(child: Text(t.name.isEmpty ? '?' : t.name.substring(0, 1).toUpperCase())),
                title: Text(t.name),
                subtitle: Text(t.email),
                onTap: () => Navigator.pop(c, t),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    await ref.update({
      'assigneeUid': picked.uid,
      'assigneeName': picked.name,
      'log': FieldValue.arrayUnion([logEntry('Atandı · ${picked.name}')]),
    });
    toast('${f.code} atandı: ${picked.name}');
  }

  Future<void> _start(Fault f) async {
    final now = Timestamp.now();
    final data = <String, dynamic>{
      'status': 'basladi',
      'startedAt': now,
      'log': FieldValue.arrayUnion([logEntry(f.works.isEmpty ? 'Arızaya başlandı' : 'Arızaya tekrar başlandı')]),
    };
    if (f.firstStartedAt == null) data['firstStartedAt'] = now;
    await ref.update(data);
  }

  @override
  Widget build(BuildContext context) {
    final me = currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Arıza detayı')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: ref.snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Hata: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          if (!snap.data!.exists) return const Center(child: Text('Arıza bulunamadı.'));
          final f = Fault.fromDoc(snap.data!);
          final canAssign = me != null && me.canManage && !f.isClosed && f.status != 'basladi';
          final isMine = me != null && f.assigneeUid == me.uid;
          final canStart = isMine && (f.status == 'acik' || f.isWaiting);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _box(Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: Text('${f.code} · ${fmtDT(f.createdAt)}', style: const TextStyle(color: kMuted, fontSize: 12))),
                    StatusChip(f: f),
                  ]),
                  const SizedBox(height: 8),
                  Text(f.machine, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  Text('Bildiren: ${f.reporterName}', style: const TextStyle(color: kMuted)),
                  const SizedBox(height: 8),
                  Text(f.desc, style: const TextStyle(fontSize: 15, height: 1.4)),
                  if (f.photoCount > 0) ...[
                    const SizedBox(height: 12),
                    PhotoStrip(faultId: f.id),
                  ],
                ],
              )),
              const SizedBox(height: 12),
              if (canAssign)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: f.assigneeUid == null
                      ? FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: kDark),
                          onPressed: () => _assign(context, f),
                          icon: const Icon(Icons.person_add),
                          label: const Text('Teknisyene ata'),
                        )
                      : OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                          onPressed: () => _assign(context, f),
                          icon: const Icon(Icons.swap_horiz),
                          label: Text('Atanan: ${f.assigneeName} · Değiştir'),
                        ),
                ),
              if (canStart)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: kGreen),
                    onPressed: () => _start(f),
                    icon: const Icon(Icons.play_arrow),
                    label: Text(f.isWaiting ? 'Arızaya Tekrar Başla' : 'Arızaya Başla'),
                  ),
                ),
              if (f.status == 'basladi' && f.startedAt != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _box(Column(
                    children: [
                      const Text('Arızaya başlandı', style: TextStyle(color: kMuted)),
                      Elapsed(start: f.startedAt!, style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w600)),
                      Text('Başlangıç: ${fmtDT(f.startedAt)} · ${f.assigneeName ?? ''}', style: const TextStyle(color: kMuted)),
                    ],
                  )),
                ),
              if (isMine && f.status == 'basladi')
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: kDark),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => FinishPage(fault: f))),
                    child: const Text('İşi Bitir'),
                  ),
                ),
              if (f.works.isNotEmpty) ...[
                _box(Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Yapılan işlemler', style: TextStyle(fontWeight: FontWeight.w600)),
                    for (final w in f.works) ...[
                      const Divider(),
                      Text(
                        '${fmtDT(tsToDate(w['t']))} · ${w['by'] ?? ''} · ${w['result'] ?? ''} · ${fmtMin(((w['minutes'] as num?) ?? 0).toInt())}',
                        style: const TextStyle(color: kMuted, fontSize: 12),
                      ),
                      const SizedBox(height: 2),
                      Text((w['text'] ?? '').toString(), style: const TextStyle(fontSize: 15)),
                    ],
                  ],
                )),
                const SizedBox(height: 12),
              ],
              _box(Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Süreç', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  for (final l in f.log)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 120, child: Text(fmtDT(tsToDate(l['t'])), style: const TextStyle(color: kMuted, fontSize: 13))),
                          Expanded(child: Text((l['text'] ?? '').toString(), style: const TextStyle(fontSize: 13))),
                        ],
                      ),
                    ),
                ],
              )),
            ],
          );
        },
      ),
    );
  }
}

Widget _box(Widget child) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFE3E6EA)),
    ),
    child: child,
  );
}

class PhotoStrip extends StatelessWidget {
  final String faultId;
  const PhotoStrip({super.key, required this.faultId});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
      future: db.collection('faults').doc(faultId).collection('photos').orderBy('i').get(),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox(height: 90, child: Center(child: CircularProgressIndicator()));
        final images = snap.data!.docs.map((d) => [(d.data()['url'] ?? '').toString(), (d.data()['data'] ?? '').toString()]).toList();
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final img in images)
              GestureDetector(
                onTap: () => openStoredImage(context, img[0], img[1]),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: storedImage(img[0], img[1], width: 96, height: 96),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// İşi bitir
// ---------------------------------------------------------------------------

class FinishPage extends StatefulWidget {
  final Fault fault;
  const FinishPage({super.key, required this.fault});

  @override
  State<FinishPage> createState() => _FinishPageState();
}

class _FinishPageState extends State<FinishPage> {
  final _note = TextEditingController();
  String? _result;
  bool _busy = false;

  Future<void> _save() async {
    if (_note.text.trim().isEmpty) {
      toast('Lütfen yapılan işlemleri yazın.');
      return;
    }
    if (_result == null) {
      toast('Lütfen arıza durumunu seçin.');
      return;
    }
    setState(() => _busy = true);
    try {
      final f = widget.fault;
      final me = currentUser;
      final now = DateTime.now();
      final mins = math.max(1, now.difference(f.startedAt ?? now).inMinutes);
      final label = kResultLabels[_result!]!;
      await db.collection('faults').doc(f.id).update({
        'status': _result,
        'endedAt': Timestamp.fromDate(now),
        'totalMinutes': FieldValue.increment(mins),
        'works': FieldValue.arrayUnion([
          {
            't': Timestamp.fromDate(now),
            't2': now.millisecondsSinceEpoch,
            'by': me?.name ?? '',
            'text': _note.text.trim(),
            'result': label,
            'minutes': mins,
          }
        ]),
        'log': FieldValue.arrayUnion([logEntry('$label · ${fmtMin(mins)}')]),
      });
      if (!mounted) return;
      Navigator.of(context).pop();
      toast(_result == 'giderildi' ? '${f.code} giderildi, arşive eklendi.' : '${f.code} açık kaldı: $label');
    } catch (e) {
      toast('Kaydedilemedi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.fault;
    return Scaffold(
      appBar: AppBar(title: const Text('İşi bitir')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${f.code} · ${f.machine}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          const Text('Yapılan işlemler', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            controller: _note,
            minLines: 4,
            maxLines: 8,
            decoration: const InputDecoration(hintText: 'Arızanın nedeni ve yapılan müdahale'),
          ),
          const SizedBox(height: 16),
          const Text('Arıza durumu', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          for (final e in kResultLabels.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: _result == e.key ? kDark : const Color(0xFFCED4DA), width: _result == e.key ? 2 : 1),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _result = e.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    child: Row(
                      children: [
                        Icon(_result == e.key ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                            color: _result == e.key ? kDark : kMuted),
                        const SizedBox(width: 12),
                        Text(e.value, style: const TextStyle(fontSize: 16)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kGreen),
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Kaydediliyor…' : 'Kaydet'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Alarm ekranı
// ---------------------------------------------------------------------------

class AlarmPage extends StatefulWidget {
  final String faultId;
  const AlarmPage({super.key, required this.faultId});

  @override
  State<AlarmPage> createState() => _AlarmPageState();
}

class _AlarmPageState extends State<AlarmPage> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    _alarmPagesOpen.remove(widget.faultId);
    super.dispose();
  }

  void _ack() {
    Notifier.cancel(widget.faultId);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => FaultDetailPage(faultId: widget.faultId)));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Scaffold(
        backgroundColor: Color.lerp(const Color(0xFFC92A2A), const Color(0xFF8F0D0D), _c.value),
        body: child,
      ),
      child: SafeArea(
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: db.collection('faults').doc(widget.faultId).snapshots(),
          builder: (context, snap) {
            final f = (snap.hasData && snap.data!.exists) ? Fault.fromDoc(snap.data!) : null;
            return Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.notifications_active, color: Colors.white, size: 84),
                  const SizedBox(height: 12),
                  const Text('YENİ ARIZA', style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: 1)),
                  const SizedBox(height: 12),
                  Text(f?.machine ?? '', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(f == null ? '' : 'Bildiren: ${f.reporterName}', style: const TextStyle(color: Colors.white, fontSize: 16)),
                  const SizedBox(height: 10),
                  Text(f?.desc ?? '', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.4)),
                  const SizedBox(height: 32),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFFA51111)),
                    onPressed: _ack,
                    child: const Text('Alarmı Sustur ve Görüntüle'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Admin: özet, kullanıcılar, makineler, Excel
// ---------------------------------------------------------------------------

Future<void> ensureMachines() async {
  try {
    final s = await db.collection('machines').limit(1).get();
    if (s.docs.isEmpty) {
      for (final m in kDefaultMachines) {
        await db.collection('machines').add({'name': m});
      }
    }
  } catch (_) {}
}

class SummaryView extends StatelessWidget {
  const SummaryView({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Fault>>(
      stream: faultsStream(),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final all = snap.data!;
        int count(bool Function(Fault) t) => all.where(t).length;
        final tiles = <List<String>>[
          ['Atama bekleyen', '${count((f) => f.status == 'acik' && f.assigneeUid == null)}'],
          ['Açık (atandı)', '${count((f) => f.status == 'acik' && f.assigneeUid != null)}'],
          ['Başlandı', '${count((f) => f.status == 'basladi')}'],
          ['Parça / destek bekliyor', '${count((f) => f.isWaiting)}'],
          ['Giderildi (${kHistOpts[gHistDays.value] ?? ''})', '${count((f) => f.isClosed)}'],
          ['Toplam', '${all.length}'],
        ];
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.8,
              children: [
                for (final t in tiles)
                  _box(Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(t[0], style: const TextStyle(color: kMuted, fontSize: 13)),
                      Text(t[1], style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
                    ],
                  )),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: kDark),
              onPressed: () => exportExcel(),
              icon: const Icon(Icons.download),
              label: const Text("Tüm arızaları Excel'e aktar"),
            ),
            const SizedBox(height: 12),
            const Text(
              'Alarm alacak kişileri Kullanıcılar sekmesinden seçebilirsiniz. Teknik Müdür her zaman alarm alır.',
              style: TextStyle(color: kMuted),
            ),
          ],
        );
      },
    );
  }
}

Future<void> exportExcel() async {
  try {
    toast('Excel dosyası hazırlanıyor…');
    final snap = await db.collection('faults').orderBy('createdAt').get();
    final excel = xl.Excel.createExcel();
    final xl.Sheet sheet = excel['Sheet1'];
    final headers = [
      'No', 'Makine', 'Arıza detayı', 'Bildiren', 'Bildirim', 'Teknisyen', 'İlk başlama', 'Bitiş',
      'Süre (dk)', 'Durum', 'Yapılan işlemler',
    ];
    sheet.appendRow(headers.map<xl.CellValue?>((h) => xl.TextCellValue(h)).toList());
    for (final d in snap.docs) {
      final f = Fault.fromDoc(d);
      final works = f.works.map((w) => '${fmtFull(tsToDate(w['t']))} ${w['by'] ?? ''}: ${w['text'] ?? ''} (${w['result'] ?? ''})').join(' | ');
      sheet.appendRow(<xl.CellValue?>[
        xl.TextCellValue(f.code),
        xl.TextCellValue(f.machine),
        xl.TextCellValue(f.desc),
        xl.TextCellValue(f.reporterName),
        xl.TextCellValue(fmtFull(f.createdAt)),
        xl.TextCellValue(f.assigneeName ?? ''),
        xl.TextCellValue(fmtFull(f.firstStartedAt)),
        xl.TextCellValue(f.works.isEmpty ? '' : fmtFull(f.endedAt)),
        xl.IntCellValue(f.totalMinutes),
        xl.TextCellValue(kStatusLabels[f.status] ?? f.status),
        xl.TextCellValue(works),
      ]);
    }
    final bytes = excel.encode();
    if (bytes == null) {
      toast('Excel oluşturulamadı.');
      return;
    }
    final now = DateTime.now();
    await shareBytes(bytes, 'ariza_takip_${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}.xlsx', 'Bind Takip arıza kayıtları');
  } catch (e) {
    toast('Excel hatası: $e');
  }
}

// Sistem sahibi (kurucu) koruması: sahip hesabını başka admin askıya alamaz/silemez.
bool _meOwner() => currentUser?.owner ?? false;
bool _ownerLock(AppUser u) => u.owner && !_meOwner(); // bu sahip hesabını ben değiştiremem

Future<void> _claimOwnerDialog(BuildContext context, AppUser u) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('Sistem sahipliği'),
      content: const Text(
        'Bu hesabı "sistem sahibi" olarak kilitlersiniz: başka hiçbir admin bu hesabı '
        'askıya alamaz, rolünü değiştiremez ya da silemez. Bu işlemi yalnız kurucu hesap yapabilir; '
        'başka admin denerse reddedilir.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sahip yap')),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await db.collection('users').doc(u.uid).update({'owner': true});
    toast('Bu hesap artık sistem sahibi — korumalı.');
  } catch (e) {
    toast('Yapılamadı: bunu yalnız kurucu hesap yapabilir.');
  }
}

class UsersView extends StatelessWidget {
  const UsersView({super.key});

  Future<void> _rename(BuildContext context, AppUser u) async {
    final c = TextEditingController(text: u.name);
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('İsim'),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Kaydet')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await db.collection('users').doc(u.uid).update({'name': name});
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(valueListenable: roleVersion, builder: (context, _, __) => _build(context));
  }

  Widget _build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('users').snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Hata: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final users = snap.data!.docs.map((d) => AppUser.fromDoc(d)).toList();
        users.sort((a, b) {
          final p = (a.role == 'bekliyor' ? 0 : 1).compareTo(b.role == 'bekliyor' ? 0 : 1);
          return p != 0 ? p : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: kDark),
                  onPressed: () => showCreateUserDialog(context),
                  icon: const Icon(Icons.person_add),
                  label: const Text('Yeni kullanıcı ekle'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RolesPage())),
                icon: const Icon(Icons.badge_outlined),
                label: const Text('Roller'),
              ),
            ]),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PasswordLogsPage())),
              icon: const Icon(Icons.history),
              label: const Text('Şifre değişiklik kayıtları'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TrashPage())),
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('Silinenler (geri getir)'),
            ),
            const SizedBox(height: 10),
            const Text(
              'Kullanıcıyı buradan ekleyebilir ya da kişi telefondan "Yeni hesap oluştur" ile kayıt olabilir. '
              'Rol seçince panel yetkileri otomatik dolar; isterseniz her paneli ayrıca değiştirin. '
              'Makine anahtarı açık olanlara makine duruş alarmı gider (Sargı ve Üretim makineleri).',
              style: TextStyle(color: kMuted),
            ),
            const SizedBox(height: 12),
            _box(Row(children: [
              const Icon(Icons.circle, size: 12, color: Color(0xFF2F9E44)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Şu an çevrimiçi: ${users.where((u) => u.isOnline).length} kişi',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              const Text('son 10 dk', style: TextStyle(color: kMuted, fontSize: 12)),
            ])),
            const SizedBox(height: 12),
            for (final u in users)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _box(Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Flexible(child: Text(u.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                                if (u.owner) ...[
                                  const SizedBox(width: 6),
                                  const Text('🔒 Sistem sahibi', style: TextStyle(fontSize: 12, color: Color(0xFFB8860B), fontWeight: FontWeight.w600)),
                                ],
                              ]),
                              Text(u.email, style: const TextStyle(color: kMuted, fontSize: 13)),
                              if (_ownerLock(u))
                                const Padding(
                                  padding: EdgeInsets.only(top: 4),
                                  child: Text('Kurucu hesap — korumalı; rolü, şifresi değiştirilemez, silinemez.',
                                      style: TextStyle(fontSize: 12, color: Color(0xFFB8860B))),
                                ),
                              const SizedBox(height: 2),
                              Row(children: [
                                Icon(Icons.circle, size: 10, color: u.isOnline ? const Color(0xFF2F9E44) : const Color(0xFFADB5BD)),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(u.presenceText,
                                      style: TextStyle(fontSize: 12, color: u.isOnline ? const Color(0xFF1B6B2B) : kMuted, fontWeight: u.isOnline ? FontWeight.w600 : FontWeight.normal)),
                                ),
                              ]),
                            ],
                          ),
                        ),
                        IconButton(onPressed: () => _rename(context, u), icon: const Icon(Icons.edit), tooltip: 'İsmi düzenle'),
                        if ((currentUser?.isAdmin ?? false) && u.uid != currentUser?.uid && !_ownerLock(u))
                          IconButton(
                            onPressed: () => adminDeleteUserDialog(context, u),
                            icon: const Icon(Icons.person_remove_outlined, color: Color(0xFFC92A2A)),
                            tooltip: 'Kullanıcıyı kalıcı sil',
                          ),
                      ],
                    ),
                    if (u.uid == currentUser?.uid && (currentUser?.isAdmin ?? false) && !u.owner) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => _claimOwnerDialog(context, u),
                        icon: const Icon(Icons.shield_outlined, size: 18, color: Color(0xFFB8860B)),
                        label: const Text('Bu hesabı sistem sahibi yap'),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: allRoleLabels().containsKey(u.role) ? u.role : 'bekliyor',
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Rol', isDense: true),
                            items: allRoleLabels().entries
                                .map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value)))
                                .toList(),
                            onChanged: _ownerLock(u) ? null : (v) {
                              if (v == null) return;
                              if (u.uid == currentUser?.uid && v != 'admin') {
                                toast('Kendi admin rolünüzü kaldıramazsınız.');
                                return;
                              }
                              db.collection('users').doc(u.uid).update({'role': v, 'perms': defaultPerms(v), ...roleFlags(v)});
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          children: [
                            const Text('Makine', style: TextStyle(fontSize: 12, color: kMuted)),
                            Switch(
                              value: u.machineAlarm,
                              onChanged: _ownerLock(u) ? null : (v) => db.collection('users').doc(u.uid).update({'machineAlarm': v}),
                            ),
                          ],
                        ),
                        if (kArizaPanel)
                          Column(
                            children: [
                              const Text('Alarm', style: TextStyle(fontSize: 12, color: kMuted)),
                              Switch(
                                value: u.role == 'sef' ? true : u.alarm,
                                onChanged: u.role == 'sef' ? null : (v) => db.collection('users').doc(u.uid).update({'alarm': v}),
                              ),
                            ],
                          ),
                      ],
                    ),
                    if (currentUser?.isAdmin == true && u.uid != currentUser?.uid && !_ownerLock(u)) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => adminResetPasswordDialog(context, u),
                        icon: const Icon(Icons.lock_reset, size: 18),
                        label: const Text('Şifre sıfırla'),
                      ),
                    ],
                    if (u.role != 'admin' && u.role != 'bekliyor' && (u.can('hat', 'gor') || u.can('uretim', 'gor') || u.can('tesis', 'gor'))) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => pickUserLines(context, u),
                        icon: const Icon(Icons.precision_manufacturing_outlined, size: 18),
                        label: Text('Makine hat / bölgeleri: ${u.lines.isEmpty ? 'Tümü' : u.lines.join(', ')}'),
                      ),
                    ],
                    if (u.role != 'admin' && u.role != 'bekliyor') ...[
                      const SizedBox(height: 10),
                      const Text('Panel yetkileri', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final mod in kModules.entries)
                            SizedBox(
                              width: 170,
                              child: DropdownButtonFormField<String>(
                                value: u.perm(mod.key),
                                isExpanded: true,
                                decoration: InputDecoration(labelText: mod.value, isDense: true),
                                items: kPermLevels
                                    .map((l) => DropdownMenuItem<String>(value: l, child: Text(kPermLabels[l] ?? l, overflow: TextOverflow.ellipsis)))
                                    .toList(),
                                onChanged: (v) {
                                  if (v == null) return;
                                  final np = Map<String, String>.from(u.perms);
                                  np[mod.key] = v;
                                  db.collection('users').doc(u.uid).update({'perms': np});
                                },
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text('Teknik hizmet yetkileri', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      const Text('Yalnız admin verir/alır', style: TextStyle(fontSize: 11, color: kMuted)),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: u.faultClaim,
                        title: const Text('Arızayı kendi başına üstlenebilir / başlatabilir'),
                        subtitle: const Text('Kapalıyken yalnız kendisine atanan arızada “Başla / Bitti” yapar', style: TextStyle(fontSize: 11)),
                        onChanged: (v) => db.collection('users').doc(u.uid).update({'faultClaim': v}),
                      ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: u.faultReport,
                        title: const Text('Arıza bildirebilir'),
                        onChanged: (v) => db.collection('users').doc(u.uid).update({'faultReport': v}),
                      ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: u.faultAssign,
                        title: const Text('Arıza atayabilir'),
                        subtitle: const Text('Teknisyenlere arıza atayabilir', style: TextStyle(fontSize: 11)),
                        onChanged: (v) => db.collection('users').doc(u.uid).update({'faultAssign': v}),
                      ),
                    ],
                  ],
                )),
              ),
          ],
        );
      },
    );
  }
}

class MachinesView extends StatelessWidget {
  const MachinesView({super.key});

  Future<void> _add(BuildContext context) async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Makine ekle'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'Makine adı')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Ekle')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await db.collection('machines').add({'name': name});
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('machines').orderBy('name').snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => _add(context),
              icon: const Icon(Icons.add),
              label: const Text('Makine ekle'),
            ),
            const SizedBox(height: 12),
            for (final d in docs)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _box(Row(
                  children: [
                    Expanded(child: Text((d.data()['name'] ?? '').toString(), style: const TextStyle(fontSize: 16))),
                    IconButton(
                      tooltip: 'Sil',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: const Text('Makine silinsin mi?'),
                            content: Text((d.data()['name'] ?? '').toString()),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
                              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
                            ],
                          ),
                        );
                        if (ok == true) await d.reference.delete();
                      },
                    ),
                  ],
                )),
              ),
          ],
        );
      },
    );
  }
}

// Paketleme modülü: lib/pack.dart


Future<void> createUserByAdmin(String name, String email, String pass, String role) async {
  FirebaseApp app2;
  try {
    app2 = Firebase.app('creator');
  } catch (_) {
    app2 = await Firebase.initializeApp(name: 'creator', options: kFirebaseOptions);
  }
  final auth2 = FirebaseAuth.instanceFor(app: app2);
  final cred = await auth2.createUserWithEmailAndPassword(email: email.trim(), password: pass);
  final uid = cred.user!.uid;
  await auth2.signOut();
  await db.collection('users').doc(uid).set({
    'name': name.trim(),
    'email': email.trim().toLowerCase(),
    'role': role,
    'alarm': false,
    'perms': defaultPerms(role),
    ...roleFlags(role),
    'createdAt': FieldValue.serverTimestamp(),
  });
}

Future<void> showCreateUserDialog(BuildContext context) async {
  final name = TextEditingController();
  final email = TextEditingController();
  final pass = TextEditingController();
  String role = 'izleyen';
  bool busy = false;
  await showDialog<void>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setS) => AlertDialog(
        title: const Text('Yeni kullanıcı'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Ad soyad')),
              const SizedBox(height: 10),
              TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'E-posta')),
              const SizedBox(height: 10),
              TextField(controller: pass, decoration: const InputDecoration(labelText: 'Geçici şifre (en az 6 karakter)')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: role,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Rol'),
                items: allRoleLabels().entries
                    .where((e) => e.key != 'bekliyor')
                    .map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setS(() => role = v ?? role),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(d), child: const Text('Vazgeç')),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    if (name.text.trim().isEmpty || email.text.trim().isEmpty || pass.text.length < 6) {
                      toast('Ad, e-posta ve en az 6 karakterli şifre gerekli.');
                      return;
                    }
                    setS(() => busy = true);
                    try {
                      await createUserByAdmin(name.text, email.text, pass.text, role);
                      if (d.mounted) Navigator.pop(d);
                      toast('${name.text.trim()} eklendi. Bu e-posta ve şifreyle giriş yapabilir.');
                    } on FirebaseAuthException catch (e) {
                      toast(e.code == 'email-already-in-use' ? 'Bu e-posta zaten kayıtlı.' : 'Hata: ${e.message ?? e.code}');
                      setS(() => busy = false);
                    } catch (e) {
                      toast('Hata: $e');
                      setS(() => busy = false);
                    }
                  },
            child: Text(busy ? 'Ekleniyor…' : 'Ekle'),
          ),
        ],
      ),
    ),
  );
}


// ---------------------------------------------------------------------------
// Roller sayfası (admin): özel rol ekle / düzenle / sil
// ---------------------------------------------------------------------------
class RolesPage extends StatelessWidget {
  const RolesPage({super.key});

  static Future<void> save(List<CustomRole> list) =>
      db.collection('config').doc('roles').set({'items': list.map((r) => r.toMap()).toList()});

  // Roldeki kullanıcıların onay / uyarı ayarını (ve istenirse yetkilerini) günceller
  static Future<int> applyToUsers(CustomRole r, {required bool perms}) async {
    final s = await db.collection('users').where('role', isEqualTo: r.key).get();
    for (final d in s.docs) {
      await d.reference.update({'approver': r.approver, 'packAlerts': r.packAlerts, if (perms) 'perms': r.perms});
    }
    return s.docs.length;
  }

  Future<void> _edit(BuildContext context, CustomRole? r) async {
    final name = TextEditingController(text: r?.label ?? '');
    final perms = Map<String, String>.from(r?.perms ?? {for (final k in kModules.keys) k: 'gor'});
    bool approver = r?.approver ?? false;
    bool alerts = r?.packAlerts ?? false;
    bool applyPerms = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setS) => AlertDialog(
          title: Text(r == null ? 'Yeni rol' : 'Rolü düzenle'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: name, autofocus: r == null, decoration: const InputDecoration(labelText: 'Rol adı (ör. Ambar sorumlusu)')),
              const SizedBox(height: 12),
              const Text('Varsayılan panel yetkileri', style: TextStyle(fontWeight: FontWeight.w600)),
              for (final mod in kModules.entries)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: DropdownButtonFormField<String>(
                    value: perms[mod.key] ?? 'yok',
                    isExpanded: true,
                    decoration: InputDecoration(labelText: mod.value, isDense: true),
                    items: kPermLevels.map((l) => DropdownMenuItem<String>(value: l, child: Text(kPermLabels[l] ?? l))).toList(),
                    onChanged: (v) => setS(() => perms[mod.key] = v ?? 'yok'),
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Paketlemede görsel onayı verebilir'),
                value: approver,
                onChanged: (v) => setS(() => approver = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Paketleme duruş uyarısı alır'),
                subtitle: const Text('Ürün yok / kalite onayı duruşlarında bildirim'),
                value: alerts,
                onChanged: (v) => setS(() => alerts = v),
              ),
              if (r != null)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bu roldeki kullanıcıların yetkilerini de bu ayarlara çek'),
                  value: applyPerms,
                  onChanged: (v) => setS(() => applyPerms = v ?? false),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Kaydet')),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final label = name.text.trim();
    if (allRoleLabels().entries.any((e) => e.value.toLowerCase() == label.toLowerCase() && e.key != r?.key)) {
      toast('Bu isimde bir rol zaten var.');
      return;
    }
    final nr = CustomRole(r?.key ?? 'r${DateTime.now().millisecondsSinceEpoch}', label, perms, approver, alerts);
    final list = gCustomRoles.values.where((x) => x.key != nr.key).toList()..add(nr);
    try {
      await save(list);
      if (r != null) {
        final n = await applyToUsers(nr, perms: applyPerms);
        toast('Kaydedildi${n > 0 ? ' · $n kullanıcı güncellendi' : ''}');
      } else {
        toast('Rol eklendi');
      }
    } catch (e) {
      toast('Kaydedilemedi: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Roller')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: kOrange,
        foregroundColor: Colors.white,
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add),
        label: const Text('Yeni rol'),
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: roleVersion,
        builder: (context, _, __) {
          final list = gCustomRoles.values.toList()..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
            const Text('Kendi tanımladığınız roller. Rolü kullanıcıya verince yetkileri otomatik dolar; kişi bazında yine değiştirebilirsiniz.',
                style: TextStyle(color: kMuted)),
            const SizedBox(height: 12),
            if (list.isEmpty) const Text('Henüz özel rol yok.', style: TextStyle(color: kMuted)),
            for (final r in list)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                color: Colors.white,
                elevation: 0,
                child: ListTile(
                  title: Text(r.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text([
                    for (final m in kModules.entries) '${m.value}: ${kPermLabels[r.perms[m.key]] ?? 'Yok'}',
                    if (r.approver) 'Görsel onayı',
                    if (r.packAlerts) 'Duruş uyarısı',
                  ].join(' · ')),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(Icons.edit), tooltip: 'Düzenle', onPressed: () => _edit(context, r)),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Color(0xFFC92A2A)),
                      tooltip: 'Sil',
                      onPressed: () async {
                        final used = await db.collection('users').where('role', isEqualTo: r.key).limit(1).get();
                        if (used.docs.isNotEmpty) {
                          toast('Bu rolde kullanıcı var. Önce kullanıcılara başka rol verin.');
                          return;
                        }
                        if (!context.mounted) return;
                        if (!await confirm(context, 'Rol silinsin mi?', r.label, 'Sil')) return;
                        try {
                          await save(gCustomRoles.values.where((x) => x.key != r.key).toList());
                        } catch (e) {
                          toast('Silinemedi: $e');
                        }
                      },
                    ),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
