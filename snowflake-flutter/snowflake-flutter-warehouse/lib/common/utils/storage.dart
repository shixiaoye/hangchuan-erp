import 'package:shared_preferences/shared_preferences.dart';

class Storage {
  static late SharedPreferences _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // Token
  static String? get token => _prefs.getString('app_token');
  static set token(String? value) {
    if (value != null) {
      _prefs.setString('app_token', value);
    } else {
      _prefs.remove('app_token');
    }
  }

  // User info (stored as JSON string)
  static String? get userInfo => _prefs.getString('user_info');
  static set userInfo(String? value) {
    if (value != null) {
      _prefs.setString('user_info', value);
    } else {
      _prefs.remove('user_info');
    }
  }

  // 记住的账号（登录页“记住账户”，退出登录时保留）
  static String? get account => _prefs.getString('remembered_account');
  static set account(String? value) {
    if (value != null) {
      _prefs.setString('remembered_account', value);
    } else {
      _prefs.remove('remembered_account');
    }
  }

  // Generic helpers
  static Future<void> setString(String key, String value) async {
    await _prefs.setString(key, value);
  }

  static String? getString(String key) => _prefs.getString(key);

  static Future<void> setBool(String key, bool value) async {
    await _prefs.setBool(key, value);
  }

  static bool? getBool(String key) => _prefs.getBool(key);

  static Future<void> remove(String key) async {
    await _prefs.remove(key);
  }

  static Future<void> clear() async {
    await _prefs.clear();
  }
}
