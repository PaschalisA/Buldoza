import 'dart:typed_data';

/// Reads EAN-13, UPC-A and EAN-8 barcodes (the ones on food packets) from a
/// picture. Looks along many lines, across and down, and only accepts a number
/// whose check digit is right and that more than one line agrees on.
String? decodeBarcode(int width, int height, Uint8List rgba) {
  final gray = Uint8List(width * height);
  for (var i = 0, p = 0; i < gray.length; i++, p += 4) {
    gray[i] = (rgba[p] * 77 + rgba[p + 1] * 150 + rgba[p + 2] * 29) >> 8;
  }

  final votes = <String, int>{};
  const lines = 60;
  for (final vertical in [false, true]) {
    final length = vertical ? height : width;
    final across = vertical ? width : height;
    final line = Uint8List(length);
    for (var n = 1; n < lines; n++) {
      final at = across * n ~/ lines;
      for (var i = 0; i < length; i++) {
        line[i] = gray[vertical ? i * width + at : at * width + i];
      }
      var code = _readLine(line);
      code ??= _readLine(Uint8List.fromList(line.reversed.toList()));
      if (code != null) votes[code] = (votes[code] ?? 0) + 1;
    }
  }

  String? best;
  var most = 0;
  votes.forEach((code, count) {
    // Short codes are easier to hit by chance, so they need more agreement.
    if (count >= (code.length == 8 ? 4 : 2) && count > most) {
      best = code;
      most = count;
    }
  });
  return best;
}

/// Whether the last digit of an EAN or UPC number matches the others.
bool validBarcode(String code) {
  if (!RegExp(r'^(\d{8}|\d{12}|\d{13})$').hasMatch(code)) return false;
  var sum = 0;
  for (var i = 0; i < code.length - 1; i++) {
    sum += int.parse(code[code.length - 2 - i]) * (i.isEven ? 3 : 1);
  }
  return (10 - sum % 10) % 10 == int.parse(code[code.length - 1]);
}

const _digits = [
  [3, 2, 1, 1],
  [2, 2, 2, 1],
  [2, 1, 2, 2],
  [1, 4, 1, 1],
  [1, 1, 3, 2],
  [1, 2, 3, 1],
  [1, 1, 1, 4],
  [1, 3, 1, 2],
  [1, 2, 1, 3],
  [3, 1, 1, 2],
];

const _firstDigit = [
  'LLLLLL', 'LLGLGG', 'LLGGLG', 'LLGGGL', 'LGLLGG', //
  'LGGLLG', 'LGGGLL', 'LGLGLG', 'LGLGGL', 'LGGLGL',
];

/// Turns a line of pixels into the widths of its alternating dark and light runs.
(List<int>, bool) _runs(Uint8List line) {
  final n = line.length;
  final sums = Int32List(n + 1);
  for (var i = 0; i < n; i++) {
    sums[i + 1] = sums[i] + line[i];
  }
  final half = (n ~/ 16).clamp(8, 200);
  final runs = <int>[];
  var dark = false;
  var firstDark = false;
  var start = 0;
  for (var i = 0; i < n; i++) {
    final a = i - half < 0 ? 0 : i - half;
    final b = i + half > n ? n : i + half;
    final mean = (sums[b] - sums[a]) / (b - a);
    final next = line[i] < mean - 6 ? true : (line[i] > mean + 6 ? false : dark);
    if (i == 0) {
      dark = firstDark = next;
    } else if (next != dark) {
      runs.add(i - start);
      start = i;
      dark = next;
    }
  }
  runs.add(n - start);
  return (runs, firstDark);
}

String? _readLine(Uint8List line) {
  final (runs, firstDark) = _runs(line);
  for (var i = firstDark ? 0 : 1; i < runs.length; i += 2) {
    final code = _ean(runs, i, 6) ?? _ean(runs, i, 4);
    if (code != null) return code;
  }
  return null;
}

/// Reads a symbol starting at run [at], with [half] digits either side of the middle.
String? _ean(List<int> runs, int at, int half) {
  final count = 3 + half * 4 + 5 + half * 4 + 3;
  if (at + count > runs.length) return null;
  var total = 0;
  for (var i = at; i < at + count; i++) {
    total += runs[i];
  }
  final module = total / (half == 6 ? 95 : 67);
  bool single(int i) => runs[i] > module * 0.35 && runs[i] < module * 1.9;
  final middle = at + 3 + half * 4;
  for (var i = 0; i < 3; i++) {
    if (!single(at + i) || !single(at + count - 1 - i)) return null;
  }
  for (var i = 0; i < 5; i++) {
    if (!single(middle + i)) return null;
  }
  // A clear margin before the first bar.
  if (at > 0 && runs[at - 1] < module * 3) return null;

  final out = StringBuffer();
  var parity = '';
  for (var d = 0; d < half; d++) {
    final found = _digit(runs, at + 3 + d * 4, half == 6);
    if (found == null) return null;
    out.write(found.$1);
    parity += found.$2;
  }
  for (var d = 0; d < half; d++) {
    final found = _digit(runs, middle + 5 + d * 4, false);
    if (found == null) return null;
    out.write(found.$1);
  }
  var code = out.toString();
  if (half == 6) {
    final first = _firstDigit.indexOf(parity);
    if (first < 0) return null;
    code = '$first$code';
  }
  return validBarcode(code) ? code : null;
}

(int, String)? _digit(List<int> runs, int at, bool mirrored) {
  final total = runs[at] + runs[at + 1] + runs[at + 2] + runs[at + 3];
  var best = 1.8;
  (int, String)? found;
  for (var d = 0; d < 10; d++) {
    for (final g in mirrored ? const [false, true] : const [false]) {
      var error = 0.0;
      for (var k = 0; k < 4; k++) {
        error += (runs[at + k] * 7 / total - _digits[d][g ? 3 - k : k]).abs();
      }
      if (error < best) {
        best = error;
        found = (d, g ? 'G' : 'L');
      }
    }
  }
  return found;
}
