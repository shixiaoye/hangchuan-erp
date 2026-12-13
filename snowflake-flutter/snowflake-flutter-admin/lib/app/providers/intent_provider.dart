import 'package:flutter/material.dart' hide Intent;
import '../api/intent_api.dart';
import '../models/intent.dart';

class IntentProvider extends ChangeNotifier {
  List<Intent> _intents = [];
  bool _loading = false;

  List<Intent> get intents => _intents;
  bool get loading => _loading;

  /// 加载意向列表
  Future<void> loadIntents({int? customerId}) async {
    _loading = true;
    notifyListeners();

    final res = await IntentApi.list(customerId: customerId);
    if (res.isSuccess && res.data != null) {
      _intents = res.data!
          .map((e) => Intent.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    _loading = false;
    notifyListeners();
  }

  /// 创建意向
  Future<bool> createIntent(Map<String, dynamic> data) async {
    final res = await IntentApi.create(data);
    return res.isSuccess;
  }
}
