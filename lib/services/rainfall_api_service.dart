import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

import '../models/rainfall_prediction_model.dart';
import 'groundwater_api_service.dart';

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

  static const String _envDefineUrl = String.fromEnvironment('ML_API_BASE_URL');
  static const Duration _requestTimeout = Duration(seconds: 15);

  /// Supported forecast years backed by the 1991-2025 NASA POWER window (Y-11..Y-2).
  static const int minSupportedYear = 2002;
  static const int maxSupportedYear = 2027;

  /// Resolves the FastAPI base URL without hardcoding any IP addresses.
  ///
  /// Priority:
  /// 1. `--dart-define=ML_API_BASE_URL=...`
  /// 2. `.env` `ML_API_BASE_URL`
  /// 3. Existing `GroundwaterApiService.baseUrl` (`--dart-define=GROUNDWATER_API_URL=...`)
  static String get baseUrl {
    final defineVal = _envDefineUrl.trim();
    if (defineVal.isNotEmpty) {
      return _trimTrailingSlash(defineVal);
    }
    if (dotenv.isInitialized) {
      final dotenvVal = (dotenv.env['ML_API_BASE_URL'] ?? '').trim();
      if (dotenvVal.isNotEmpty) {
        return _trimTrailingSlash(dotenvVal);
      }
    }
    final fallback = GroundwaterApiService.baseUrl.trim();
    return _trimTrailingSlash(fallback);
  }

  static String _trimTrailingSlash(String url) {
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  static Uri _buildUri(String path) {
    final resolved = baseUrl;
    if (resolved.isEmpty) {
      throw const RainfallApiException(
        'Backend API URL is not configured. Pass --dart-define=GROUNDWATER_API_URL=... or ML_API_BASE_URL=...',
        isNetworkOrTimeout: true,
      );
    }
    return Uri.parse('$resolved$path');
  }

  static Future<RainfallHealthStatus> checkHealth() async {
    final uri = _buildUri('/rainfall/health');
    try {
      final response = await http.get(uri).timeout(_requestTimeout);
      if (response.statusCode != 200) {
        throw RainfallApiException(
          _extractErrorMessage(response.body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const RainfallApiException('Invalid health response from server.');
      }
      return RainfallHealthStatus.fromJson(decoded);
    } on RainfallApiException {
      rethrow;
    } on TimeoutException {
      throw const RainfallApiException(
        'Connection to rainfall model timed out.',
        isNetworkOrTimeout: true,
      );
    } on SocketException {
      throw const RainfallApiException(
        'Cannot reach the rainfall ML server.',
        isNetworkOrTimeout: true,
      );
    } on http.ClientException {
      throw const RainfallApiException(
        'Network error while contacting rainfall ML server.',
        isNetworkOrTimeout: true,
      );
    } on FormatException {
      throw const RainfallApiException('Invalid response format from server.');
    }
  }

  static Future<RainfallPrediction> predict({
    required String districtId,
    required int year,
  }) async {
    final normalizedId = districtId.trim();
    if (normalizedId.isEmpty) {
      throw const RainfallApiException('Please select a district first.');
    }
    if (year < minSupportedYear || year > maxSupportedYear) {
      throw const RainfallApiException(
        'Unsupported forecast year. Select a year between $minSupportedYear and $maxSupportedYear.',
      );
    }

    final uri = _buildUri('/rainfall/predict');
    try {
      final response = await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'district_id': normalizedId,
              'year': year,
            }),
          )
          .timeout(_requestTimeout);

      if (response.statusCode != 200) {
        throw RainfallApiException(
          _extractErrorMessage(response.body, response.statusCode),
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const RainfallApiException(
          'Invalid rainfall prediction payload from server.',
        );
      }
      return RainfallPrediction.fromJson(decoded);
    } on RainfallApiException {
      rethrow;
    } on TimeoutException {
      throw const RainfallApiException(
        'Rainfall prediction request timed out after 15 seconds.',
        isNetworkOrTimeout: true,
      );
    } on SocketException {
      throw const RainfallApiException(
        'Unable to reach the rainfall prediction server.',
        isNetworkOrTimeout: true,
      );
    } on http.ClientException {
      throw const RainfallApiException(
        'Network error while fetching rainfall prediction.',
        isNetworkOrTimeout: true,
      );
    } on FormatException catch (e) {
      throw RainfallApiException(
        'Unexpected rainfall response format: ${e.message}',
      );
    }
  }

  static String _extractErrorMessage(String body, int statusCode) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['detail'] != null) {
        return decoded['detail'].toString();
      }
    } catch (_) {}
    return 'Rainfall API returned status $statusCode.';
  }
}
