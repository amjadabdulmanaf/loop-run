import 'package:flutter_test/flutter_test.dart';
import 'package:looprun/features/run_tracker/engine/tracking_engine.dart';
import 'package:looprun/features/run_tracker/gpx.dart';
import 'package:looprun/features/run_tracker/voice_phrases.dart';

void main() {
  group('GPX', () {
    final t0 = DateTime.utc(2026, 12, 6, 7);
    final gpx = buildGpx(
      name: 'Morning <loop> & run',
      type: 'running',
      startedAt: t0,
      points: [
        GpxPoint(lat: 12.97, lon: 77.59, time: t0, ele: 900),
        GpxPoint(
            lat: 12.971,
            lon: 77.59,
            time: t0.add(const Duration(seconds: 5)),
            ele: 901),
        GpxPoint(
            lat: 12.972,
            lon: 77.59,
            time: t0.add(const Duration(seconds: 60)),
            segment: 1),
      ],
    );

    test('escapes the name', () {
      expect(gpx, contains('Morning &lt;loop&gt; &amp; run'));
    });

    test('one trkseg per segment, balanced tags', () {
      expect('<trkseg>'.allMatches(gpx).length, 2);
      expect('</trkseg>'.allMatches(gpx).length, 2);
      expect('<trkpt '.allMatches(gpx).length, 3);
    });

    test('UTC ISO times and elevation', () {
      expect(gpx, contains('<time>2026-12-06T07:00:05.000Z</time>'));
      expect(gpx, contains('<ele>900.0</ele>'));
    });
  });

  group('voice phrases', () {
    test('km', () {
      expect(VoicePhrases.km(1000), '1 kilometre');
      expect(VoicePhrases.km(3200), '3.2 kilometres');
      expect(VoicePhrases.km(12400), '12 kilometres');
    });

    test('pace & duration', () {
      expect(VoicePhrases.pace(342), '5 42 per kilometre');
      expect(VoicePhrases.pace(360), '6 per kilometre');
      expect(VoicePhrases.duration(const Duration(minutes: 18, seconds: 5)),
          '18 minutes 5 seconds');
      expect(
          VoicePhrases.duration(
              const Duration(hours: 1, minutes: 2, seconds: 9)),
          '1 hour 2 minutes');
    });

    test('split', () {
      final s = VoicePhrases.split(const Split(2, Duration(seconds: 341)),
          avgPaceSPerKm: 350);
      expect(s,
          '2 kilometres. Split 5 41 per kilometre. Average 5 50 per kilometre.');
    });
  });
}
