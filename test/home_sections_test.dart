import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/features/home/home_sections.dart';

void main() {
  test('Home groups dates into time sections', () {
    final today = DateTime(2026, 12, 11);
    String at(int y, int m, int d) => homeSectionFor(DateTime(y, m, d), today);
    expect(at(2026, 12, 9), 'Overdue');
    expect(at(2026, 12, 11), 'Up next');
    expect(at(2026, 12, 18), 'Up next');
    expect(at(2026, 12, 19), 'Next week');
    expect(at(2026, 12, 25), 'Next week');
    expect(at(2026, 12, 30), 'Later this month');
    expect(at(2027, 1, 20), 'Next month');
    expect(at(2027, 3, 1), 'Next year');
    expect(at(2028, 2, 1), 'Further ahead');
    final june = DateTime(2026, 6, 1);
    expect(homeSectionFor(DateTime(2026, 7, 20), june), 'Next month');
    expect(homeSectionFor(DateTime(2026, 9, 20), june), 'Later this year');
  });
}
