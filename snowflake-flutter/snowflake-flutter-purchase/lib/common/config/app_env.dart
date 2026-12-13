/// 运行环境与 API 地址配置（编译期常量，构建时通过 --dart-define 指定）。
///
/// 三套环境：
///   dev  —— 本机开发网关（默认）
///   test —— 测试服务器
///   prod —— 生产服务器（暂无，必须显式传 API_BASE）
///
/// 用法：
///   flutter run --dart-define=APP_ENV=test
///   flutter build apk --release --dart-define=APP_ENV=test
///   flutter build apk --release --dart-define=APP_ENV=prod \
///       --dart-define=API_BASE=https://<生产域名>
///
/// 不传 APP_ENV 时默认 dev；API_BASE 非空时优先于预设地址。
enum AppEnv { dev, test, prod }

class AppConfig {
  AppConfig._();

  static const String _envName =
      String.fromEnvironment('APP_ENV', defaultValue: 'dev');
  static const String _overrideBase =
      String.fromEnvironment('API_BASE', defaultValue: '');

  /// 预设地址：开发=本机网关；测试=测试机直连；生产留空（无生产服务器）。
  static const Map<AppEnv, String> _presetBaseUrls = {
    AppEnv.dev: 'http://127.0.0.1:8080',
    AppEnv.test: 'https://api.example.com',
    AppEnv.prod: '',
  };

  /// 当前环境（APP_ENV 非法值回落到 dev）。
  static AppEnv get env {
    switch (_envName) {
      case 'test':
        return AppEnv.test;
      case 'prod':
        return AppEnv.prod;
      default:
        return AppEnv.dev;
    }
  }

  /// API 基础地址：API_BASE 覆盖 > 环境预设地址。
  static String get apiBaseUrl {
    if (_overrideBase.isNotEmpty) {
      return _overrideBase;
    }
    final preset = _presetBaseUrls[env] ?? '';
    if (preset.isEmpty) {
      // 构建脚本已在 prod 缺少 API_BASE 时拦截，这里兜底避免静默连错环境。
      throw StateError(
        '生产环境 API 地址未配置：构建时请传 --dart-define=API_BASE=https://<生产域名>',
      );
    }
    return preset;
  }

  /// 上传接口与业务接口同源（均走网关）。
  static String get uploadBaseUrl => apiBaseUrl;
}
