// Patches the generated Android project for LoopRun.
// Run once from the app/ folder, after `flutter create`:
//   dart run tool/setup_android.dart
import 'dart:io';

const permissions = [
  'INTERNET',
  'ACCESS_FINE_LOCATION',
  'ACCESS_COARSE_LOCATION',
  'VIBRATE',
  // Live tracking (next milestone):
  'FOREGROUND_SERVICE',
  'FOREGROUND_SERVICE_LOCATION',
  'POST_NOTIFICATIONS',
  'WAKE_LOCK',
];

void main() {
  final file = File('android/app/src/main/AndroidManifest.xml');
  if (!file.existsSync()) {
    stderr.writeln('AndroidManifest.xml not found. Run this from app/ after:\n'
        '  flutter create --project-name looprun --org com.looprun --platforms android .');
    exit(1);
  }
  var xml = file.readAsStringSync();

  final missing = permissions
      .where((p) => !xml.contains('android.permission.$p"'))
      .map((p) => '    <uses-permission android:name="android.permission.$p"/>')
      .join('\n');
  if (missing.isNotEmpty) {
    final tag = RegExp(r'<manifest[^>]*>').firstMatch(xml)!;
    xml = xml.replaceRange(tag.end, tag.end, '\n$missing');
  }

  // Plain-http access for the local Docker backend (Render itself is https).
  if (!xml.contains('usesCleartextTraffic')) {
    xml = xml.replaceFirst('<application', '<application\n        android:usesCleartextTraffic="true"');
  }
  xml = xml.replaceFirst(RegExp(r'android:label="[^"]*"'), 'android:label="LoopRun"');

  file.writeAsStringSync(xml);
  stdout.writeln('✓ AndroidManifest.xml updated (permissions, cleartext, label).');

  // Dark launch background so there is no white flash before the splash.
  for (final path in [
    'android/app/src/main/res/drawable/launch_background.xml',
    'android/app/src/main/res/drawable-v21/launch_background.xml',
  ]) {
    final f = File(path);
    if (!f.existsSync()) continue;
    var s = f.readAsStringSync();
    s = s.replaceAll('@android:color/white', '#FF0A0C10').replaceAll('?android:colorBackground', '#FF0A0C10');
    f.writeAsStringSync(s);
  }
  stdout.writeln('✓ Launch background set to LoopRun dark.');
}
