import 'package:flutter_test/flutter_test.dart';
import '../lib/device/forecast.dart';
import '../lib/device/weights.dart';

void main() {
  test('Pune V1 August case without HTTP', () async {
    expect(
      await DeviceGroundwater.predict(
        district: 'Pune',
        month: 8,
        season: 'monsoon',
        previousLevel: 6.11,
        monthsSincePrevious: 3,
      ),
      closeTo(2.3631, 0.0001),
    );
  });
  test('Pune precipitation and district snapshot', () {
    expect(districtNames.length, 36);
    for (int i = 0; i < 4; i++) {
      expect(
        localQuarter('mh-pune', 2027, i).$1,
        closeTo([2.0, 539.6, 1791.3, 156.1][i], .051),
      );
    }
  });
}
