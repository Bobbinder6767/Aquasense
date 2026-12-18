import 'package:flutter/material.dart';
import '../services/groundwater_api_service.dart';
import 'monthly_observations.dart';
import 'annual_outlook.dart';

class GroundwaterAuto extends StatefulWidget {
  final String district;
  final String Function(int) season;
  const GroundwaterAuto({
    super.key,
    required this.district,
    required this.season,
  });
  @override
  State<GroundwaterAuto> createState() => _GroundwaterAutoState();
}

class _GroundwaterAutoState extends State<GroundwaterAuto> {
  static int index(DateTime t) => t.year * 12 + t.month - 1;
  String label(int k) => MaterialLocalizations.of(
    context,
  ).formatMonthYear(DateTime(k ~/ 12, k % 12 + 1));
  late final int now = index(DateTime.now());
  late int target = now + 1, measured = now;
  bool custom = false, busy = false;
  String entry = '';
  String? error;
  double? result;
  void update(VoidCallback change) {
    setState(() {
      change();
      error = null;
      result = null;
    });
  }

  Future<void> choose(bool previous) async {
    final old = previous ? measured : target;
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(old ~/ 12, old % 12 + 1),
      firstDate: DateTime(2021),
      lastDate: previous
          ? DateTime.now()
          : DateTime((now + 12) ~/ 12, (now + 12) % 12 + 2, 0),
      helpText: previous
          ? 'Reading date • only month matters'
          : 'Target date • only month matters',
    );
    if (!mounted || date == null) return;
    update(() {
      if (previous) {
        measured = index(date);
      } else {
        target = index(date);
      }
    });
  }

  Future<void> request(double depth, int gap) async {
    update(() => busy = true);
    try {
      final value = await GroundwaterApiService.predict(
        district: widget.district,
        month: target % 12 + 1,
        season: widget.season(target % 12 + 1),
        previousLevel: depth,
        monthsSincePrevious: gap.toDouble(),
      );
      if (mounted) setState(() => result = value);
    } catch (e) {
      if (mounted)
        setState(
          () => error =
              'Could not generate estimate. Check your connection and retry.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = monthlyObservations[widget.district] ?? const <int, double>{};
    final earlier = data.keys.where((k) => k < target).toList()..sort();
    final source = custom ? measured : (earlier.isEmpty ? null : earlier.last);
    final depth = custom ? double.tryParse(entry.trim()) : data[source];
    final gap = source == null ? 0 : target - source;
    final latest = data.isEmpty
        ? null
        : data.keys.reduce((a, b) => a > b ? a : b);
    final season = widget.season(target % 12 + 1);
    final message = source == null
        ? 'No earlier monthly observation. Enter a dated reading below.'
        : gap <= 0
        ? 'Choose a reading before the target month.'
        : gap > 7
        ? 'Reading is too old for this target. Use a newer reading or try the historical example.'
        : depth == null || !depth.isFinite || depth <= 0
        ? 'Enter a positive depth in metres.'
        : null;
    return Card(
      color: const Color(0xffeff9fa),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnnualOutlook(key: ValueKey(widget.district), district: widget.district),
            const Text(
              'Automatic inputs',
              style: TextStyle(
                color: Color(0xff102a43),
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              '${widget.district} • ${target <= now ? "Historical / current-month estimate" : "Experimental outlook"}',
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => choose(false),
              icon: const Icon(Icons.calendar_month),
              label: Text('Target • ${label(target)}'),
            ),
            Text('Season • ${season.replaceAll("_", " ")}'),
            if (!custom && latest != null)
              TextButton(
                onPressed: busy
                    ? null
                    : () => update(() => target = latest + 3),
                child: Text('Historical example • ${label(latest + 3)}'),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Use my own dated reading'),
              value: custom,
              onChanged: busy ? null : (value) => update(() => custom = value),
            ),
            if (custom) ...[
              OutlinedButton(
                onPressed: busy ? null : () => choose(true),
                child: Text('Reading • ${label(measured)}'),
              ),
              TextFormField(
                initialValue: entry,
                enabled: !busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Depth (m below ground)',
                ),
                onChanged: (v) => update(() => entry = v),
              ),
            ] else
              const Text(
                'Source • V1 monthly district means, 2021–23. Imputed readings excluded.',
              ),
            if (source != null && depth != null && depth.isFinite)
              Text(
                '${label(source)} • ${depth.toStringAsFixed(2)} m BGL',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            if (gap > 0) Text('Gap • $gap month(s)'),
            if (message != null)
              Text(message, style: const TextStyle(color: Color(0xff974600))),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: busy || message != null
                  ? null
                  : () => request(depth!, gap),
              child: Text(
                busy ? 'Contacting model…' : 'Estimate with these inputs',
              ),
            ),
            if (error != null) Text(error!),
            if (result != null)
              Text(
                '${label(target)} estimate • ${result!.toStringAsFixed(2)} m BGL',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            const Text(
              'Automatic mode accepts gaps of 1–7 months. Historical examples use the fitted model and do not measure forecast accuracy.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
