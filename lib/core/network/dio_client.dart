import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class ProviderHttpException implements Exception {
  final String message;
  final int? statusCode;
  final bool isTimeout;
  final bool isRateLimit;

  const ProviderHttpException({
    required this.message,
    this.statusCode,
    this.isTimeout = false,
    this.isRateLimit = false,
  });

  @override
  String toString() => message;
}

/// Shared Dio HTTP client with generous 20-second transport timeouts (per-engine
/// timeouts are enforced by SearchOrchestrator), polite User-Agent headers,
/// single transient retry, and clean error mapping.
class DioClient {
  late final Dio dio;

  DioClient({Duration timeout = const Duration(seconds: 20)}) {
    final headers = <String, dynamic>{
      'Accept': 'application/json, text/plain, application/xml, */*',
    };
    if (!kIsWeb) {
      headers['User-Agent'] =
          'Idris/1.0.0 (Multimodal Reverse Search Utility; mailto:research@idris.local)';
    }

    dio = Dio(
      BaseOptions(
        connectTimeout: timeout,
        receiveTimeout: timeout,
        sendTimeout: timeout,
        headers: headers,
        validateStatus: (status) => status != null && status >= 200 && status < 300,
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onError: (DioException error, ErrorInterceptorHandler handler) async {
          final req = error.requestOptions;
          final retries = (req.extra['retry_count'] as int?) ?? 0;
          final shouldRetry = retries < 1 &&
              req.method.toUpperCase() == 'GET' &&
              (error.type == DioExceptionType.connectionError ||
                  error.response?.statusCode == 502 ||
                  error.response?.statusCode == 503);

          if (shouldRetry) {
            req.extra['retry_count'] = retries + 1;
            await Future<void>.delayed(const Duration(milliseconds: 250));
            try {
              final response = await dio.fetch<dynamic>(req);
              return handler.resolve(response);
            } on DioException catch (retryErr) {
              return handler.next(retryErr);
            }
          }
          return handler.next(error);
        },
      ),
    );
  }

  static ProviderHttpException mapError(Object error) {
    if (error is ProviderHttpException) return error;
    if (error is DioException) {
      final code = error.response?.statusCode;
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return ProviderHttpException(
          message: 'Request timed out',
          statusCode: code,
          isTimeout: true,
        );
      }
      if (code == 429) {
        return const ProviderHttpException(
          message: 'Rate limit reached (HTTP 429)',
          statusCode: 429,
          isRateLimit: true,
        );
      }
      if (code == 401 || code == 403) {
        return ProviderHttpException(
          message: 'Unauthorized / invalid API key (HTTP $code)',
          statusCode: code,
        );
      }
      return ProviderHttpException(
        message: error.message ?? 'Network request failed',
        statusCode: code,
      );
    }
    return ProviderHttpException(message: error.toString());
  }
}
