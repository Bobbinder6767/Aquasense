import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

const cloudUrl = 'https://aquasense-c0ln.onrender.com';

// Only for read-only inference and health checks. Never retry writes here.
Future<http.Response> mlRequest(Uri uri, [Map<String, dynamic>? input]) async {
  final body = input == null ? null : jsonEncode(input);
  for (var attempt = 0; ; attempt++) {
    final client = http.Client();
    try {
      final pending = body == null
          ? client.get(uri)
          : client.post(
              uri,
              headers: const {'Content-Type': 'application/json'},
              body: body,
            );
      final response = await pending.timeout(
        Duration(seconds: attempt == 0 ? 65 : 25),
      );
      final waking =
          response.statusCode == 200 &&
          response.body.trimLeft().startsWith('<');
      if (!waking && !const {502, 503, 504}.contains(response.statusCode))
        return response;
      if (attempt > 0) {
        if (waking) throw const SocketException('Service is starting');
        return response;
      }
    } on TimeoutException {
      if (attempt > 0) rethrow;
    } on SocketException {
      if (attempt > 0) rethrow;
    } on http.ClientException {
      if (attempt > 0) rethrow;
    } finally {
      client.close();
    }
    await Future<void>.delayed(const Duration(seconds: 2));
  }
}

String apiMessage(http.Response response) {
  if (response.statusCode >= 500)
    return 'Prediction service temporarily unavailable. Please retry.';
  try {
    final data = jsonDecode(response.body);
    if (data is Map && data['detail'] != null) return data['detail'].toString();
  } on FormatException {
    /* Non-JSON proxy error. */
  }
  return 'API request failed (${response.statusCode}).';
}
