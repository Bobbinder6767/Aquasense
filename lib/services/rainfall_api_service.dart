import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import '../models/rainfall_prediction_model.dart';
import 'groundwater_api_service.dart';
import 'ml_http.dart';

class RainfallApiException implements Exception {
  final String message;
  final int? statusCode;
  final bool isNetworkOrTimeout;
  const RainfallApiException(
    this.message, {
    this.statusCode,
    this.isNetworkOrTimeout = false,
  });
  @override
  String toString() => message;
}

class RainfallApiService {
  RainfallApiService._();
  static const int minSupportedYear = 2002;
  static const int maxSupportedYear = 2027;
  static String get baseUrl {
    for (final candidate in [
      const String.fromEnvironment('ML_API_BASE_URL'),
      if (dotenv.isInitialized) dotenv.env['ML_API_BASE_URL'] ?? '',
      GroundwaterApiService.baseUrl,
      cloudUrl,
    ]) {
      if (candidate.trim().isNotEmpty)
        return candidate.trim().replaceFirst(RegExp(r'/+$'), '');
    }
    return cloudUrl;
  }

  static Future<T> _fetch<T>(
    String path,
    T Function(Map<String, dynamic>) parse, [
    Map<String, dynamic>? input,
  ]) async {
    try {
      final response = await mlRequest(Uri.parse('$baseUrl$path'), input);
      if (response.statusCode != 200)
        throw RainfallApiException(
          apiMessage(response),
          statusCode: response.statusCode,
          isNetworkOrTimeout: const {
            502,
            503,
            504,
          }.contains(response.statusCode),
        );
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      return parse(decoded);
    } on TimeoutException {
      throw const RainfallApiException(
        'Rainfall server timed out. Please retry.',
        isNetworkOrTimeout: true,
      );
    } on SocketException {
      throw const RainfallApiException(
        'Cannot reach the rainfall server.',
        isNetworkOrTimeout: true,
      );
    } on http.ClientException {
      throw const RainfallApiException(
        'Rainfall network error. Please retry.',
        isNetworkOrTimeout: true,
      );
    } on FormatException {
      throw const RainfallApiException(
        'Invalid rainfall response. Please retry.',
      );
    }
  }

  static Future<RainfallHealthStatus> checkHealth() =>
      _fetch('/rainfall/health', (json) => RainfallHealthStatus.fromJson(json));

  static Future<RainfallPrediction> predict({
    required String districtId,
    required int year,
  }) async {
    final id = districtId.trim();
    if (id.isEmpty)
      throw const RainfallApiException('Please select a district first.');
    if (year < minSupportedYear || year > maxSupportedYear)
      throw const RainfallApiException(
        'Select a year between $minSupportedYear and $maxSupportedYear.',
      );
    return _fetch<RainfallPrediction>(
      '/rainfall/predict',
      (json) => RainfallPrediction.fromJson(json),
      {'district_id': id, 'year': year},
    );
  }
}
