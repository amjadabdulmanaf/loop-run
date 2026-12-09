import 'dart:convert';
import 'dart:io';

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
    } catch (_) {
      return null; // caller falls back to the share sheet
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

  /// Saves a PNG to Pictures/LoopRun (shows up in Photos / Gallery).
  /// Returns the visible path, or null if that isn't possible on this device.
  static Future<String?> saveImage(String name, Uint8List png) async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel
          .invokeMethod<String>('saveImage', {'name': name, 'bytes': png});
    } catch (_) {
      return null;
    }
  }

  /// Opens the share sheet (Instagram, WhatsApp, …) with a PNG.
  static Future<void> shareImage(String name, Uint8List png,
      {String? text}) async {
    final file = File(p.join((await getTemporaryDirectory()).path, name));
    await file.writeAsBytes(png);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'image/png')],
      text: text,
    ));
  }
}
