import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/features/home/home_bento_screen.dart';

void main() {
  test('Week axis always shows Monday through Sunday', () {
    expect(homeWatchtowerWeekAxisLabels(vietnamese: true), [
      'T2',
      'T3',
      'T4',
      'T5',
      'T6',
      'T7',
      'CN',
    ]);
    expect(homeWatchtowerWeekAxisLabels(vietnamese: false), [
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ]);
  });

  test('Monday data stays at Monday slot on the full week axis', () {
    expect(homeWatchtowerChartXFraction(0, 7), closeTo(0.04, 0.0001));
    expect(homeWatchtowerChartXFraction(6, 7), closeTo(0.96, 0.0001));
    expect(
      homeWatchtowerChartXFraction(1, 7) - homeWatchtowerChartXFraction(0, 7),
      closeTo(0.92 / 6, 0.0001),
    );
  });
}
