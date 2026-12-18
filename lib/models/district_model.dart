/// Represents a district record from the `districts` table.
class District {
  final String districtId;
  final String name;
  final String? state;
  final double? latitude;
  final double? longitude;

  const District({
    required this.districtId,
    required this.name,
    this.state,
    this.latitude,
    this.longitude,
  });

  factory District.fromJson(Map<String, dynamic> json) {
    return District(
      districtId: (json['district_id'] ?? '').toString(),
      name: (json['name'] ?? 'Unknown District').toString(),
      state: json['state']?.toString(),
      latitude: _toDouble(json['latitude']),
      longitude: _toDouble(json['longitude']),
    );
  }

  /// Display label combining district name and state when available.
  String get displayLabel {
    final trimmedState = state?.trim() ?? '';
    return trimmedState.isEmpty ? name : '$name, $trimmedState';
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is District &&
          runtimeType == other.runtimeType &&
          districtId == other.districtId;

  @override
  int get hashCode => districtId.hashCode;
}
