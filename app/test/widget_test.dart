// (Also stops `flutter create` from generating its default counter test.)
import 'package:flutter_test/flutter_test.dart';
import 'package:looprun/core/format.dart';

void main() {
  test('formatPace', () {
    expect(formatPace(342), "5'42\"");
    expect(formatPace(null), "--'--\"");
    expect(formatPace(double.infinity), "--'--\"");
  });

  test('formatClock', () {
    expect(formatClock(const Duration(seconds: 307)), '5:07');
    expect(formatClock(const Duration(hours: 1, minutes: 2, seconds: 44)),
        '1:02:44');
  });

  test('formatDistance', () {
    expect(formatDistance(850), '850 m');
    expect(formatDistance(2345), '2.35 km');
  });
}
