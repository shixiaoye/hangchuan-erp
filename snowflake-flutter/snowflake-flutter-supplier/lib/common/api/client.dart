import 'package:dio/dio.dart';
import '../config/app_env.dart';
import '../utils/storage.dart';
import 'api_response.dart';

/// 供应商门户 API 客户端（对齐小程序 request.js：/supplier/*、/wechat/supplier/* 使用供应商 Token）
class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;

  /// 登录失效回调（由 main.dart 注册，用于跳转登录页；对齐小程序 request.js 的 code===401 处理）
  static void Function()? onUnauthorized;

  /// 防止同一批并发 401 重复触发跳转
  static bool _redirecting = false;

  /// Token 失效统一处理（HTTP 401 或业务码 401）：清除凭证并跳转登录页
  static void handleUnauthorized() {
    Storage.supplierToken = null;
    Storage.supplierInfo = null;
    if (_redirecting) return;
    _redirecting = true;
    onUnauthorized?.call();
    // 2 秒后允许再次触发（如重新登录后再遇 401）
    Future.delayed(const Duration(seconds: 2), () => _redirecting = false);
  }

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

    _dio.interceptors.add(SupplierAuthInterceptor());
    _dio.interceptors.add(LogInterceptor(
      requestBody: true,
      responseBody: true,
      logPrint: (o) => print('[API] $o'),
    ));
  }

  // 不需要 Token 的白名单路径
  static const _noAuthPaths = [
    '/supplier/login',
    '/supplier/wechatLogin',
    '/supplier/bindWechat',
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
      final response =
          await _dio.put(path, data: data, queryParameters: queryParameters);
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
    return ApiResponse(code: 200, data: data as T?);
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

/// 供应商认证拦截器：使用 supplierToken（对齐小程序 supplierToken）
class SupplierAuthInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (ApiClient._needsAuth(options.path)) {
      final token = Storage.supplierToken;
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    // 网关统一返回 HTTP 200，业务码 401 表示令牌失效（对齐小程序 request.js）
    final data = response.data;
    if (data is Map<String, dynamic> && data['code'] == 401) {
      ApiClient.handleUnauthorized();
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == 401) {
      ApiClient.handleUnauthorized();
    }
    handler.next(err);
  }
}
