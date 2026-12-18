import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

class GroundwaterApiService {
  static const String baseUrl = 'http://10.200.194.42:8000';
  static const Duration _requestTimeout = Duration(seconds: 15);

  static Future<double> predict({
    required String district,
    required int month,
    required String season,
    required double previousLevel,
    required double monthsSincePrevious,
  }) async {
    final response = await http
        .post(
          Uri.parse('$baseUrl/predict'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'district': district,
            'month': month,
            'season': season,
            'prev_reading_level_m': previousLevel,
            'months_since_prev_reading': monthsSincePrevious,
          }),
        )
        .timeout(_requestTimeout);

    if (response.statusCode != 200) {
      String message = response.body;
      try {
        final err = jsonDecode(response.body);
        if (err is Map && err['detail'] != null) {
          message = err['detail'].toString();
        }
      } catch (_) {}
      throw Exception('Prediction failed (${response.statusCode}): $message');
    }

    final data = jsonDecode(response.body);
    if (data is! Map || data['predicted_groundwater_level_m_bgl'] is! num) {
      throw Exception('Invalid prediction response from server.');
    }
    return (data['predicted_groundwater_level_m_bgl'] as num).toDouble();
  }
}