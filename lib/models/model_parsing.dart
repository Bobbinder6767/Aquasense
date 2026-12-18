/// Shared parsing and date-formatting helpers for Supabase model classes.
class ModelParsing {
  ModelParsing._();

  static double? toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  static int? toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static DateTime? toDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
  }

  static bool toBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) return value.toLowerCase() == 'true';
    return false;
  }

  /// Formats [date] as a quarterly label such as `Q2 2023` or `Q2 '23`.
  static String quarterLabel(DateTime? date, {bool shortYear = false}) {
    if (date == null) return 'Unknown';
    final quarter = ((date.month - 1) ~/ 3) + 1;
    if (shortYear) {
      final yy = (date.year % 100).toString().padLeft(2, '0');
      return "Q$quarter '$yy";
    }
    return 'Q$quarter ${date.year}';
  }

  /// Returns an integer quarter index (`year * 4 + (quarter - 1)`) for gap detection.
  static int? quarterIndex(DateTime? date) {
    if (date == null) return null;
    final quarter = ((date.month - 1) ~/ 3) + 1;
    return date.year * 4 + (quarter - 1);
  }
}
