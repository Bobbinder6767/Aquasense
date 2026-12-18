import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'ml_http.dart';

class GroundwaterApiService {
  static const String baseUrl = String.fromEnvironment(
    'GROUNDWATER_API_URL',
    defaultValue: String.fromEnvironment(
      'ML_API_BASE_URL',
      defaultValue: cloudUrl,
    ),
  );
  static Future<double> predict({
    required String district,
    required int month,
    required String season,
    required double previousLevel,
    required double monthsSincePrevious,
  }) async {
    final configured = baseUrl.trim();
    final root = (configured.isEmpty ? cloudUrl : configured).replaceFirst(
      RegExp(r'/+$'),
      '',
    );
    try {
      final response = await mlRequest(Uri.parse('$root/predict'), {
        'district': district,
        'month': month,
        'season': season,
        'prev_reading_level_m': previousLevel,
        'months_since_prev_reading': monthsSincePrevious,
      });
      if (response.statusCode != 200) throw Exception(apiMessage(response));
      final data = jsonDecode(response.body);
      final value = data is Map
          ? data['predicted_groundwater_level_m_bgl']
          : null;
      if (value is! num || !value.isFinite) throw const FormatException();
      return value.toDouble();
    } on TimeoutException {
      throw Exception('Groundwater server timed out. Please retry.');
    } on SocketException {
      throw Exception(
        'Cannot reach the groundwater server. Check your connection and retry.',
      );
    } on http.ClientException {
      throw Exception('Groundwater connection failed. Please retry.');
    } on FormatException {
      throw Exception('Invalid groundwater response. Please retry.');
    }
  }
}
