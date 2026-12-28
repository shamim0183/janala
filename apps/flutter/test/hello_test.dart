import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/hello.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('statistics: on without a choice (from the next day), a no stays a no', () {
    expect(Hello.statsOn(null, null, '2026-12-23'), false); // first run of this version: told first
    expect(Hello.statsOn(null, '2026-12-23', '2026-12-23'), false);
    expect(Hello.statsOn(null, '2026-12-23', '2026-12-24'), true);
    expect(Hello.statsOn(false, '2026-12-23', '2027-01-24'), false);
    expect(Hello.statsOn(true, null, '2026-12-23'), true);
  });

  test('the first day is noted also when the hello of today has gone already (an update during the day)', () async {
    final day = DateTime.now().toUtc().add(const Duration(hours: 6)).toIso8601String().substring(0, 10);
    SharedPreferences.setMockInitialValues({'hello-day': day});
    await Hello.send();
    expect((await SharedPreferences.getInstance()).getString('stats-from'), day);
  });
}
