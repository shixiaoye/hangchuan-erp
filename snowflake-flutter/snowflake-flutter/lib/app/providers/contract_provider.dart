import 'package:flutter/material.dart';
import '../api/contract_api.dart';
import '../models/contract.dart';

class ContractProvider extends ChangeNotifier {
  List<Contract> _contracts = [];
  Contract? _currentContract;
  bool _loading = false;
  String? _detailError;
  bool _loadingMore = false;
  String? _listError;
  int _total = 0;
  int _pageNum = 1;
  final int _pageSize = 10;
  bool _hasMore = true;
  String _query = '';
  int? _status; // null=全部（0=待审核 是合法筛选值，不能用 0 表示全部）
  int _loadGen = 0; // 请求代际计数器，避免竞态

  List<Contract> get contracts => _contracts;
  Contract? get currentContract => _currentContract;
  String? get detailError => _detailError;
  /// 首屏/刷新加载失败原因；非空时列表页展示可重试空态
  String? get listError => _listError;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get hasMore => _hasMore;
  int get total => _total;
  String get query => _query;
  int? get status => _status;

  void setQuery(String q) {
    _query = q;
  }

  void setStatus(int? s) {
    _status = s;
  }

  /// 加载合同列表
  Future<void> loadContracts({bool refresh = false}) async {
    if (refresh) {
      // 不清空旧列表：下拉刷新期间保持上一屏内容，避免闪空；成功后再整体替换
      _pageNum = 1;
      _hasMore = true;
    } else if (_loading || !_hasMore) {
      return;
    }

    final bool isFirstPage = _pageNum == 1;

    if (refresh || _pageNum == 1) {
      _loading = true;
    } else {
      _loadingMore = true;
    }
    notifyListeners();

    final int gen = ++_loadGen;
    if (isFirstPage) _listError = null;

    final res = await ContractApi.list(
      pageNum: _pageNum,
      pageSize: _pageSize,
      query: _query.isNotEmpty ? _query : null,
      status: _status,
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
      if (isFirstPage) {
        _contracts = rows;
      } else {
        _contracts.addAll(rows);
      }
      _pageNum++;
      _hasMore = _contracts.length < _total;
      _listError = null;
    } else if (isFirstPage) {
      // 仅首屏失败才置错（分页追加失败保留已有列表，不覆盖当前内容）
      _listError = res.msg ?? '合同列表加载失败';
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
  Future<void> filterByStatus(int? status) async {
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
    _detailError = null;
    // 先清空，避免加载失败时页面继续展示上一条合同的数据
    _currentContract = null;
    notifyListeners();

    final res = await ContractApi.detail(id);
    if (res.isSuccess && res.data != null) {
      _currentContract = Contract.fromJson(res.data!);
    } else {
      _detailError = res.msg ?? '合同信息加载失败';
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
