import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../config/app_env.dart';
import '../utils/storage.dart';
import 'api_response.dart';

class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;

  late final Dio _dio;

  // API 基础地址按 APP_ENV 切换（dev/test/prod），详见 lib/common/config/app_env.dart
  // 对外暴露 baseUrl，供版本检测等公共模块复用
  static String get apiBaseUrl => AppConfig.apiBaseUrl;

  ApiClient._internal() {
    _dio = Dio(BaseOptions(
      baseUrl: apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: {
        'Content-Type': 'application/json',
      },
    ));

    _dio.interceptors.add(AuthInterceptor());
    _dio.interceptors.add(LogInterceptor(
      requestBody: true,
      responseBody: true,
      logPrint: (o) => print('[API] $o'),
    ));
  }

  // 不需要 Token 的白名单路径
  static const _noAuthPaths = [
    '/api/auth/login',
    '/api/auth/captchaImage',
  ];

  /// 登录失效回调，由 APP 层注册（清理登录态 + 跳转登录页）
  static VoidCallback? onUnauthorized;
  static DateTime? _lastUnauthorizedAt;

  /// 并发请求同时返回 401 时只触发一次，避免重复跳转
  static void _triggerUnauthorized() {
    final now = DateTime.now();
    if (_lastUnauthorizedAt != null &&
        now.difference(_lastUnauthorizedAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastUnauthorizedAt = now;
    onUnauthorized?.call();
  }

  static bool _needsAuth(String path) {
    // 白名单必须前缀精确匹配，避免任意包含登录串的路径被误放行
    return !_noAuthPaths.any((p) => path == p || path.startsWith('$p?'));
  }

  Future<ApiResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJsonT,
  }) async {
    try {
      final response = await _dio.get(path, queryParameters: queryParameters);
      return _parseResponse(response.data, fromJsonT);
    } on DioException catch (e) {
      return _handleError(e);
    }
  }

  Future<ApiResponse<T>> post<T>(
    String path, {
    dynamic data,
    T Function(dynamic)? fromJsonT,
  }) async {
    try {
      final response = await _dio.post(path, data: data);
      return _parseResponse(response.data, fromJsonT);
    } on DioException catch (e) {
      return _handleError(e);
    }
  }

  Future<ApiResponse<T>> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJsonT,
  }) async {
    try {
      final response = await _dio.put(path, data: data, queryParameters: queryParameters);
      return _parseResponse(response.data, fromJsonT);
    } on DioException catch (e) {
      return _handleError(e);
    }
  }

  Future<ApiResponse<T>> delete<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJsonT,
  }) async {
    try {
      final response = await _dio.delete(path, queryParameters: queryParameters);
      return _parseResponse(response.data, fromJsonT);
    } on DioException catch (e) {
      return _handleError(e);
    }
  }

  ApiResponse<T> _parseResponse<T>(
    dynamic data,
    T Function(dynamic)? fromJsonT,
  ) {
    if (data is Map<String, dynamic>) {
      final res = ApiResponse<T>.fromJson(data, fromJsonT);
      // 后端鉴权失败统一返回 HTTP 200 + body.code=401，必须在业务码层判断
      if (res.code == 401) {
        Storage.clear();
        _triggerUnauthorized();
      }
      return res;
    }
    return ApiResponse(code: 200, data: data as T?);
  }

  ApiResponse<T> _handleError<T>(DioException e) {
    if (e.response?.statusCode == 401) {
      // HTTP 层 401（网关/服务直接拒绝）同样要清理登录态并跳登录页
      Storage.clear();
      _triggerUnauthorized();
      return ApiResponse(code: 401, msg: '登录已过期，请重新登录');
    }
    return ApiResponse(
      code: e.response?.statusCode ?? 500,
      msg: e.message ?? '网络请求失败',
    );
  }
}

class AuthInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (ApiClient._needsAuth(options.path)) {
      final token = Storage.token;
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == 401) {
      Storage.clear();
      ApiClient._triggerUnauthorized();
    }
    handler.next(err);
  }
}
