import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/groundwater_api_service.dart';
import '../services/ml_http.dart';
import 'outlook_snapshot.dart';
import 'coverage_2026.dart';

class AnnualOutlook extends StatefulWidget {
  final String district;
  const AnnualOutlook({super.key, required this.district});
  @override
  State<AnnualOutlook> createState() => _AnnualOutlookState();
}

class _AnnualOutlookState extends State<AnnualOutlook> {
  static const labels = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  late Map<String, dynamic>? data = jsonDecode(outlookJson)[widget.district];
  bool live = false, loading = false;
  int selected = 0;
  @override
  void initState() {
    super.initState();
    if (data != null) load();
  }

  Future<void> load() async {
    loading = true;
    try {
      final base = GroundwaterApiService.baseUrl.trim().replaceFirst(
        RegExp(r'/+$'),
        '',
      );
      final uri = Uri.parse(
        '$base/groundwater-v2/forecast',
      ).replace(queryParameters: {'district': widget.district});
      final res = await mlRequest(uri);
      if (res.statusCode == 200) {
        final item = jsonDecode(res.body);
        if (item is Map<String, dynamic> &&
            item['district'] == widget.district &&
            item['year'] == 2027 &&
            item['method'] == data?['method'] &&
            (item['method'] == 'direct'
                    ? ['depth_m', 'error90_m']
                    : ['depth_m'])
                .every(
                  (k) =>
                      item[k] is List &&
                      item[k].length == 12 &&
                      (item[k] as List).every(
                        (v) => v is num && v.isFinite && v >= 0,
                      ),
                )) {
          data = item;
          live = true;
        }
      }
    } catch (_) {
      /* Keep the explicitly labelled bundled forecast. */
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = data;
    if (x == null) {
      final months = history2026[widget.district] ?? const <String>[];
      return Card(
        color: const Color(0xffedf7fa),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.district} • 2027 forecast unavailable',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'V2 needs at least three matching wells with usable readings for all 12 months of 2026.',
              ),
              if (months.isNotEmpty) ...[
                const Divider(),
                const Text(
                  '2026 history • monthly median depths',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                for (final line in months)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(line),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Sensor depths are provisional. Well coverage varies. These are historical readings only.',
                ),
              ] else
                const Text(
                  'No qualifying district history in the 2026 telemetry snapshot.',
                ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Districts with a 2027 forecast'),
                children: [
                  Text((decemberDepth.keys.toList()..sort()).join(', ')),
                ],
              ),
            ],
          ),
        ),
      );
    }
    final values = List<num>.from(x['depth_m']);
    final direct = x['method'] == 'direct';
    final historical = x['method'] == 'historical';
    final shallow = values.reduce((a, b) => a < b ? a : b);
    final mean = values.reduce((a, b) => a + b) / values.length;
    String months(num value) => [
      for (int i = 0; i < 12; i++)
        if (values[i] == value) labels[i],
    ].join(', ');
    double average(int start, int end) =>
        values.sublist(start, end).reduce((a, b) => a + b) / (end - start);
    final change = average(5, 9) - average(2, 5);
    final direction = change.abs() < 0.005
        ? 'about the same depth'
        : '${change.abs().toStringAsFixed(2)} m ${change > 0 ? "deeper" : "shallower"}';
    final obs = decemberDepth[widget.district];
    final peak = values.reduce((a, b) => a > b ? a : b);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xff102a43),
        borderRadius: BorderRadius.circular(16),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '2027  /  EXPERIMENTAL V2',
              style: TextStyle(
                color: Color(0xff79e7ce),
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              historical
                  ? '${widget.district} • Historical scenario'
                  : direct
                  ? '${widget.district} • 12-month outlook'
                  : '${widget.district} • Seasonal forecast',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            if (direct)
              Text('${x["wells"]} monitored wells • through 17 Dec 2026')
            else
              Text(
                historical
                    ? 'Only 2021–23 observations. Typical seasonal pattern, not a validated 2027 forecast.'
                    : '${x["months"]} monthly observations through May 2026 • limited coverage',
              ),

            Text(
              live
                  ? 'Cloud model'
                  : loading
                  ? 'Bundled forecast • checking cloud…'
                  : 'Bundled forecast • cloud unavailable',
            ),
            if (!live && !loading)
              TextButton(
                onPressed: () {
                  setState(() => loading = true);
                  load();
                },
                child: const Text(
                  'Retry cloud',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            if (obs != null)
              Text(
                'Dec 2026 • ${obs.toStringAsFixed(2)} m observed (partial month, matched wells)',
              ),
            const Divider(color: Colors.white30),
            Text(
              '${labels[selected]} 2027 • ${values[selected].toStringAsFixed(2)} m',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
             Text(
              historical
                  ? 'Historical monthly pattern shown as a 2027 scenario. Tap a month.'
                  : 'Jan–Dec 2027 estimates. Longer bars mean deeper water. Tap a month.',
            ),
            for (int i = 0; i < 12; i++)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => selected = i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      SizedBox(width: 40, child: Text(labels[i])),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: peak > 0 ? values[i] / peak : 0.0,
                          minHeight: 8,
                          backgroundColor: Colors.white12,
                          color: i == selected
                              ? const Color(0xff79e7ce)
                              : const Color(0xff8cb6d7),
                        ),
                      ),
                      SizedBox(
                        width: 58,
                        child: Text(
                          values[i].toStringAsFixed(2),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const Divider(color: Colors.white30),
            Text(
              historical
                  ? 'Historical scenario summary'
                  : '2027 outlook summary',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xff79e7ce),
              ),
            ),
            const SizedBox(height: 8),
            Text('Annual mean depth  •  ${mean.toStringAsFixed(2)} m'),
            Text(
              'Deepest  •  ${months(peak)}  •  ${peak.toStringAsFixed(2)} m',
            ),
            Text(
              'Shallowest  •  ${months(shallow)}  •  ${shallow.toStringAsFixed(2)} m',
            ),
            const SizedBox(height: 8),
            Text('June–September averages $direction compared with March–May.'),
            const SizedBox(height: 8),
            Text(
              historical
                  ? 'Check recent well measurements before planning water use.'
                  : change > 0.005
                  ? 'Review pumping demand before the monsoon and check local wells during ${months(peak)}.'
                  : 'Check for leaks and review irrigation demand ahead of ${months(peak)}. Verify local well levels before acting.',
            ),
            const Divider(color: Colors.white30),
            if (direct)
              Text(
                'Historical error at ${selected + 1} month(s) • ${x["error90_m"][selected]} m (90th percentile across tested districts).',
              ),
            if (!direct && !historical)
              const Text(
                'Mean absolute error • 4.44 m across partial historical checks. September–December untested.',
              ),
            Text(
              historical
                  ? '9 observed months per district. No recent telemetry.'
                  : direct
                  ? 'Provisional sensor depths. Partial December input. Historical errors do not guarantee future accuracy.'
                  : 'Provisional sensor depths. Seasonal model with a fading adjustment for recent readings. Experimental only.',
              style: TextStyle(color: Color(0xffd3dfed), fontSize: 12),
            ),
            const Divider(color: Colors.white30),
            const Text('Manual V1 uses a separate model.'),
          ],
        ),
      ),
    );
  }
}
