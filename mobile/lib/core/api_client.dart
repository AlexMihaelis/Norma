import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// База API: на Android-эмуляторе localhost хоста - это 10.0.2.2.
class ApiConfig {
  static const _fromEnvironment = String.fromEnvironment('API_BASE_URL');

  static String get baseUrl {
    if (_fromEnvironment.isNotEmpty) {
      return _fromEnvironment;
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:5150/api/v1';
    }

    return 'http://localhost:5150/api/v1';
  }
}

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

/// Тонкий HTTP-клиент над API: токен, JSON и понятные ошибки.
class ApiClient {
  ApiClient({String? baseUrl, http.Client? httpClient})
    : baseUrl = baseUrl ?? ApiConfig.baseUrl,
      _http = httpClient ?? http.Client();

  final String baseUrl;
  String? token;

  /// Подменяется в тестах: так экраны проверяются без сети.
  final http.Client _http;

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, query: query);

  Future<dynamic> post(String path, {Object? body}) =>
      _send('POST', path, body: body);

  Future<dynamic> put(String path, {Object? body}) =>
      _send('PUT', path, body: body);

  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

    try {
      late http.Response response;

      switch (method) {
        case 'GET':
          response = await _http
              .get(uri, headers: headers)
              .timeout(const Duration(seconds: 25));
          break;
        case 'POST':
          response = await _http
              .post(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(const Duration(seconds: 30));
          break;
        case 'PUT':
          response = await _http
              .put(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(const Duration(seconds: 30));
          break;
        case 'DELETE':
          response = await _http
              .delete(uri, headers: headers)
              .timeout(const Duration(seconds: 25));
          break;
        default:
          throw UnsupportedError('Метод $method не поддерживается');
      }

      final text = utf8.decode(response.bodyBytes);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return text.trim().isEmpty ? null : jsonDecode(text);
      }

      throw ApiException(
        response.statusCode,
        _problem(text, response.statusCode),
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        0,
        'Сервер не ответил. Проверь, что API запущен (http://localhost:5150/api/v1/health).',
      );
    } on http.ClientException {
      throw const ApiException(
        0,
        'Сервер не ответил. Проверь, что API запущен (http://localhost:5150/api/v1/health).',
      );
    } catch (error) {
      throw ApiException(0, 'Не удалось выполнить запрос: $error');
    }
  }

  String _problem(String body, int status) {
    try {
      final parsed = jsonDecode(body);

      if (parsed is Map) {
        final errors = parsed['errors'];
        if (errors is Map && errors.isNotEmpty) {
          final first = errors.values.first;
          if (first is List && first.isNotEmpty) {
            return first.first.toString();
          }
          return first.toString();
        }

        final title = parsed['title'];
        if (title is String && title.isNotEmpty) {
          final detail = parsed['detail'];
          return detail is String && detail.isNotEmpty
              ? '$title: $detail'
              : title;
        }

        final message = parsed['message'];
        if (message is String && message.isNotEmpty) {
          return message;
        }
      }
    } catch (_) {
      // Ниже отдадим общий текст.
    }

    return switch (status) {
      401 => 'Требуется вход в аккаунт.',
      403 => 'Нет доступа.',
      404 => 'Не найдено.',
      429 => 'Слишком часто. Подожди пару минут и попробуй снова.',
      _ => 'Ошибка сервера ($status).',
    };
  }
}
