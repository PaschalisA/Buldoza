import 'dart:convert';
import 'dart:typed_data';

import 'package:barcode/barcode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/services/barcode_reader.dart';
import 'package:gymmane/services/local_store.dart';
import 'package:gymmane/state/fit_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Draws a barcode on a grey-to-white picture, optionally turned or blurred.
(int, int, Uint8List) _picture(Barcode type, String data,
    {int scale = 4, bool upsideDown = false, bool sideways = false, bool blur = false}) {
  final bars = type
      .make(data, width: 95.0 * scale, height: 200, drawText: false)
      .whereType<BarcodeBar>()
      .where((b) => b.black)
      .toList();
  const w = 800, h = 400;
  final left = (w - 95 * scale) / 2;
  final row = List<int>.generate(w, (x) {
    final at = x + 0.5 - left;
    final dark = bars.any((b) => at >= b.left && at < b.left + b.width);
    // Uneven light: the left side of the picture is dimmer.
    return dark ? 30 : 160 + x * 80 ~/ w;
  });
  final soft = blur
      ? List<int>.generate(w, (x) => (row[(x - 1).clamp(0, w - 1)] + row[x] + row[(x + 1).clamp(0, w - 1)]) ~/ 3)
      : row;
  final line = upsideDown ? soft.reversed.toList() : soft;
  final ow = sideways ? h : w, oh = sideways ? w : h;
  final out = Uint8List(ow * oh * 4);
  for (var y = 0; y < oh; y++) {
    for (var x = 0; x < ow; x++) {
      final along = sideways ? y : x, across = sideways ? x : y;
      final v = across >= 100 && across < 300 ? line[along] : 240;
      out.setAll((y * ow + x) * 4, [v, v, v, 255]);
    }
  }
  return (ow, oh, out);
}

String? _read((int, int, Uint8List) p) => decodeBarcode(p.$1, p.$2, p.$3);

void main() {
  const nutella = '3017624010701';

  test('reads EAN-13 upright, upside down, sideways and slightly blurred', () {
    expect(_read(_picture(Barcode.ean13(), nutella)), nutella);
    expect(_read(_picture(Barcode.ean13(), nutella, upsideDown: true)), nutella);
    expect(_read(_picture(Barcode.ean13(), nutella, sideways: true)), nutella);
    expect(_read(_picture(Barcode.ean13(), nutella, blur: true)), nutella);
  });

  test('reads other numbers and EAN-8', () {
    for (final code in ['9310072011691', '5000159484695', '4006381333931', '9421901234567']) {
      final whole = validBarcode(code) ? code : null;
      if (whole != null) expect(_read(_picture(Barcode.ean13(), whole)), whole);
    }
    expect(_read(_picture(Barcode.ean8(), '96385074', scale: 6)), '96385074');
  });

  test('a blank picture has no barcode', () {
    expect(decodeBarcode(200, 100, Uint8List(200 * 100 * 4)), isNull);
  });

  test('check digit', () {
    expect(validBarcode(nutella), isTrue);
    expect(validBarcode('3017624010702'), isFalse);
    expect(validBarcode('abc'), isFalse);
  });

  test('a remembered barcode finds its food, survives a save and load, and goes with it', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Store.instance.init();
    final food = fit.saveFood(name: 'Spread', grams: 15);
    fit.rememberBarcode('036000291452', food.id);
    expect(fit.foodForBarcode('0036000291452')?.id, food.id);
    final saved = jsonDecode(jsonEncode(fit.nutritionJson())) as Map<String, dynamic>;
    fit.loadNutrition(saved);
    expect(fit.foodForBarcode('036000291452')?.name, 'Spread');
    fit.deleteFood(food.id);
    expect(fit.foodForBarcode('036000291452'), isNull);
  });
}
