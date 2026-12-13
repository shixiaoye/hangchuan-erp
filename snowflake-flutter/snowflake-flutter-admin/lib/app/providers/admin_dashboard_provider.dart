import 'package:flutter/foundation.dart';
import '../api/finance_api.dart';
import '../api/production_api.dart';
import '../api/warehouse_api.dart';
import '../api/contract_api.dart';
import '../api/follow_up_api.dart';

/// 管理端看板数据（收支 + 生产 + 仓库 + 待审合同）
class AdminDashboardProvider extends ChangeNotifier {
  bool _loading = false;
  Map<String, dynamic>? _finance;
  Map<String, dynamic>? _production;
  Map<String, dynamic>? _warehouse;
  int _pendingContractCount = 0;
  int _followUpTotal = 0;

  bool get loading => _loading;
  Map<String, dynamic>? get finance => _finance;
  Map<String, dynamic>? get production => _production;
  Map<String, dynamic>? get warehouse => _warehouse;
  int get pendingContractCount => _pendingContractCount;

  /// 跟进总数（全部业务员的跟进记录）
  int get followUpTotal => _followUpTotal;

  /// 待审核合同数
  int get pendingReviewCount {
    final f = _finance;
    if (f == null) return _pendingContractCount;
    return _pendingContractCount;
  }

  /// 当月收入（合同金额）
  double get monthContractAmount {
    final v = _finance?['contractAmount'];
    return v is num ? v.toDouble() : 0;
  }

  /// 当月已收
  double get monthPaidAmount {
    final v = _finance?['paidAmount'];
    return v is num ? v.toDouble() : 0;
  }

  /// 当月合同数
  int get monthContractCount {
    final v = _finance?['contractCount'];
    return v is num ? v.toInt() : 0;
  }

  /// 当月未收
  double get monthUnpaidAmount {
    final v = _finance?['unpaidAmount'];
    return v is num ? v.toDouble() : 0;
  }

  /// 近 12 个月趋势
  List<dynamic> get trend {
    final t = _finance?['trend'];
    return t is List ? t : const [];
  }

  /// 并行加载全部看板数据
  Future<void> load({bool refresh = false}) async {
    if (_loading) return;
    _loading = true;
    if (refresh) notifyListeners();

    // 并行请求，任一失败不影响其他模块
    final results = await Future.wait([
      FinanceApi.stats(),
      ProductionApi.statistics(),
      WarehouseApi.inventoryStats(),
      ContractApi.list(pageNum: 1, pageSize: 1, status: 0),
      FollowUpApi.list(pageNum: 1, pageSize: 1),
    ]);

    if (results[0].isSuccess) _finance = results[0].data;
    if (results[1].isSuccess) _production = results[1].data;
    if (results[2].isSuccess) _warehouse = results[2].data;
    if (results[3].isSuccess) {
      final data = results[3].data;
      final total = data?['total'];
      if (total is num) _pendingContractCount = total.toInt();
    }
    if (results[4].isSuccess) {
      final data = results[4].data;
      final total = data?['total'];
      if (total is num) _followUpTotal = total.toInt();
    }

    _loading = false;
    notifyListeners();
  }
}
