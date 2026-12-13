import 'dart:io';
import 'package:dio/dio.dart';
import '../config/app_env.dart';
import '../utils/storage.dart';

/// 文件上传 API（→ Go Gateway）
/// 上传文件到阿里云 OSS，返回 CDN URL
class UploadApi {
  // 上传网关地址与业务接口同源，按 APP_ENV 切换（dev/test/prod）
  static String get _uploadBaseUrl => AppConfig.uploadBaseUrl;

  /// 上传图片，返回 CDN URL
  static Future<String?> uploadImage(File file) async {
    return _upload(file, 'image');
  }

  /// 上传任意文件（图片/PDF/Word 等），返回 CDN URL
  static Future<String?> uploadFile(File file, {String? fileName}) async {
    return _upload(file, 'image', fileName: fileName);
  }

  /// 上传语音，返回 CDN URL
  static Future<String?> uploadVoice(File file) async {
    return _upload(file, 'voice');
  }

  /// 通用上传（OSS 不限制文件类型，仅按目录归档）
  static Future<String?> _upload(File file, String category,
      {String? fileName}) async {
    try {
      final token = Storage.token;
      final name = fileName ?? file.path.split('/').last;
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(file.path, filename: name),
      });
      final response = await Dio().post(
        '$_uploadBaseUrl/api/upload/$category',
        data: formData,
        options: Options(headers: {
          'Authorization': 'Bearer $token',
        }),
      );
      final data = response.data;
      if (data is Map && data['code'] == 200) {
        return data['data'] as String?;
      }
    } catch (e) {
      print('[UploadApi] Upload failed: $e');
    }
    return null;
  }
}
