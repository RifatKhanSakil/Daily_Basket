// lib/invoice_saver.dart
//
// Saves invoice PDFs into the phone's Downloads folder on Android (native
// code in android/app/src/main/kotlin/.../MainActivity.kt, channel
// "daily_basket/downloads"). Other platforms return null so the caller can
// fall back to the browser download / share sheet.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const MethodChannel downloadsChannel = MethodChannel('daily_basket/downloads');

/// Saves [bytes] as [fileName] in Downloads. Returns the saved file's
/// content URI, or null when not supported here (web, desktop, iOS,
/// Android 9 and older). Throws [PlatformException] if saving fails.
Future<String?> savePdfToDownloads(Uint8List bytes, String fileName) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  return downloadsChannel.invokeMethod<String>('savePdf', {
    'bytes': bytes,
    'fileName': fileName,
  });
}

/// Opens a PDF saved by [savePdfToDownloads]. False if nothing could open it.
Future<bool> openSavedPdf(String uri) async {
  try {
    return await downloadsChannel.invokeMethod<bool>('openPdf', {'uri': uri}) ??
        false;
  } on PlatformException {
    return false;
  }
}
