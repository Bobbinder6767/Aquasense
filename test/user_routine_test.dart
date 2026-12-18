import 'package:flutter_test/flutter_test.dart';
import '../lib/widgets/daily_steps.dart';
import '../lib/widgets/use_survey.dart';

void main() {
  test('Every activity has an action', () {
    for (var i = 0; i < sources.length; i++) {
      expect(sources[i].length, routines[i].length);
    }
  });
  test('Priority, remaining target and checked savings', () {
    final plan = DayPlan(0)
      ..apply({
        'main': 2,
        'choices': [true, true, true, false, false, false, false],
        'litres': ['16', '5', '8', '', '', '', ''],
        'counts': ['4', '4', '2', '1', '1', '1', '1'],
      });
    expect(plan.active, [2, 0, 1]);
    expect(plan.amount(2, 10), 10);
    expect(plan.planned(100), 100);
    expect(plan.planned(125), 100);
    plan.done.add(2);
    expect(plan.planned(100, checked: true), 16);
    plan.enabled[2] = false;
    expect(plan.planned(100), 84);
  });
}
