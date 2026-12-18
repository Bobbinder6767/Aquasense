import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'weights.dart';

final _trees = ByteData.sublistView(
  Uint8List.fromList(gzip.decode(base64Decode(forestBytes))),
);
final _rain =
    jsonDecode(utf8.decode(gzip.decode(base64Decode(rainBytes))))
        as Map<String, dynamic>;

class DeviceGroundwater {
  static Future<double> predict({
    required String district,
    required int month,
    required String season,
    required double previousLevel,
    required double monthsSincePrevious,
  }) async {
    final id = districtNames.indexOf(district.trim()),
        s = seasons.indexOf(season);
    if (id < 0 ||
        s < 0 ||
        month < 1 ||
        month > 12 ||
        previousLevel <= 0 ||
        monthsSincePrevious <= 0 ||
        !previousLevel.isFinite ||
        !monthsSincePrevious.isFinite)
      throw Exception('Check district, measurement and observation gap.');
    final x = Float32List(45);
    x[id] = 1;
    x[36 + s] = 1;
    x[40] = month.toDouble();
    x[41] = previousLevel;
    x[42] = monthsSincePrevious;
    double sum = 0;
    for (final root in roots) {
      int i = root * 12;
      while (true) {
        final f = _trees.getInt16(i, Endian.little);
        final v = _trees.getFloat64(i + 4, Endian.little);
        if (f < 0) {
          sum += v;
          break;
        }
        i += 12 * (x[f] <= v ? 1 : _trees.getUint16(i + 2, Endian.little));
      }
    }
    return double.parse((sum / roots.length).toStringAsFixed(4));
  }
}

(double, double) localQuarter(String id, int year, int q) =>
    rainQuarter(_rain[id] as List<dynamic>, year, q);
(double, double) rainQuarter(List<dynamic> series, int year, int q) {
  final a = List<double>.generate(
    10,
    (i) => (series[4 * (year - 11 - 1991 + i) + q] as num).toDouble(),
  );
  double mean(Iterable<double> v) => v.reduce((a, b) => a + b) / v.length;
  final avg = mean(a), sorted = [...a]..sort();
  final med = (sorted[4] + sorted[5]) / 2;
  final sd = math.sqrt(
    a.map((x) => (x - avg) * (x - avg)).reduce((a, b) => a + b) / 9,
  );
  final features = [
    avg,
    med,
    mean(a.skip(5)),
    sd,
    a.last,
    a[8],
    for (int i = 0; i < 4; i++) i == q ? 1.0 : 0.0,
  ];
  double value = bias;
  for (int i = 0; i < 10; i++) {
    value += coeff[i] * features[i];
  }
  return (math.max(0.0, value), med);
}

class DeviceRain extends StatefulWidget {
  final String id, name;
  const DeviceRain({super.key, required this.id, required this.name});
  @override
  State<DeviceRain> createState() => _DeviceRainState();
}

class _DeviceRainState extends State<DeviceRain> {
  int year = 2027;
  @override
  Widget build(BuildContext context) {
    final series = _rain[widget.id] as List<dynamic>?;
    if (series == null)
      return const Text('No local rainfall series for this district.');
    final results = List.generate(4, (q) => rainQuarter(series, year, q));
    final total = results.fold<double>(0, (s, v) => s + v.$1);
    final baseline = results.fold<double>(0, (s, v) => s + v.$2);
    final maxValue = results
        .expand<double>((v) => [v.$1, v.$2])
        .fold<double>(1, (a, b) => a > b ? a : b);
    const navy = Color(0xff102a43),
        sea = Color(0xff077e96),
        sky = Color(0xff50becb);
    const periods = ['Jan–Mar', 'Apr–Jun', 'Jul–Sep', 'Oct–Dec'];
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ON DEVICE   /   RIDGE V1',
              style: TextStyle(color: sea, fontWeight: FontWeight.bold),
            ),
            Text(
              '${widget.name} rainfall',
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: navy,
              ),
            ),
            DropdownButton<int>(
              isExpanded: true,
              value: year,
              items: [
                for (int y = 2027; y >= 2002; y--)
                  DropdownMenuItem(
                    value: y,
                    child: Text(
                      y >= 2026 ? '$y outlook' : '$y historical replay',
                    ),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => year = v);
              },
            ),
            Text(
              '${total.toStringAsFixed(1)} mm',
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: navy,
              ),
            ),
            if (baseline > 0)
              Text(
                '${total >= baseline ? "+" : ""}${((total / baseline - 1) * 100).toStringAsFixed(1)}% vs quarterly median sum (${baseline.toStringAsFixed(1)} mm)',
              ),
            const Divider(height: 28),
            const Text(
              'Quarterly rainfall • mm',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const Text('Dark teal: Ridge ML   /   Light teal: 10-year median'),
            for (int i = 0; i < 4; i++) ...[
              const SizedBox(height: 16),
              Text(
                '${periods[i]}     ${results[i].$1.toStringAsFixed(1)}  /  ${results[i].$2.toStringAsFixed(1)}',
              ),
              const SizedBox(height: 5),
              LinearProgressIndicator(
                value: results[i].$1 / maxValue,
                color: sea,
                backgroundColor: const Color(0xffeef5fa),
                minHeight: 9,
              ),
              const SizedBox(height: 3),
              LinearProgressIndicator(
                value: results[i].$2 / maxValue,
                color: sky,
                backgroundColor: const Color(0xffeef5fa),
                minHeight: 7,
              ),
            ],
            const Divider(height: 28),
            Text(
              'Experimental seasonal estimate using NASA POWER grid data for ${year - 11}–${year - 2}. The model was fitted through 2025. Earlier years are replays, not independent validation.',
            ),
            const ExpansionTile(
              title: Text('Historical errors'),
              children: [
                Text(
                  '2021–25 mean absolute errors across 36 locations in mm, Q1 to Q4. Ridge 15.92, 138.02, 158.01, 39.12. Median 10.52, 116.18, 198.73, 43.83. These are not prediction limits.',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
