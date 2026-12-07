import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Saving files where the user (and a browser's file picker) can find them.
class Downloads {
  static const _channel = MethodChannel('looprun/files');

  /// Saves [text] to Download/LoopRun/[name]. Returns the visible path, or null
  /// if that isn't possible on this device (caller can fall back to [share]).
  static Future<String?> saveText(String name, String text) async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('saveToDownloads', {
        'name': name,
        'bytes': Uint8List.fromList(utf8.encode(text)),
      });
    } catch (e) {
      debugPrint('[downloads] save failed: $e');
      return null;
    }
  }

  /// Fallback: hand the file to the Android share sheet ("Save to Files", Drive, …).
  static Future<void> share(String name, String text, {String? subject}) async {
    final file = File(p.join((await getTemporaryDirectory()).path, name));
    await file.writeAsString(text);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'application/gpx+xml')],
      subject: subject,
    ));
  }
}
