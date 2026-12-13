import 'package:dio/dio.dart';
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

  static bool _needsAuth(String path) {
    return !_noAuthPaths.any((p) => path.contains(p));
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
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJsonT,
  }) async {
    try {
      final response = await _dio.post(path, data: data, queryParameters: queryParameters);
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
    T Function(dynamic)? fromJsonT,
  }) async {
    try {
      final response = await _dio.delete(path);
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
      return ApiResponse.fromJson(data, fromJsonT);
    }
    // 非 Map 响应（如网关/服务的 404 纯文本、502 HTML）：类型不匹配时强转会抛
    // TypeError 导致页面红屏，这里统一安全兜底，不抛异常
    if (data is T) {
      return ApiResponse(code: 200, data: data);
    }
    return ApiResponse(code: 200, msg: '响应格式异常', data: null);
  }

  ApiResponse<T> _handleError<T>(DioException e) {
    if (e.response?.statusCode == 401) {
      // Token 过期，触发登录跳转（在 APP 层处理）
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
      // 只清登录态，保留「记住的账号」方便下次快速登录
      Storage.token = null;
      Storage.userInfo = null;
    }
    handler.next(err);
  }
}
