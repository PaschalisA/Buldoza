import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/barcode_reader.dart';
import '../services/food_scan.dart';

/// Lets the number under the bars be typed when the photo can't be read.
Future<String?> askBarcodeNumber(BuildContext context) {
  var typed = '';
  return showDialog<String>(
    context: context,
    builder: (dialog) {
      void done() {
        if (validBarcode(typed)) Navigator.of(dialog).pop(typed);
      }

      return AlertDialog(
        title: const Text(kScanEnterTitle),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(13)],
          onChanged: (v) => typed = v,
          onSubmitted: (_) => done(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          TextButton(onPressed: done, child: const Text(kScanEnterAction)),
        ],
      );
    },
  );
}
