import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../constants/api_constants.dart';
import '../errors/failures.dart';

/// Core HTTP client handling auth headers, request/response logging, and error mapping.
class ApiClient {
  static final ApiClient shared = ApiClient();

  http.Client _client;
  String? _authToken;

  ApiClient([http.Client? client]) : _client = client ?? http.Client();

  String? get token => _authToken;

  void setHttpClient(http.Client client) {
    _client = client;
  }

  void setToken(String? token) {
    _authToken = token;
  }

  Map<String, String> _headers([Map<String, String>? extra]) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (_authToken != null && _authToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_authToken';
    }
    if (extra != null) headers.addAll(extra);
    return headers;
  }

  Uri _uri(String endpoint, [Map<String, dynamic>? queryParameters]) {
    final cleanPath = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    final uri = Uri.parse('${ApiConstants.baseUrl}$cleanPath');
    if (queryParameters == null || queryParameters.isEmpty) return uri;
    return uri.replace(
      queryParameters: queryParameters.map((k, v) => MapEntry(k, v.toString())),
    );
  }

  Future<dynamic> get(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
  }) {
    return _send(
      'GET',
      _uri(endpoint, queryParameters),
      (uri, headers) => _client.get(uri, headers: headers),
    );
  }

  Future<dynamic> post(
    String endpoint, {
    dynamic body,
    Map<String, String>? headers,
  }) {
    return _send(
      'POST',
      _uri(endpoint),
      (uri, mergedHeaders) => _client.post(
        uri,
        headers: mergedHeaders,
        body: body != null ? jsonEncode(body) : null,
      ),
      body: body,
      extraHeaders: headers,
    );
  }

  Future<dynamic> patch(String endpoint, {dynamic body}) {
    return _send(
      'PATCH',
      _uri(endpoint),
      (uri, headers) => _client.patch(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      ),
      body: body,
    );
  }

  Future<dynamic> delete(String endpoint) {
    return _send(
      'DELETE',
      _uri(endpoint),
      (uri, headers) => _client.delete(uri, headers: headers),
    );
  }

  Future<dynamic> _send(
    String method,
    Uri uri,
    Future<http.Response> Function(Uri uri, Map<String, String> headers)
    request, {
    dynamic body,
    Map<String, String>? extraHeaders,
  }) async {
    final headers = _headers(extraHeaders);
    _logRequest(method, uri, headers: headers, body: body);
    final sw = Stopwatch()..start();
    try {
      final response = await request(
        uri,
        headers,
      ).timeout(const Duration(seconds: 60));
      sw.stop();
      _logResponse(method, uri, response, durationMs: sw.elapsedMilliseconds);
      return _processResponse(response);
    } on SocketException catch (e) {
      sw.stop();
      _logError(method, uri, e, durationMs: sw.elapsedMilliseconds);
      throw NetworkFailure('No internet connection', cause: e);
    } on Failure {
      rethrow;
    } catch (e) {
      sw.stop();
      _logError(method, uri, e, durationMs: sw.elapsedMilliseconds);
      throw NetworkFailure('Unexpected network error', cause: e);
    }
  }

  dynamic _processResponse(http.Response response) {
    final statusCode = response.statusCode;
    dynamic decoded;
    if (response.body.isNotEmpty) {
      try {
        decoded = jsonDecode(response.body);
      } catch (_) {}
    }

    if (statusCode >= 200 && statusCode < 300) {
      if (decoded is Map<String, dynamic> && decoded.containsKey('data')) {
        return decoded['data'];
      }
      return decoded;
    }

    String message = 'HTTP Request failed with status $statusCode';
    if (decoded is Map<String, dynamic> && decoded['error'] is Map) {
      final errorMap = decoded['error'] as Map<String, dynamic>;
      final baseMsg = errorMap['message']?.toString();
      final details = errorMap['details'];
      if (details is List && details.isNotEmpty) {
        final detailMsgs = <String>[];
        for (final item in details) {
          if (item is Map) {
            final field = item['field']?.toString();
            final fieldMsg = item['message']?.toString();
            if (fieldMsg != null) {
              detailMsgs.add(field != null ? '$field: $fieldMsg' : fieldMsg);
            }
          } else if (item is String &&
              item != 'string' &&
              item.trim().isNotEmpty) {
            detailMsgs.add(item.trim());
          }
        }
        if (detailMsgs.isNotEmpty) {
          message = detailMsgs.join(', ');
        } else if (baseMsg != null && baseMsg.isNotEmpty) {
          message = baseMsg;
        }
      } else if (baseMsg != null && baseMsg.isNotEmpty) {
        message = baseMsg;
      }
    } else if (decoded is Map<String, dynamic> &&
        decoded['message'] != null &&
        decoded['message'].toString().trim().isNotEmpty) {
      message = decoded['message'].toString().trim();
    }

    if (statusCode == 400) {
      throw ValidationFailure(message);
    } else if (statusCode == 401 || statusCode == 403) {
      throw AuthFailure(message, null, statusCode);
    } else if (statusCode == 409) {
      throw ConflictFailure(message);
    } else if (statusCode == 429) {
      throw NetworkFailure(
        message != 'HTTP Request failed with status 429'
            ? message
            : 'Too many requests. Cooldown active, please wait.',
        statusCode: 429,
      );
    } else {
      throw NetworkFailure(message, statusCode: statusCode);
    }
  }

  void _logRequest(
    String method,
    Uri uri, {
    Map<String, String>? headers,
    dynamic body,
  }) {
    if (kReleaseMode) return;
    final buffer = StringBuffer();
    buffer.writeln('\n============= [API REQUEST] 🚀 ==============');
    buffer.writeln('Endpoint: $method ${uri.replace(query: '').toString()}');
    if (headers != null && headers.isNotEmpty) {
      buffer.writeln('Headers : ${headers.keys.join(', ')}');
    }
    buffer.writeln('Payload : <redacted>');
    buffer.write('========================');
    debugPrint(buffer.toString());
  }

  void _logResponse(
    String method,
    Uri uri,
    http.Response response, {
    int? durationMs,
  }) {
    if (kReleaseMode) return;
    final buffer = StringBuffer();
    final status = response.statusCode;
    final isSuccess = status >= 200 && status < 300;
    final icon = isSuccess ? '✅ [API RESPONSE]' : '⚠️ [API ERROR RESPONSE]';
    final dur = durationMs != null ? ' (${durationMs}ms)' : '';
    buffer.writeln('\n-------------------- $icon --------------------');
    buffer.writeln('Status  : $status$dur');
    buffer.writeln('Endpoint: $method ${uri.replace(query: '').toString()}');
    buffer.writeln('Response: ${_responseForLog(response.body)}');
    buffer.write('------------------------------------------');
    debugPrint(buffer.toString());
  }

  String _responseForLog(String body) {
    if (body.isEmpty) return '<empty>';
    try {
      final decoded = jsonDecode(body);
      return const JsonEncoder.withIndent(
        '  ',
      ).convert(_redactSensitiveFields(decoded));
    } catch (_) {
      return body;
    }
  }

  dynamic _redactSensitiveFields(dynamic value) {
    const sensitiveKeys = {
      'otp',
      'token',
      'accesstoken',
      'refreshtoken',
      'authorization',
      'password',
      'secret',
      'phone',
      'mobilenumber',
      'phonenumber',
    };
    if (value is Map) {
      return value.map((key, item) {
        final normalizedKey = key.toString().toLowerCase().replaceAll(
          RegExp(r'[^a-z0-9]'),
          '',
        );
        return MapEntry(
          key,
          sensitiveKeys.contains(normalizedKey)
              ? '<redacted>'
              : _redactSensitiveFields(item),
        );
      });
    }
    if (value is List) return value.map(_redactSensitiveFields).toList();
    return value;
  }

  void _logError(String method, Uri uri, Object error, {int? durationMs}) {
    if (kReleaseMode) return;
    final dur = durationMs != null ? ' (${durationMs}ms)' : '';
    debugPrint(
      '\n------------ ❌ [API NETWORK ERROR] ----------\n'
      'Status  : FAILED$dur\n'
      'Endpoint: $method ${uri.replace(query: '').toString()}\n'
      'Error   : ${error.runtimeType}\n'
      '----------------------------------------',
    );
  }
}
