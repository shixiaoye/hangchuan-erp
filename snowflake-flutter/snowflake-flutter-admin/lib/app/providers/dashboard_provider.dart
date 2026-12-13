import 'package:flutter/material.dart';
import '../api/customer_api.dart';
import '../api/follow_up_api.dart';
import '../models/customer.dart';
import '../models/follow_up.dart';

class DashboardProvider extends ChangeNotifier {
  bool _loading = false;
  int _followUpCount = 0; // 待跟进 (follow_status=2)
  int _intentionCount = 0; // 意向客户 (follow_status=4)
  int _successCount = 0; // 完成跟进 (follow_status=6)
  int _totalFollowUpCount = 0; // 所有
  List<FollowUp> _todayFollowUps = [];
  List<Customer> _keyCompanies = [];

  bool get loading => _loading;
  int get followUpCount => _followUpCount;
  int get intentionCount => _intentionCount;
  int get successCount => _successCount;
  int get totalFollowUpCount => _totalFollowUpCount;
  List<FollowUp> get todayFollowUps => _todayFollowUps;
  List<Customer> get keyCompanies => _keyCompanies;

  Future<void> loadDashboard() async {
    _loading = true;
    notifyListeners();

    // 并行加载统计数据
    await Future.wait([
      _loadStats(),
      _loadTodayFollowUps(),
      _loadKeyCompanies(),
    ]);

    _loading = false;
    notifyListeners();
  }

  Future<void> _loadStats() async {
    final res = await FollowUpApi.statusCount();
    if (res.isSuccess && res.data != null) {
      _followUpCount = res.data!['followUp'] as int? ?? 0;
      _intentionCount = res.data!['intention'] as int? ?? 0;
      _successCount = res.data!['success'] as int? ?? 0;
      _totalFollowUpCount = res.data!['total'] as int? ?? 0;
    }
  }

  Future<void> _loadTodayFollowUps() async {
    final res = await FollowUpApi.todayList();
    if (res.isSuccess && res.data != null) {
      _todayFollowUps = res.data!
          .map((e) => FollowUp.fromJson(e as Map<String, dynamic>))
          .toList();
    }
  }

  Future<void> _loadKeyCompanies() async {
    final res = await CustomerApi.keyCompanies();
    if (res.isSuccess && res.data != null) {
      _keyCompanies = res.data!
          .map((e) => Customer.fromJson(e as Map<String, dynamic>))
          .toList();
    }
  }
}
