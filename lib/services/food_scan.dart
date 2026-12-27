import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'barcode_reader.dart';

const kScanHint = 'Photograph a barcode. Remembered on this phone';
const kScanUnreadable = "Couldn't read the barcode";
const kScanUnreadableHint = 'Fill the frame, hold it flat and avoid glare, or type the number.';
const kScanNew = 'New barcode';
const kScanNewHint = 'Type the label values and save. Next scan fills them in.';
const kScanKnown = 'Filled from your saved food';
const kScanEnterTitle = 'Barcode number';
const kScanEnterAction = 'OK';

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
