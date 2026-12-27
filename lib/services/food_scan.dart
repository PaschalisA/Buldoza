import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'barcode_reader.dart';
import 'meal_ai.dart';

const kScanHint = 'Photograph a barcode. Looked up online at Open Food Facts';
const kScanSource = 'Data from Open Food Facts (ODbL). Check it against the label.';
const kScanUnreadable = "Couldn't read the barcode";
const kScanUnreadableHint = 'Fill the frame, hold it flat and avoid glare, or type the number.';
const kScanNotFound = 'No nutrition data for this product';
const kScanOffline = "Couldn't reach Open Food Facts";
const kScanEnterTitle = 'Barcode number';
const kScanEnterAction = 'Look up';

/// Reads the barcode in a photo, or null if there is none it can make out.
Future<String?> readBarcodeFromFile(String path) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(await File(path).readAsBytes());
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final long = descriptor.width > descriptor.height ? descriptor.width : descriptor.height;
    final sides = <int>{for (final s in const [1600, 2400, 1000]) s < long ? s : long};
    for (final side in sides) {
      final codec = await descriptor.instantiateCodec(
        targetWidth: (descriptor.width * side / long).round(),
        targetHeight: (descriptor.height * side / long).round(),
      );
      final image = (await codec.getNextFrame()).image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = image.width, h = image.height;
      image.dispose();
      codec.dispose();
      if (data == null) continue;
      final found = await _decodeAway(w, h, data.buffer.asUint8List());
      if (found != null) return found;
    }
  } catch (_) {
  } finally {
    descriptor?.dispose();
    buffer?.dispose();
  }
  return null;
}

Future<String?> _decodeAway(int w, int h, Uint8List rgba) => Isolate.run(() => decodeBarcode(w, h, rgba));

/// Looks a barcode up. Only the number is sent. Returns null if the product is
/// unknown or has no nutrition data; throws if the service cannot be reached.
Future<AiFoodPick?> lookUpBarcode(String code) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final url = Uri.https('world.openfoodfacts.org', '/api/v2/product/$code.json', {
      'fields': 'product_name,brands,serving_size,serving_quantity,product_quantity_unit,nutriments',
    });
    final request = await client.getUrl(url);
    request.headers.set(HttpHeaders.userAgentHeader, 'Buldoza/2.9 (https://github.com/PaschalisA/Buldoza)');
    final response = await request.close().timeout(const Duration(seconds: 15));
    final body = await utf8.decodeStream(response).timeout(const Duration(seconds: 15));
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) throw HttpException('status ${response.statusCode}');
    return foodFromOpenFoodFacts(jsonDecode(body));
  } finally {
    client.close(force: true);
  }
}

double? _number(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);

/// Values are per 100 g or ml. Open Food Facts gives minerals in grams; the app
/// keeps them in milligrams.
AiFoodPick? foodFromOpenFoodFacts(Object? json) {
  final product = json is Map ? json['product'] : null;
  if (product is! Map) return null;
  final n = product['nutriments'];
  if (n is! Map) return null;
  double? per(String key, [double scale = 1]) {
    final v = _number(n['${key}_100g']);
    return v == null || v < 0 ? null : v * scale;
  }

  final kj = per('energy');
  final kcal = per('energy-kcal') ?? (kj == null ? null : kj / 4.184);
  final protein = per('proteins'), carbs = per('carbohydrates'), fat = per('fat');
  if (kcal == null && protein == null && carbs == null && fat == null) return null;

  final name = '${product['product_name'] ?? ''}'.trim();
  final brand = '${product['brands'] ?? ''}'.split(',').first.trim();
  final grams = _number(product['serving_quantity']);
  final food = AiFood(
    name: [name, if (brand.isNotEmpty && !name.toLowerCase().contains(brand.toLowerCase())) brand]
        .where((s) => s.isNotEmpty)
        .join(', '),
    grams: grams != null && grams > 0 && grams <= 5000 ? grams : 100,
    per100: true,
    kcal: kcal,
    protein: protein,
    carbs: carbs,
    fat: fat,
    fiber: per('fiber'),
    sugar: per('sugars'),
    sodium: per('sodium', 1000),
    chol: per('cholesterol', 1000),
    sat: per('saturated-fat'),
    trans: per('trans-fat'),
    mono: per('monounsaturated-fat'),
    poly: per('polyunsaturated-fat'),
    iron: per('iron', 1000),
    potassium: per('potassium', 1000),
  );
  return AiFoodPick(
    food,
    serving: '${product['serving_size'] ?? ''}'.trim(),
    liquid: '${product['product_quantity_unit'] ?? ''}'.toLowerCase() == 'ml',
  );
}
