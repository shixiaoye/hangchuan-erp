import 'package:flutter/material.dart';
import '../api/customer_api.dart';
import '../models/customer.dart';

class CustomerProvider extends ChangeNotifier {
  List<Customer> _customers = [];
  Customer? _currentCustomer;
  bool _loading = false;
  String? _detailError;
  String? _lastError;
  String? _listError;
  int _total = 0;
  int _pageNum = 1;
  final int _pageSize = 10;
  String _keyword = '';
  bool _hasMore = true;
  int _loadGen = 0; // 请求代际，丢弃过期响应

  List<Customer> get customers => _customers;
  Customer? get currentCustomer => _currentCustomer;
  String? get detailError => _detailError;
  /// 最近一次写操作（新增/编辑/删除）的错误信息，供页面展示后端具体原因
  String? get lastError => _lastError;
  /// 列表加载失败原因；非空时列表页展示可重试空态
  String? get listError => _listError;
  bool get loading => _loading;
  int get total => _total;
  bool get hasMore => _hasMore;

  /// 加载客户列表（分页）
  Future<void> loadCustomers({bool refresh = false}) async {
    // 刷新不能被进行中的首次加载吞掉，否则下拉刷新无效
    if (!refresh && (_loading || !_hasMore)) return;

    if (refresh) {
      _pageNum = 1;
      _hasMore = true;
    }

    _loading = true;
    if (refresh) _listError = null;
    notifyListeners();

    final int gen = ++_loadGen;
    final res = await CustomerApi.list(
      pageNum: _pageNum,
      pageSize: _pageSize,
      keyword: _keyword.isNotEmpty ? _keyword : null,
    );

    // 已有更新的请求，丢弃本次结果
    if (gen != _loadGen) return;

    if (res.isSuccess && res.data != null) {
      final rows = (res.data!['rows'] as List<dynamic>?)
              ?.map((e) => Customer.fromJson(e as Map<String, dynamic>))
              .toList() ?? [];
      _total = res.data!['total'] as int? ?? 0;
      if (refresh) {
        _customers = rows;
      } else {
        _customers.addAll(rows);
      }
      _pageNum++;
      _hasMore = _customers.length < _total;
      _listError = null;
    } else if (refresh || _customers.isEmpty) {
      _listError = res.msg ?? '客户列表加载失败';
    }

    _loading = false;
    notifyListeners();
  }

  /// 加载客户详情
  Future<void> loadDetail(int id) async {
    _loading = true;
    _detailError = null;
    // 先清空，避免加载失败时页面继续展示上一条客户的数据
    _currentCustomer = null;
    notifyListeners();

    final res = await CustomerApi.detail(id);
    if (res.isSuccess && res.data != null) {
      _currentCustomer = Customer.fromJson(res.data!);
    } else {
      _detailError = res.msg ?? '客户信息加载失败';
    }

    _loading = false;
    notifyListeners();
  }

  /// 创建客户
  Future<bool> createCustomer(Map<String, dynamic> data) async {
    final res = await CustomerApi.create(data);
    _lastError = res.isSuccess ? null : (res.msg ?? '保存失败');
    return res.isSuccess;
  }

  /// 更新客户
  Future<bool> updateCustomer(int id, Map<String, dynamic> data) async {
    final res = await CustomerApi.update(id, data);
    _lastError = res.isSuccess ? null : (res.msg ?? '保存失败');
    return res.isSuccess;
  }

  /// 删除客户
  Future<bool> deleteCustomer(int id) async {
    final res = await CustomerApi.delete(id);
    if (res.isSuccess) {
      _customers.removeWhere((c) => c.id == id);
      _lastError = null;
      notifyListeners();
      return true;
    }
    _lastError = res.msg ?? '删除失败';
    return false;
  }

  /// 搜索
  void setKeyword(String keyword) {
    _keyword = keyword;
    loadCustomers(refresh: true);
  }
}
