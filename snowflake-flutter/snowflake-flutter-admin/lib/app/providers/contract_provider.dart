import 'package:flutter/material.dart';
import '../api/contract_api.dart';
import '../models/contract.dart';

class ContractProvider extends ChangeNotifier {
  List<Contract> _contracts = [];
  Contract? _currentContract;
  bool _loading = false;
  bool _loadingMore = false;
  int _total = 0;
  int _pageNum = 1;
  final int _pageSize = 10;
  bool _hasMore = true;
  String _query = '';
  int _status = 0; // 0=全部
  int _loadGen = 0; // 请求代际计数器，避免竞态

  List<Contract> get contracts => _contracts;
  Contract? get currentContract => _currentContract;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get hasMore => _hasMore;
  int get total => _total;
  String get query => _query;
  int get status => _status;

  void setQuery(String q) {
    _query = q;
  }

  void setStatus(int s) {
    _status = s;
  }

  /// 加载合同列表
  Future<void> loadContracts({bool refresh = false}) async {
    if (refresh) {
      _pageNum = 1;
      _contracts.clear();
      _hasMore = true;
    } else if (_loading || !_hasMore) {
      return;
    }

    if (refresh || _pageNum == 1) {
      _loading = true;
    } else {
      _loadingMore = true;
    }
    notifyListeners();

    final int gen = ++_loadGen;

    final res = await ContractApi.list(
      pageNum: _pageNum,
      pageSize: _pageSize,
      query: _query.isNotEmpty ? _query : null,
      status: _status > 0 ? _status : null,
    );

    // 如果已经有更新的请求，丢弃过期响应
    if (gen != _loadGen) {
      _loading = false;
      _loadingMore = false;
      notifyListeners();
      return;
    }

    if (res.isSuccess && res.data != null) {
      final rows = (res.data!['rows'] as List<dynamic>?)
              ?.map((e) => Contract.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [];
      _total = res.data!['total'] as int? ?? 0;
      _contracts.addAll(rows);
      _pageNum++;
      _hasMore = _contracts.length < _total;
    }

    _loading = false;
    _loadingMore = false;
    notifyListeners();
  }

  /// 搜索（重置查询条件后重新加载）
  Future<void> search(String query) async {
    _query = query;
    await loadContracts(refresh: true);
  }

  /// 切换状态筛选
  Future<void> filterByStatus(int status) async {
    _status = status;
    await loadContracts(refresh: true);
  }

  /// 刷新（重置所有条件）
  Future<void> refresh() async {
    await loadContracts(refresh: true);
  }

  /// 加载合同详情
  Future<void> loadDetail(int id) async {
    _loading = true;
    notifyListeners();

    final res = await ContractApi.detail(id);
    if (res.isSuccess && res.data != null) {
      _currentContract = Contract.fromJson(res.data!);
    }

    _loading = false;
    notifyListeners();
  }

  /// 创建合同
  Future<bool> createContract(Map<String, dynamic> data) async {
    final res = await ContractApi.create(data);
    return res.isSuccess;
  }

  /// 更新合同
  Future<bool> updateContract(int id, Map<String, dynamic> data) async {
    final res = await ContractApi.update(id, data);
    return res.isSuccess;
  }
}
