import 'dart:convert';

import 'package:frontend/app/common/transcript/english_caption_fetcher.dart';
import 'package:http/http.dart' as http;

HttpExchange createDefaultCaptionHttpExchange({http.Client? client}) {
  final c = client ?? http.Client();
  return ({
    required String method,
    required Uri uri,
    Map<String, String>? headers,
    String? body,
  }) async {
    late http.Response res;
    if (method.toUpperCase() == 'POST') {
      res = await c.post(uri, headers: headers, body: body);
    } else {
      res = await c.get(uri, headers: headers);
    }
    if (res.statusCode == 403) {
      throw Exception('blocked 403');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}: ${res.body}');
    }
    return res.body;
  };
}

EnglishCaptionFetcher createDefaultEnglishCaptionFetcher({http.Client? client}) {
  return EnglishCaptionFetcher(
    httpExchange: createDefaultCaptionHttpExchange(client: client),
  );
}

/// Exposed for tests that need to assert JSON encoding helpers.
String playerRequestBody(String videoId) => jsonEncode({
      'context': {
        'client': {'clientName': 'WEB', 'clientVersion': '2.20240101.00.00'}
      },
      'videoId': videoId,
    });
