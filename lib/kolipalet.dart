part of 'main.dart';

// ---------------------------------------------------------------------------
// KOLİ / PALET HESABI (uygulama): web ile aynı hesap ve kayıtlar (koliPalet koleksiyonu).
// Koli ölçüleri mm; palet ölçüleri ve yükseklikler ekranda cm (kayıtta mm). Ara karton yükseklik hesabına girer.
// Yetki: Girer / Yönetir (admin, Ar-Ge) hesap yapar, kaydeder, paylaşır · Görür: yalnız kendisiyle paylaşılan kayıtları açar.
// ---------------------------------------------------------------------------

class KpRect {
  int x, y;
  final int w, d;
  final bool r;
  KpRect(this.x, this.y, this.w, this.d, this.r);
  KpRect copy() => KpRect(x, y, w, d, r);
}

class KpLayer {
  final int n;
  final List<KpRect> rects;
  const KpLayer(this.n, this.rects);
  KpLayer copy() => KpLayer(n, rects.map((r) => r.copy()).toList());
}

final Map<String, KpLayer> _kpMemo = {};

// Bir dikdörtgene (X × Y) a × b kolilerden en çok kaçı sığar (giyotin kesim + 5 bloklu fırıldak düzeni)
KpLayer kpLayer(int X, int Y, int a, int b) {
  final key = '$X|$Y|$a|$b';
  final hit = _kpMemo[key];
  if (hit != null) return hit.copy();
  final res = _kpLayer0(X, Y, a, b);
  if (_kpMemo.length > 300) _kpMemo.clear();
  _kpMemo[key] = res;
  return res.copy();
}

KpLayer _kpLayer0(int X, int Y, int a, int b) {
  if (a <= 0 || b <= 0 || X <= 0 || Y <= 0) return const KpLayer(0, []);
  List<int> normals(int lim) {
    final s = <int>{0};
    for (var i = 0; i * a <= lim; i++) {
      for (var j = 0; i * a + j * b <= lim; j++) {
        s.add(i * a + j * b);
      }
    }
    return s.toList()..sort();
  }

  (int, int) grid(int x, int y) {
    final p = (x ~/ a) * (y ~/ b), q = (x ~/ b) * (y ~/ a);
    return p >= q ? (p, 0) : (q, 1);
  }

  void fill(int x0, int y0, int x, int y, int o, List<KpRect> out) {
    final w = o == 1 ? b : a, d = o == 1 ? a : b;
    for (var i = 0; (i + 1) * w <= x; i++) {
      for (var j = 0; (j + 1) * d <= y; j++) {
        out.add(KpRect(x0 + i * w, y0 + j * d, w, d, o == 1));
      }
    }
  }

  final nX = normals(X), nY = normals(Y);
  final out = <KpRect>[];
  int bestN;
  if (nX.length <= 110 && nY.length <= 110) {
    Int32List mkIdx(List<int> arr, int lim) {
      final t = Int32List(lim + 1);
      var k = 0;
      for (var v = 0; v <= lim; v++) {
        while (k + 1 < arr.length && arr[k + 1] <= v) {
          k++;
        }
        t[v] = k;
      }
      return t;
    }

    final ix = mkIdx(nX, X), iy = mkIdx(nY, Y);
    final nx = nX.length, ny = nY.length;
    final f = Int32List(nx * ny), c = Int32List(nx * ny); // c: 0 taban, +k dikey kesim, -k yatay kesim
    for (var i = 0; i < nx; i++) {
      for (var j = 0; j < ny; j++) {
        final x = nX[i], y = nY[j];
        var v = grid(x, y).$1, cc = 0;
        for (var k = 1; k < i; k++) {
          final s = f[k * ny + j] + f[ix[x - nX[k]] * ny + j];
          if (s > v) {
            v = s;
            cc = k;
          }
        }
        for (var k = 1; k < j; k++) {
          final s = f[i * ny + k] + f[i * ny + iy[y - nY[k]]];
          if (s > v) {
            v = s;
            cc = -k;
          }
        }
        f[i * ny + j] = v;
        c[i * ny + j] = cc;
      }
    }
    void build(int i, int j, int x0, int y0) {
      final cc = c[i * ny + j], x = nX[i], y = nY[j];
      if (cc == 0) {
        final g = grid(x, y);
        if (g.$1 > 0) fill(x0, y0, x, y, g.$2, out);
        return;
      }
      if (cc > 0) {
        build(cc, j, x0, y0);
        build(ix[x - nX[cc]], j, x0 + nX[cc], y0);
      } else {
        final k = -cc;
        build(i, k, x0, y0);
        build(i, iy[y - nY[k]], x0, y0 + nY[k]);
      }
    }

    build(nx - 1, ny - 1, 0, 0);
    bestN = f[nx * ny - 1];
    // 5 bloklu fırıldak düzeni (giyotin olmayan)
    if (nx <= 40 && ny <= 40) {
      int v(int w, int h) => (w <= 0 || h <= 0) ? 0 : f[ix[w] * ny + iy[h]];
      var pb = bestN;
      List<List<int>>? pk;
      for (var i1 = 1; i1 < nx - 1; i1++) {
        for (var i2 = i1 + 1; i2 < nx - 1; i2++) {
          final x1 = nX[i1], x2 = nX[i2];
          for (var j1 = 1; j1 < ny - 1; j1++) {
            for (var j2 = j1 + 1; j2 < ny - 1; j2++) {
              final y1 = nY[j1], y2 = nY[j2], cen = v(x2 - x1, y2 - y1);
              final s1 = v(x1, y2) + v(X - x1, y1) + v(X - x2, Y - y1) + v(x2, Y - y2) + cen;
              if (s1 > pb) {
                pb = s1;
                pk = [
                  [0, 0, x1, y2],
                  [x1, 0, X - x1, y1],
                  [x2, y1, X - x2, Y - y1],
                  [0, y2, x2, Y - y2],
                  [x1, y1, x2 - x1, y2 - y1]
                ];
              }
              final s2 = v(x2, y1) + v(X - x2, y2) + v(X - x1, Y - y2) + v(x1, Y - y1) + cen;
              if (s2 > pb) {
                pb = s2;
                pk = [
                  [0, 0, x2, y1],
                  [x2, 0, X - x2, y2],
                  [x1, y2, X - x1, Y - y2],
                  [0, y1, x1, Y - y1],
                  [x1, y1, x2 - x1, y2 - y1]
                ];
              }
            }
          }
        }
      }
      if (pk != null) {
        out.clear();
        for (final q in pk) {
          if (q[2] > 0 && q[3] > 0) build(ix[q[2]], iy[q[3]], q[0], q[1]);
        }
        bestN = out.length;
      }
    }
  } else {
    // çok küçük koli: iki bloklu düzenler
    var bn = -1;
    void Function(List<KpRect>)? bp;
    for (final pq in [
      [a, b],
      [b, a]
    ]) {
      final p = pq[0], q = pq[1], o1 = p == a ? 0 : 1, o2 = p == a ? 1 : 0;
      for (var i = 0; i * p <= X; i++) {
        final n = i * (Y ~/ q) + ((X - i * p) ~/ q) * (Y ~/ p);
        if (n > bn) {
          bn = n;
          final ii = i;
          bp = (o) {
            fill(0, 0, ii * p, Y, o1, o);
            fill(ii * p, 0, X - ii * p, Y, o2, o);
          };
        }
      }
      for (var j = 0; j * q <= Y; j++) {
        final n = j * (X ~/ p) + ((Y - j * q) ~/ p) * (X ~/ q);
        if (n > bn) {
          bn = n;
          final jj = j;
          bp = (o) {
            fill(0, 0, X, jj * q, o1, o);
            fill(0, jj * q, X, Y - jj * q, o2, o);
          };
        }
      }
    }
    bp?.call(out);
    bestN = out.length;
  }
  // düzeni alana ortala
  if (out.isNotEmpty) {
    var mx = 0, my = 0;
    for (final r in out) {
      mx = math.max(mx, r.x + r.w);
      my = math.max(my, r.y + r.d);
    }
    final ox = (X - mx) ~/ 2, oy = (Y - my) ~/ 2;
    for (final r in out) {
      r.x += ox;
      r.y += oy;
    }
  }
  return KpLayer(bestN, out);
}

class KpOpt {
  final String key;
  final int a, b, h;
  final KpLayer lay;
  final int perLayer, layers, fullLayers, rest, usedLayers, total, units, nSheets;
  final double height, weight, area, sheetT;
  final String limit;
  final List<double> zs, sz;
  KpOpt(this.key, this.a, this.b, this.h, this.lay, this.perLayer, this.layers, this.fullLayers, this.rest, this.usedLayers, this.total, this.units, this.nSheets, this.height,
      this.weight, this.area, this.sheetT, this.limit, this.zs, this.sz);
}

class KpRes {
  final String err;
  final int X, Y, over, pL, pW, pH;
  final KpOpt? best;
  final List<KpOpt> opts;
  final String sheetMode;
  KpRes(this.err, this.X, this.Y, this.over, this.pL, this.pW, this.pH, this.best, this.opts, this.sheetMode);
}

double _kn(dynamic v) {
  final x = double.tryParse((v ?? '').toString().trim().replaceAll(' ', '').replaceAll(',', '.')) ?? 0;
  return x < 0 ? 0 : x;
}

KpRes kpCalc(Map<String, dynamic> v) {
  final bL = _kn(v['bL']).round(), bW = _kn(v['bW']).round(), bH = _kn(v['bH']).round(), bKg = _kn(v['bKg']), per = _kn(v['per']).round();
  final pL = _kn(v['pL']).round(), pW = _kn(v['pW']).round(), pH = _kn(v['pH']).round(), pKg = _kn(v['pKg']), maxH = _kn(v['maxH']), maxKg = _kn(v['maxKg']);
  final over = _kn(v['over']).round(), maxLayers = _kn(v['maxLayers']).round();
  final t = _kn(v['sheet']), sm = ['alt', 'ara', 'ust'].contains(v['sheetMode']) ? v['sheetMode'].toString() : 'alt';
  KpRes err(String e) => KpRes(e, 0, 0, 0, pL, pW, pH, null, const [], sm);
  if (bL == 0 || bW == 0 || bH == 0 || pL == 0 || pW == 0) return err('err_dims');
  if ([bL, bW, bH].reduce(math.min) < 20) return err('err_small');
  final tilt = v['tilt'] == true;
  if (maxH > 0 && maxH <= pH + bH && !(tilt && maxH > pH + [bL, bW, bH].reduce(math.min))) return err('err_h');
  final X = pL + 2 * over, Y = pW + 2 * over;
  int sheets(int l) => t == 0 || l <= 0 ? 0 : (sm == 'ara' ? l - 1 : l);
  final orients = <List<dynamic>>[
    ['o_dik', bL, bW, bH],
    if (tilt) ['o_w', bL, bH, bW],
    if (tilt) ['o_l', bW, bH, bL],
  ];
  final opts = <KpOpt>[];
  for (final o in orients) {
    final a = o[1] as int, b = o[2] as int, h = o[3] as int;
    final lay = kpLayer(X, Y, a, b);
    var fit = maxH > 0 ? ((maxH - pH) / h).floor() : 1;
    while (maxH > 0 && fit > 0 && pH + fit * h + sheets(fit) * t > maxH) {
      fit--;
    }
    var layers = math.max(0, maxLayers > 0 ? math.min(fit, maxLayers) : fit);
    var total = lay.n * layers;
    var limit = '';
    if (maxKg > 0 && bKg > 0) {
      final cap = ((maxKg - pKg) / bKg).floor();
      if (cap < total) {
        total = math.max(0, cap);
        limit = 'lim_kg';
      }
    }
    if (limit.isEmpty) limit = maxLayers > 0 && maxH > 0 && fit > maxLayers ? 'lim_kat' : 'lim_h';
    final full = lay.n > 0 ? total ~/ lay.n : 0, rest = lay.n > 0 ? total - full * lay.n : 0, used = full + (rest > 0 ? 1 : 0);
    final ns = sheets(used);
    final zs = <double>[for (var k = 0; k < used; k++) pH + k * h + (sm == 'alt' ? (k + 1) * t : k * t)];
    final sz = <double>[];
    if (t > 0) {
      for (var k = 0; k < used; k++) {
        if (sm == 'alt') {
          sz.add(pH + k * (h + t));
        } else if (k > 0) {
          sz.add(pH + k * h + (k - 1) * t);
        }
      }
      if (sm == 'ust' && used > 0) sz.add(pH + used * h + (used - 1) * t);
    }
    opts.add(KpOpt(o[0] as String, a, b, h, lay, lay.n, layers, full, rest, used, total, per > 0 ? total * per : 0, ns, pH + used * h + ns * t, pKg + total * bKg,
        lay.n * a * b * 100 / (pL * pW), t, limit, zs, sz));
  }
  var best = opts.first;
  for (final o in opts) {
    if (o.total > best.total) best = o;
  }
  return KpRes('', X, Y, over, pL, pW, pH, best, opts, sm);
}

// ---- Dil (TR / EN)
const Map<String, Map<String, String>> kKpT = {
  'tr': {
    'title': 'Koli / palet hesabı', 'product': 'Ürün', 'prodName': 'Ürün kodu / adı', 'customer': 'Müşteri', 'carton': 'Koli (mm)', 'len': 'Uzunluk', 'wid': 'Genişlik', 'hei': 'Yükseklik',
    'gross': 'Brüt kg', 'per': 'Koli içi adet', 'tilt': 'Koli yan yatırılabilir', 'pallet': 'Palet', 'ptype': 'Palet tipi', 'pLen': 'Uzunluk (cm)', 'pWid': 'Genişlik (cm)',
    'pHei': 'Palet yüksekliği (cm)', 'pKg': 'Palet ağırlığı (kg)', 'limits': 'Sınırlar', 'maxH': 'Maks. yükseklik, palet dahil (cm)', 'maxKg': 'Maks. ağırlık, palet dahil (kg)',
    'over': 'Taşma payı (mm)', 'maxLayers': 'Maks. kat', 'sheet': 'Ara karton (mm)', 'sheetMode': 'Ara karton yeri', 'sm_alt': 'Her katın altı', 'sm_ara': 'Sadece katlar arası',
    'sm_ust': 'Katlar arası + en üst', 'note': 'Not', 'perLayer': 'Kat başına koli', 'layers': 'Kat sayısı', 'total': 'Toplam koli', 'totH': 'Toplam yükseklik', 'totKg': 'Toplam ağırlık',
    'areaCard': 'Alan kullanımı', 'inclPal': 'palet dahil', 'units': 'adet', 'limit': 'sınır', 'top': 'Üstten (bir kat)', 'iso': '3B görünüm', 'side': 'Yandan (ön yüz)',
    'orient': 'Koli yönü', 'o_dik': 'Dik (normal)', 'o_w': 'Yan yatırılmış (genişlik yukarı)', 'o_l': 'Yan yatırılmış (uzunluk yukarı)', 'lim_h': 'yükseklik', 'lim_kg': 'ağırlık',
    'lim_kat': 'kat sınırı', 'err_dims': 'Koli ve palet ölçülerini girin.', 'err_small': 'Koli ölçüleri en az 20 mm olmalı.', 'err_h': 'Maksimum yükseklik palet + bir koli yüksekliğinden küçük.',
    'noFit': 'Koli bu palete sığmıyor.', 'save': 'Kaydet', 'saveChanges': 'Değişiklikleri kaydet', 'saveNew': 'Yeni kayıt olarak kaydet', 'newCalc': 'Yeni hesap', 'saved': 'Kayıtlı hesaplar',
    'share': 'Kimler görebilir', 'teams': 'Ekipler', 'shareNone': 'Sadece Ar-Ge', 'del': 'Sil', 'search': 'Ara: ürün, müşteri, not…',
    'noSaved': 'Kayıtlı hesap yok.', 'roHint': 'Sizinle paylaşılan kayıtları açabilirsiniz; değiştiremezsiniz.', 'pickSaved': 'Görmek için kayıtlı bir hesap seçin.', 'weightWarn': 'Ağırlık sınırı nedeniyle son kat eksik ya da kat sayısı azaltıldı.',
  },
  'en': {
    'title': 'Carton / pallet calculator', 'product': 'Product', 'prodName': 'Product code / name', 'customer': 'Customer', 'carton': 'Carton (mm)', 'len': 'Length', 'wid': 'Width', 'hei': 'Height',
    'gross': 'Gross kg', 'per': 'Units per carton', 'tilt': 'Carton may be laid on its side', 'pallet': 'Pallet', 'ptype': 'Pallet type', 'pLen': 'Length (cm)', 'pWid': 'Width (cm)',
    'pHei': 'Pallet height (cm)', 'pKg': 'Pallet weight (kg)', 'limits': 'Limits', 'maxH': 'Max. height incl. pallet (cm)', 'maxKg': 'Max. weight incl. pallet (kg)',
    'over': 'Overhang (mm)', 'maxLayers': 'Max. layers', 'sheet': 'Layer pad (mm)', 'sheetMode': 'Layer pad position', 'sm_alt': 'Under every layer', 'sm_ara': 'Between layers only',
    'sm_ust': 'Between layers + top', 'note': 'Note', 'perLayer': 'Cartons per layer', 'layers': 'Layers', 'total': 'Total cartons', 'totH': 'Total height', 'totKg': 'Total weight',
    'areaCard': 'Area usage', 'inclPal': 'incl. pallet', 'units': 'units', 'limit': 'limit', 'top': 'Top view (one layer)', 'iso': '3D view', 'side': 'Side view (front)',
    'orient': 'Carton orientation', 'o_dik': 'Upright', 'o_w': 'On its side (width up)', 'o_l': 'On its end (length up)', 'lim_h': 'height', 'lim_kg': 'weight', 'lim_kat': 'layer limit',
    'err_dims': 'Enter carton and pallet dimensions.', 'err_small': 'Carton dimensions must be at least 20 mm.', 'err_h': 'Max. height is lower than pallet + one carton.',
    'noFit': 'The carton does not fit on this pallet.', 'save': 'Save', 'saveChanges': 'Save changes', 'saveNew': 'Save as new', 'newCalc': 'New calculation', 'saved': 'Saved calculations',
    'share': 'Who can see', 'teams': 'Teams', 'shareNone': 'R&D only', 'del': 'Delete', 'search': 'Search: product, customer, note…',
    'noSaved': 'No saved calculations.', 'roHint': 'You can open records shared with you; you cannot change them.', 'pickSaved': 'Pick a saved calculation to view it.', 'weightWarn': 'Last layer is partial or layers were reduced because of the weight limit.',
  },
};
String kpLang = 'tr';
String kt(String k) => kKpT[kpLang]?[k] ?? kKpT['tr']?[k] ?? k;
String kpCmTxt(num mm) {
  final v = (mm / 10 * 10).round() / 10;
  final s = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  return kpLang == 'en' ? s : s.replaceAll('.', ',');
}

String kpNum(num v) {
  final s = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  return kpLang == 'en' ? s : s.replaceAll('.', ',');
}

const Map<String, List<dynamic>> kKpPallets = {
  'euro': ['Euro palet (EPAL)', 'Euro pallet (EPAL)', 1200, 800, 144, 25],
  'endustri': ['Endüstriyel / ISO palet', 'Industrial / ISO pallet', 1200, 1000, 144, 30],
  'amerikan': ['Amerikan palet', 'US pallet', 1219, 1016, 140, 30],
  'yarim': ['Yarım Euro palet', 'Half Euro pallet', 800, 600, 144, 12],
  'ozel': ['Özel ölçü', 'Custom size', 1200, 800, 150, 25],
};
String kpPalName(String k) => (kKpPallets[k] ?? kKpPallets['ozel']!)[kpLang == 'en' ? 1 : 0] as String;

// ---- Çizimler
class _KpTopPainter extends CustomPainter {
  final KpRes r;
  final KpOpt o;
  _KpTopPainter(this.r, this.o);
  @override
  void paint(Canvas canvas, Size size) {
    const pad = 14.0;
    final s = math.min((size.width - 2 * pad) / r.X, (size.height - 2 * pad) / r.Y);
    final ox = (size.width - r.X * s) / 2, oy = (size.height - r.Y * s) / 2;
    canvas.drawRect(Rect.fromLTWH(ox + r.over * s, oy + r.over * s, r.pL * s, r.pW * s), Paint()..color = const Color(0xFFC8A27A));
    final stroke = Paint()
      ..color = const Color(0xFF5C3A12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final rects = o.lay.rects.length > 1500 ? const <KpRect>[] : o.lay.rects;
    for (var i = 0; i < rects.length; i++) {
      final b = rects[i];
      final rr = Rect.fromLTWH(ox + b.x * s, oy + b.y * s, b.w * s, b.d * s);
      canvas.drawRect(rr, Paint()..color = b.r ? const Color(0xFFF59F00) : const Color(0xFFE8A15B));
      canvas.drawRect(rr, stroke);
      if (rects.length <= 120 && rr.width > 14) {
        final tp = TextPainter(text: TextSpan(text: '${i + 1}', style: const TextStyle(color: Color(0xFF3B2206), fontSize: 10)), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, rr.center - Offset(tp.width / 2, tp.height / 2));
      }
    }
    final tp = TextPainter(text: TextSpan(text: '${kpCmTxt(r.pL)} × ${kpCmTxt(r.pW)} cm', style: const TextStyle(color: kMuted, fontSize: 10)), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, Offset(ox, math.max(0, oy - 13)));
  }

  @override
  bool shouldRepaint(covariant _KpTopPainter old) => true;
}

class _KpIsoPainter extends CustomPainter {
  final KpRes r;
  final KpOpt o;
  _KpIsoPainter(this.r, this.o);
  @override
  void paint(Canvas canvas, Size size) {
    final items = <List<dynamic>>[]; // x, y, z, w, d, h, tip(0 koli,1 döndürülmüş,2 palet,3 ara karton)
    items.add([r.over.toDouble(), r.over.toDouble(), 0.0, r.pL.toDouble(), r.pW.toDouble(), r.pH.toDouble(), 2]);
    var mx = double.infinity, my = double.infinity, mX = 0.0, mY = 0.0;
    for (final b in o.lay.rects) {
      mx = math.min(mx, b.x.toDouble());
      my = math.min(my, b.y.toDouble());
      mX = math.max(mX, (b.x + b.w).toDouble());
      mY = math.max(mY, (b.y + b.d).toDouble());
    }
    if (o.total > 1200) {
      for (var k = 0; k < o.usedLayers; k++) {
        items.add([mx, my, o.zs[k], mX - mx, mY - my, o.h.toDouble(), 0]);
      }
    } else {
      for (var k = 0; k < o.usedLayers; k++) {
        final cnt = k < o.fullLayers ? o.lay.rects.length : o.rest;
        for (final b in o.lay.rects.take(cnt)) {
          items.add([b.x.toDouble(), b.y.toDouble(), o.zs[k], b.w.toDouble(), b.d.toDouble(), o.h.toDouble(), b.r ? 1 : 0]);
        }
      }
    }
    if (o.sz.isNotEmpty && o.lay.rects.isNotEmpty) {
      const m = 12.0;
      final sx = math.min(mx, r.over.toDouble()) - m, sy = math.min(my, r.over.toDouble()) - m;
      final sX = math.max(mX, (r.over + r.pL).toDouble()) + m, sY = math.max(mY, (r.over + r.pW).toDouble()) + m;
      for (final z in o.sz) {
        items.add([sx, sy, z, sX - sx, sY - sy, math.max(o.sheetT, 6.0), 3]);
      }
    }
    items.sort((p, q) {
      final c = (p[2] as double).compareTo(q[2] as double);
      return c != 0 ? c : ((p[0] as double) + (p[1] as double)).compareTo((q[0] as double) + (q[1] as double));
    });
    const c30 = 0.8660254, s30 = 0.5;
    Offset pr(double x, double y, double z) => Offset((x - y) * c30, (x + y) * s30 - z);
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (final it in items) {
      final x = it[0] as double, y = it[1] as double, z = it[2] as double, w = it[3] as double, d = it[4] as double, h = it[5] as double;
      for (final p in [pr(x, y, z), pr(x + w, y + d, z + h), pr(x + w, y, z), pr(x, y + d, z + h), pr(x + w, y, z + h), pr(x, y + d, z)]) {
        minX = math.min(minX, p.dx);
        maxX = math.max(maxX, p.dx);
        minY = math.min(minY, p.dy);
        maxY = math.max(maxY, p.dy);
      }
    }
    // çizim alanın yaklaşık %70'i (kenarlar net kalsın)
    final s = 0.7 * math.min(size.width / math.max(1, maxX - minX), size.height / math.max(1, maxY - minY));
    final ox = (size.width - (maxX - minX) * s) / 2, oy = (size.height - (maxY - minY) * s) / 2;
    Offset tr(double x, double y, double z) {
      final p = pr(x, y, z);
      return Offset((p.dx - minX) * s + ox, (p.dy - minY) * s + oy);
    }

    final edge = Paint()
      ..color = const Color(0xFF3B2206)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeJoin = StrokeJoin.round;
    void poly(List<Offset> ps, Color c) {
      final path = Path()..addPolygon(ps, true);
      canvas.drawPath(path, Paint()..color = c);
      canvas.drawPath(path, edge);
    }

    for (final it in items) {
      final x = it[0] as double, y = it[1] as double, z = it[2] as double, w = it[3] as double, d = it[4] as double, h = it[5] as double, k = it[6] as int;
      final top = [const Color(0xFFF2B77C), const Color(0xFFFFC94D), const Color(0xFFB58A5C), const Color(0xFF8E8676)][k];
      final left = [const Color(0xFFD89157), const Color(0xFFD9A22B), const Color(0xFF8C6239), const Color(0xFF5E5748)][k];
      final right = [const Color(0xFFE5A36A), const Color(0xFFE8B53C), const Color(0xFFA47549), const Color(0xFF6E6656)][k];
      poly([tr(x, y + d, z), tr(x + w, y + d, z), tr(x + w, y + d, z + h), tr(x, y + d, z + h)], left);
      poly([tr(x + w, y, z), tr(x + w, y + d, z), tr(x + w, y + d, z + h), tr(x + w, y, z + h)], right);
      poly([tr(x, y, z + h), tr(x + w, y, z + h), tr(x + w, y + d, z + h), tr(x, y + d, z + h)], top);
    }
  }

  @override
  bool shouldRepaint(covariant _KpIsoPainter old) => true;
}

class _KpSidePainter extends CustomPainter {
  final KpRes r;
  final KpOpt o;
  _KpSidePainter(this.r, this.o);
  @override
  void paint(Canvas canvas, Size size) {
    const pad = 14.0;
    final totalH = math.max(o.height, 1.0);
    final s = math.min((size.width - 2 * pad) / r.X, (size.height - 2 * pad - 14) / totalH);
    final ox = (size.width - r.X * s) / 2, base = size.height - pad;
    canvas.drawRect(Rect.fromLTWH(ox + r.over * s, base - r.pH * s, r.pL * s, r.pH * s), Paint()..color = const Color(0xFFB58A5C));
    final minY = o.lay.rects.isEmpty ? 0 : o.lay.rects.map((b) => b.y).reduce(math.min);
    final front = o.lay.rects.where((b) => b.y == minY).toList();
    final stroke = Paint()
      ..color = const Color(0xFF5C3A12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final many = front.length * o.usedLayers > 1500;
    for (var k = 0; k < o.usedLayers; k++) {
      final y0 = base - (o.zs[k] + o.h) * s;
      final list = many
          ? <KpRect>[if (front.isNotEmpty) KpRect(front.first.x, 0, front.map((b) => b.x + b.w).reduce(math.max) - front.first.x, 0, false)]
          : (k < o.fullLayers ? front : front.take(math.min(front.length, o.rest)).toList());
      for (final b in list) {
        final rr = Rect.fromLTWH(ox + b.x * s, y0, b.w * s, o.h * s);
        canvas.drawRect(rr, Paint()..color = b.r ? const Color(0xFFFFC94D) : const Color(0xFFE8A15B));
        canvas.drawRect(rr, stroke);
      }
    }
    if (o.sz.isNotEmpty && front.isNotEmpty) {
      final x0 = ox + math.min(front.first.x, r.over) * s - 4, x1 = ox + math.max(front.map((b) => b.x + b.w).reduce(math.max), r.over + r.pL) * s + 4, th = math.max(o.sheetT * s, 3.0);
      for (final z in o.sz) {
        canvas.drawRect(Rect.fromLTWH(x0, base - (z + o.sheetT) * s - (th - o.sheetT * s) / 2, x1 - x0, th), Paint()..color = const Color(0xFF5E5748));
      }
    }
    final tp = TextPainter(text: TextSpan(text: '${kpCmTxt(totalH)} cm', style: const TextStyle(color: kMuted, fontSize: 11)), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, Offset(ox + r.X * s - tp.width, math.max(0, base - totalH * s - 15)));
  }

  @override
  bool shouldRepaint(covariant _KpSidePainter old) => true;
}

// ---- Ekran
class KoliPaletPage extends StatefulWidget {
  final AppUser me;
  const KoliPaletPage({super.key, required this.me});
  @override
  State<KoliPaletPage> createState() => _KoliPaletPageState();
}

class _KoliPaletPageState extends State<KoliPaletPage> {
  static const _cmKeys = ['pL', 'pW', 'pH', 'maxH'];
  static const _fields = ['name', 'customer', 'bL', 'bW', 'bH', 'bKg', 'per', 'pL', 'pW', 'pH', 'pKg', 'maxH', 'maxKg', 'over', 'maxLayers', 'sheet', 'note'];
  final Map<String, TextEditingController> _c = {for (final k in _fields) k: TextEditingController()};
  String _pal = 'euro', _sheetMode = 'alt';
  bool _tilt = false;
  List<Map<String, dynamic>> _teams = [];
  List<AppUser> _users = [];
  Map<String, bool> _vis = {};
  String? _editId;
  String _editOwner = '';
  KpRes? _res;
  Timer? _deb;
  final Map<String, List<QueryDocumentSnapshot<Map<String, dynamic>>>> _lists = {};
  final List<StreamSubscription> _subs = [];

  bool get _ro => !widget.me.can('kolipalet', 'gir');

  @override
  void initState() {
    super.initState();
    _reset();
    final me = widget.me, col = db.collection('koliPalet');
    void put(String k, QuerySnapshot<Map<String, dynamic>> s) {
      _lists[k] = s.docs;
      if (mounted) setState(() {});
    }

    if (!_ro) {
      _subs.add(col.snapshots().listen((s) => put('all', s), onError: (_) {}));
      _subs.add(db.collection('config').doc('kpTeams').snapshots().listen((d) {
        final t = d.data()?['teams'];
        _teams = t is List ? t.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
        if (mounted) setState(() {});
      }, onError: (_) {}));
      _subs.add(db.collection('users').snapshots().listen((s) {
        _users = s.docs.map((d) => AppUser.fromDoc(d)).toList();
        if (mounted) setState(() {});
      }, onError: (_) {}));
    } else {
      _subs.add(col.where('vis.${me.uid}', isEqualTo: true).snapshots().listen((s) => put('vis', s), onError: (_) {}));
    }
    for (final k in _fields) {
      _c[k]!.addListener(() {
        if (k == 'name' || k == 'customer' || k == 'note') return;
        _deb?.cancel();
        _deb = Timer(const Duration(milliseconds: 300), _calc);
      });
    }
  }

  @override
  void dispose() {
    _deb?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> get _saved {
    final m = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
    for (final l in _lists.values) {
      for (final d in l) {
        m[d.id] = d;
      }
    }
    final out = m.values.toList()
      ..sort((a, b) => (tsToDate(b.data()['updatedAt'] ?? b.data()['createdAt']) ?? DateTime(2000)).compareTo(tsToDate(a.data()['updatedAt'] ?? a.data()['createdAt']) ?? DateTime(2000)));
    return out;
  }

  void _setVals(Map<String, dynamic> x) {
    for (final k in _fields) {
      final v = x[k];
      if (_cmKeys.contains(k)) {
        _c[k]!.text = v == null || v.toString().isEmpty ? '' : kpCmTxt(_kn(v));
      } else {
        _c[k]!.text = v == null ? '' : v.toString();
      }
    }
    _pal = (x['pal'] ?? 'euro').toString();
    _sheetMode = (x['sheetMode'] ?? 'alt').toString();
    _tilt = x['tilt'] == true;
    _vis = x['vis'] is Map ? (x['vis'] as Map).map((k, v) => MapEntry(k.toString(), v == true)) : {};
  }

  void _reset() {
    _editId = null;
    _editOwner = '';
    _setVals({'pal': 'euro', 'pL': 1200, 'pW': 800, 'pH': 144, 'pKg': 25, 'maxH': 1800, 'maxKg': 1000, 'over': 0, 'sheet': 3, 'sheetMode': 'alt'});
    _calc();
  }

  Map<String, dynamic> _vals() {
    final m = <String, dynamic>{};
    for (final k in _fields) {
      final t = _c[k]!.text.trim();
      if (_cmKeys.contains(k)) {
        m[k] = t.isEmpty ? '' : (_kn(t) * 10).round();
      } else if (k == 'name' || k == 'customer' || k == 'note') {
        m[k] = t;
      } else {
        m[k] = t.isEmpty ? '' : _kn(t);
      }
    }
    m['pal'] = _pal;
    m['sheetMode'] = _sheetMode;
    m['tilt'] = _tilt;
    return m;
  }

  void _calc() {
    if (!mounted) return;
    setState(() => _res = kpCalc(_vals()));
  }

  Future<void> _save(bool asNew) async {
    final v = _vals();
    if ((v['name'] as String).isEmpty) {
      toast(kpLang == 'en' ? 'Enter a product code / name' : 'Ürün kodu / adı yazın.');
      return;
    }
    final r = _res;
    if (r == null || r.err.isNotEmpty || r.best == null) {
      toast(kt('err_dims'));
      return;
    }
    final o = r.best!;
    final data = <String, dynamic>{
      ...v,
      'vis': _vis..removeWhere((k, val) => !val),
      'allViewers': false,
      'result': {
        'orient': kKpT['tr']![o.key],
        'orientKey': o.key,
        'perLayer': o.perLayer,
        'layers': o.usedLayers,
        'total': o.total,
        'units': o.units,
        'height': o.height,
        'weight': (o.weight * 10).round() / 10,
        'area': (o.area * 10).round() / 10,
      },
      'updatedAt': Timestamp.now(),
      'updatedBy': widget.me.name,
    };
    try {
      if (_editId != null && !asNew) {
        await db.collection('koliPalet').doc(_editId).update(data);
      } else {
        final ref = await db.collection('koliPalet').add({...data, 'createdAt': Timestamp.now(), 'createdBy': widget.me.name, 'createdByUid': widget.me.uid});
        _editId = ref.id;
        _editOwner = widget.me.uid;
      }
      toast(kpLang == 'en' ? 'Saved' : 'Hesap kaydedildi');
      if (mounted) setState(() {});
    } catch (e) {
      toast('Kaydedilemedi: $e');
    }
  }

  bool _canDel(Map<String, dynamic> x) => widget.me.isAdmin || widget.me.can('kolipalet', 'yonet') || (!_ro && x['createdByUid'] == widget.me.uid);

  // paylaşılabilecek kişiler: Ar-Ge (Girer) ve admin zaten hepsini görür
  List<AppUser> get _pickUsers => _users.where((u) => u.role != 'bekliyor' && !u.isAdmin && !u.can('kolipalet', 'gir')).toList()..sort((a, b) => a.name.compareTo(b.name));

  List<String> _members(Map<String, dynamic> t) => t['members'] is List ? (t['members'] as List).map((e) => e.toString()).toList() : <String>[];

  Future<void> _share() async {
    final us = _pickUsers, byId = {for (final u in us) u.uid: u};
    final teams = [
      for (final t in _teams)
        if (_members(t).any(byId.containsKey)) {'name': (t['name'] ?? '').toString(), 'members': _members(t).where(byId.containsKey).toList()}
    ];
    final inTeam = {for (final t in teams) ...(t['members'] as List<String>)};
    final others = us.where((u) => !inTeam.contains(u.uid)).toList();
    final sel = {for (final e in _vis.entries) if (e.value && byId.containsKey(e.key)) e.key};
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(builder: (d, setS) {
        Widget person(AppUser u, bool ind) => CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.only(left: ind ? 28 : 0),
              value: sel.contains(u.uid),
              title: Text(u.name),
              subtitle: Text(u.roleLabel, style: const TextStyle(fontSize: 11)),
              onChanged: (v) => setS(() => v == true ? sel.add(u.uid) : sel.remove(u.uid)),
            );
        return AlertDialog(
          title: Text(kt('share')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                    kpLang == 'en'
                        ? 'Selecting a team ticks all its members; untick anyone who should not see it. If nobody is selected only R&D and admins see the record.'
                        : 'Ekip seçince ekibin herkesi işaretlenir; görmesini istemediğiniz kişinin işaretini kaldırın. Kimse seçilmezse kayıt sadece Ar-Ge ve admin tarafından görülür.',
                    style: const TextStyle(color: kMuted, fontSize: 12)),
                for (final t in teams)
                  Builder(builder: (_) {
                    final m = t['members'] as List<String>, n = m.where(sel.contains).length;
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CheckboxListTile(
                        dense: true,
                        tristate: true,
                        contentPadding: EdgeInsets.zero,
                        value: n == m.length ? true : (n == 0 ? false : null),
                        title: Text('👥 ${t['name']}  ($n/${m.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
                        onChanged: (_) => setS(() => n == m.length ? sel.removeAll(m) : sel.addAll(m)),
                      ),
                      for (final id in m) person(byId[id]!, true),
                    ]);
                  }),
                if (others.isNotEmpty && teams.isNotEmpty)
                  Padding(padding: const EdgeInsets.only(top: 8), child: Text(kpLang == 'en' ? 'Other people' : 'Diğer kişiler', style: const TextStyle(color: kMuted, fontWeight: FontWeight.w800, fontSize: 12))),
                for (final u in others) person(u, false),
                if (us.isEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Seçilebilecek kullanıcı yok.', style: TextStyle(color: kMuted))),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => setS(sel.clear), child: Text(kpLang == 'en' ? 'Clear' : 'Hiç kimse')),
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Tamam')),
          ],
        );
      }),
    );
    if (ok != true) return;
    setState(() => _vis = {for (final id in sel) id: true});
    if (_editId != null) toast(kpLang == 'en' ? 'Press Save to apply sharing' : 'Paylaşımın geçerli olması için Kaydet\'e basın.');
  }

  String _shareText(Map<String, dynamic> x) {
    final ids = x['vis'] is Map ? (x['vis'] as Map).entries.where((e) => e.value == true).map((e) => e.key.toString()).toSet() : <String>{};
    if (ids.isEmpty) return kt('shareNone');
    final parts = <String>[], cov = <String>{};
    for (final t in _teams) {
      final m = _members(t), inn = m.where(ids.contains).toList();
      if (inn.isEmpty) continue;
      cov.addAll(inn);
      parts.add(inn.length == m.length ? '${t['name']}' : '${t['name']} (${inn.length}/${m.length})');
    }
    final rest = ids.where((u) => !cov.contains(u)).length;
    if (rest > 0) parts.add('${parts.isEmpty ? '' : '+'}$rest ${kpLang == 'en' ? 'people' : 'kişi'}');
    return parts.join(', ');
  }

  // Ekipler: panel içinden (Ar-Ge / admin) yönetilir · config/kpTeams
  Future<void> _saveTeams(List<Map<String, dynamic>> teams) async {
    try {
      await db.collection('config').doc('kpTeams').set({'teams': teams, 'updatedAt': Timestamp.now(), 'updatedBy': widget.me.name});
      toast(kpLang == 'en' ? 'Teams saved' : 'Ekipler kaydedildi');
    } catch (e) {
      toast('Kaydedilemedi: $e');
    }
  }

  Future<void> _editTeam(int? idx) async {
    final teams = [for (final t in _teams) {...t, 'members': _members(t)}];
    final t = idx == null ? <String, dynamic>{'id': 't${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}', 'name': '', 'members': <String>[]} : teams[idx];
    final name = TextEditingController(text: (t['name'] ?? '').toString());
    final sel = {..._members(t)};
    final us = _pickUsers;
    final res = await showDialog<String>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setS) => AlertDialog(
          title: Text(idx == null ? (kpLang == 'en' ? 'New team' : 'Yeni ekip') : (kpLang == 'en' ? 'Edit team' : 'Ekibi düzenle')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: name, decoration: InputDecoration(labelText: kpLang == 'en' ? 'Team name' : 'Ekip adı (ör. İhracat ekibi)')),
                const SizedBox(height: 8),
                for (final u in us)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: sel.contains(u.uid),
                    title: Text(u.name),
                    subtitle: Text(u.roleLabel, style: const TextStyle(fontSize: 11)),
                    onChanged: (v) => setS(() => v == true ? sel.add(u.uid) : sel.remove(u.uid)),
                  ),
              ]),
            ),
          ),
          actions: [
            if (idx != null) TextButton(onPressed: () => Navigator.pop(d, 'del'), child: Text(kpLang == 'en' ? 'Delete team' : 'Ekibi sil', style: const TextStyle(color: Color(0xFFC92A2A)))),
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(d, 'ok'), child: const Text('Kaydet')),
          ],
        ),
      ),
    );
    if (res == null) return;
    if (res == 'del') {
      if (!mounted || !await confirm(context, kpLang == 'en' ? 'Delete team?' : 'Ekip silinsin mi?', kpLang == 'en' ? 'Records already shared stay shared.' : 'Daha önce paylaşılmış kayıtlar paylaşılmış kalır.', kt('del'))) return;
      teams.removeAt(idx!);
    } else {
      if (name.text.trim().isEmpty) {
        toast(kpLang == 'en' ? 'Enter a team name' : 'Ekip adı yazın.');
        return;
      }
      t['name'] = name.text.trim();
      t['members'] = sel.toList();
      if (idx == null) teams.add(t);
    }
    await _saveTeams(teams);
  }

  void _teamsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) {
        final byId = {for (final u in _users) u.uid: u.name};
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('👥 ${kt('teams')}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              const SizedBox(height: 4),
              Text(kpLang == 'en' ? 'Pick a team in “Who can see”, then untick anyone you like.' : 'Kayıtta “Kimler görebilir”den ekibi seçip istemediğiniz kişinin işaretini kaldırırsınız.',
                  style: const TextStyle(color: kMuted, fontSize: 12)),
              const SizedBox(height: 8),
              if (_teams.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(kpLang == 'en' ? 'No teams yet.' : 'Henüz ekip yok.', style: const TextStyle(color: kMuted))),
              for (var i = 0; i < _teams.length; i++)
                Card(
                  child: ListTile(
                    title: Text('${_teams[i]['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(_members(_teams[i]).map((id) => byId[id] ?? '?').join(', ')),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () {
                      Navigator.pop(c);
                      _editTeam(i);
                    },
                  ),
                ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: kOrange),
                onPressed: () {
                  Navigator.pop(c);
                  _editTeam(null);
                },
                icon: const Icon(Icons.group_add_outlined),
                label: Text(kpLang == 'en' ? 'New team' : 'Yeni ekip'),
              ),
            ]),
          ),
        );
      },
    );
  }

  void _openSaved() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => _KpSavedSheet(
        docs: _saved,
        canDel: _canDel,
        shareText: _shareText,
        onPick: (d) {
          Navigator.pop(c);
          setState(() {
            _setVals(d.data());
            _editId = d.id;
            _editOwner = (d.data()['createdByUid'] ?? '').toString();
          });
          _calc();
        },
        onDelete: (d) async {
          if (!await confirm(c, kpLang == 'en' ? 'Delete this calculation?' : 'Hesap silinsin mi?', (d.data()['name'] ?? '').toString(), kt('del'))) return;
          try {
            await db.collection('koliPalet').doc(d.id).delete();
            if (_editId == d.id) _editId = null;
            toast(kpLang == 'en' ? 'Deleted' : 'Silindi');
            if (c.mounted) Navigator.pop(c);
          } catch (e) {
            toast('Silinemedi: $e');
          }
        },
      ),
    );
  }

  Widget _in(String k, String label) => TextField(
        controller: _c[k],
        enabled: !_ro,
        keyboardType: (k == 'name' || k == 'customer' || k == 'note') ? TextInputType.text : const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, isDense: true),
      );

  Widget _row(List<Widget> ws) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < ws.length; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: ws[i])]
        ]),
      );

  Widget _h(String t) => Padding(padding: const EdgeInsets.only(top: 10, bottom: 2), child: Text(t.toUpperCase(), style: const TextStyle(fontSize: 11, letterSpacing: .6, color: kMuted, fontWeight: FontWeight.w800)));

  Widget _form() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_ro)
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: const Color(0xFFFFF9DB), borderRadius: BorderRadius.circular(8)),
          child: Text(kt('roHint'), style: const TextStyle(fontSize: 12)),
        ),
      _h(kt('product')),
      _row([_in('name', kt('prodName')), _in('customer', kt('customer'))]),
      _h(kt('carton')),
      _row([_in('bL', kt('len')), _in('bW', kt('wid')), _in('bH', kt('hei'))]),
      _row([_in('bKg', kt('gross')), _in('per', kt('per'))]),
      CheckboxListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        value: _tilt,
        title: Text(kt('tilt')),
        onChanged: _ro ? null : (v) {
          _tilt = v == true;
          _calc();
        },
      ),
      _h(kt('pallet')),
      DropdownButtonFormField<String>(
        value: kKpPallets.containsKey(_pal) ? _pal : 'ozel',
        isExpanded: true,
        decoration: InputDecoration(labelText: kt('ptype'), isDense: true),
        items: [
          for (final e in kKpPallets.entries)
            DropdownMenuItem(value: e.key, child: Text('${kpPalName(e.key)}${e.key == 'ozel' ? '' : ' · ${kpCmTxt(e.value[2] as int)}×${kpCmTxt(e.value[3] as int)} cm'}')),
        ],
        onChanged: _ro
            ? null
            : (v) {
                _pal = v ?? 'euro';
                if (_pal != 'ozel') {
                  final p = kKpPallets[_pal]!;
                  _c['pL']!.text = kpCmTxt(p[2] as int);
                  _c['pW']!.text = kpCmTxt(p[3] as int);
                  _c['pH']!.text = kpCmTxt(p[4] as int);
                  _c['pKg']!.text = '${p[5]}';
                }
                _calc();
              },
      ),
      const SizedBox(height: 6),
      _row([_in('pL', kt('pLen')), _in('pW', kt('pWid'))]),
      _row([_in('pH', kt('pHei')), _in('pKg', kt('pKg'))]),
      _h(kt('limits')),
      _row([_in('maxH', kt('maxH')), _in('maxKg', kt('maxKg'))]),
      _row([_in('over', kt('over')), _in('maxLayers', kt('maxLayers'))]),
      _row([
        _in('sheet', kt('sheet')),
        DropdownButtonFormField<String>(
          value: _sheetMode,
          isExpanded: true,
          decoration: InputDecoration(labelText: kt('sheetMode'), isDense: true),
          items: [for (final m in ['alt', 'ara', 'ust']) DropdownMenuItem(value: m, child: Text(kt('sm_$m')))],
          onChanged: _ro
              ? null
              : (v) {
                  _sheetMode = v ?? 'alt';
                  _calc();
                },
        ),
      ]),
      _in('note', kt('note')),
      const SizedBox(height: 8),
      if (!_ro) ...[
        OutlinedButton.icon(onPressed: _share, icon: const Icon(Icons.visibility_outlined, size: 18), label: Text('${kt('share')}: ${_shareText({'vis': _vis})}')),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          FilledButton(style: FilledButton.styleFrom(backgroundColor: kOrange), onPressed: () => _save(false), child: Text(_editId != null ? kt('saveChanges') : kt('save'))),
          if (_editId != null) OutlinedButton(onPressed: () => _save(true), child: Text(kt('saveNew'))),
        ]),
      ] else
        Text('${kt('share')}: ${_shareText({'vis': _vis})}', style: const TextStyle(color: kMuted, fontSize: 12)),
    ]);
  }

  Widget _card(String l, String v, String sub) => Container(
        width: 150,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE3E6EA))),
        child: Column(children: [
          Text(l, style: const TextStyle(color: kMuted, fontSize: 11), textAlign: TextAlign.center),
          Text(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          if (sub.isNotEmpty) Text(sub, style: const TextStyle(color: kMuted, fontSize: 11), textAlign: TextAlign.center),
        ]),
      );

  Widget _draw(String title, CustomPainter p, double h) => Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE3E6EA))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          SizedBox(height: h, width: double.infinity, child: CustomPaint(painter: p)),
        ]),
      );

  Widget _results(bool wide) {
    final r = _res;
    if (_ro && _editId == null) return Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(kt('pickSaved'), style: const TextStyle(color: kMuted))));
    if (r == null) return const SizedBox.shrink();
    if (r.err.isNotEmpty) return Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(kt(r.err), style: const TextStyle(color: kMuted))));
    final o = r.best!;
    if (o.perLayer == 0) return Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(kt('noFit'))));
    final dh = wide ? 300.0 : 240.0;
    final draws = [
      _draw(kt('top'), _KpTopPainter(r, o), dh),
      _draw(kt('iso'), _KpIsoPainter(r, o), dh),
      _draw(kt('side'), _KpSidePainter(r, o), dh),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        _card(kt('perLayer'), '${o.perLayer}', kt(o.key)),
        _card(kt('layers'), '${o.usedLayers}', o.rest > 0 ? (kpLang == 'en' ? '${o.fullLayers} full + 1 partial (${o.rest})' : '${o.fullLayers} tam + 1 eksik (${o.rest})') : '${kt('limit')}: ${kt(o.limit)}'),
        _card(kt('total'), '${o.total}', o.units > 0 ? '${o.units} ${kt('units')}' : ''),
        _card(kt('totH'), '${kpCmTxt(o.height)} cm', '${kt('inclPal')}${o.nSheets > 0 ? ' · ${o.nSheets}×${kpNum(o.sheetT)} mm' : ''}'),
        _card(kt('totKg'), '${kpNum(o.weight)} kg', kt('inclPal')),
        _card(kt('areaCard'), '%${kpNum(o.area)}', kt('perLayer')),
      ]),
      if (o.limit == 'lim_kg') Padding(padding: const EdgeInsets.only(top: 6), child: Text(kt('weightWarn'), style: const TextStyle(color: Color(0xFFC92A2A), fontSize: 12))),
      const SizedBox(height: 10),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (var i = 0; i < 3; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: draws[i])]])
      else
        ...[for (final d in draws) Padding(padding: const EdgeInsets.only(bottom: 8), child: d)],
      if (r.opts.length > 1) ...[
        const SizedBox(height: 8),
        Text(kt('orient'), style: const TextStyle(fontWeight: FontWeight.w800)),
        for (final x in r.opts)
          Text('${kt(x.key)}${identical(x, o) ? ' ✓' : ''}: ${x.perLayer} × ${x.usedLayers} = ${x.total} · ${kpCmTxt(x.height)} cm · ${kt(x.limit)}',
              style: TextStyle(fontWeight: identical(x, o) ? FontWeight.w800 : FontWeight.w400, fontSize: 13)),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(kt('title')),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => kpLang = kpLang == 'tr' ? 'en' : 'tr');
              _calc();
            },
            child: Text(kpLang == 'tr' ? 'EN' : 'TR', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
          IconButton(tooltip: kt('saved'), onPressed: _openSaved, icon: Badge(label: Text('${_saved.length}'), child: const Icon(Icons.folder_open))),
          if (!_ro) IconButton(tooltip: kt('teams'), onPressed: _teamsSheet, icon: const Icon(Icons.groups_outlined)),
          if (!_ro) IconButton(tooltip: kt('newCalc'), onPressed: () => setState(_reset), icon: const Icon(Icons.note_add_outlined)),
        ],
      ),
      body: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 900;
        if (wide) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 360, child: ListView(padding: const EdgeInsets.all(12), children: [_form()])),
            Expanded(child: ListView(padding: const EdgeInsets.all(12), children: [_results(true)])),
          ]);
        }
        return ListView(padding: const EdgeInsets.all(12), children: [
          if (_editId != null) Text(_c['name']!.text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          _results(false),
          const SizedBox(height: 10),
          ExpansionTile(
            initiallyExpanded: !_ro && _editId == null,
            tilePadding: EdgeInsets.zero,
            title: Text('${kt('carton')} · ${kt('pallet')} · ${kt('limits')}', style: const TextStyle(fontWeight: FontWeight.w800)),
            children: [_form()],
          ),
        ]);
      }),
    );
  }
}

class _KpSavedSheet extends StatefulWidget {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
  final bool Function(Map<String, dynamic>) canDel;
  final String Function(Map<String, dynamic>) shareText;
  final void Function(QueryDocumentSnapshot<Map<String, dynamic>>) onPick;
  final Future<void> Function(QueryDocumentSnapshot<Map<String, dynamic>>) onDelete;
  const _KpSavedSheet({required this.docs, required this.canDel, required this.shareText, required this.onPick, required this.onDelete});
  @override
  State<_KpSavedSheet> createState() => _KpSavedSheetState();
}

class _KpSavedSheetState extends State<_KpSavedSheet> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = widget.docs.where((d) => q.isEmpty || [d.data()['name'], d.data()['customer'], d.data()['note'], d.data()['createdBy']].join(' ').toLowerCase().contains(q)).toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(children: [Expanded(child: Text('${kt('saved')} (${widget.docs.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)))]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: kt('search'), isDense: true), onChanged: (v) => setState(() => _q = v)),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(child: Text(kt('noSaved'), style: const TextStyle(color: kMuted)))
                : ListView(padding: const EdgeInsets.all(12), children: [
                    for (final d in list)
                      Builder(builder: (context) {
                        final x = d.data(), r = x['result'] is Map ? Map<String, dynamic>.from(x['result'] as Map) : <String, dynamic>{};
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            onTap: () => widget.onPick(d),
                            title: Text('${x['name'] ?? ''}${(x['customer'] ?? '').toString().isEmpty ? '' : ' · ${x['customer']}'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text(
                                '${x['bL']}×${x['bW']}×${x['bH']} mm · ${kpPalName((x['pal'] ?? 'euro').toString())}\n${r['perLayer'] ?? '-'} × ${r['layers'] ?? '-'} = ${r['total'] ?? '-'} · ${r['height'] != null ? '${kpCmTxt(_kn(r['height']))} cm' : ''} · ${widget.shareText(x)}'),
                            isThreeLine: true,
                            trailing: widget.canDel(x) ? IconButton(icon: const Icon(Icons.delete_outline, color: Color(0xFFC92A2A)), onPressed: () => widget.onDelete(d)) : null,
                          ),
                        );
                      }),
                  ]),
          ),
        ]),
      ),
    );
  }
}
