import 'package:flutter/material.dart';
import '../api/customer_api.dart';
import '../models/customer.dart';

class CustomerProvider extends ChangeNotifier {
  List<Customer> _customers = [];
  Customer? _currentCustomer;
  bool _loading = false;
  int _total = 0;
  int _pageNum = 1;
  final int _pageSize = 10;
  String _keyword = '';
  bool _hasMore = true;

  List<Customer> get customers => _customers;
  Customer? get currentCustomer => _currentCustomer;
  bool get loading => _loading;
  int get total => _total;
  bool get hasMore => _hasMore;

  /// 加载客户列表（分页）
  Future<void> loadCustomers({bool refresh = false}) async {
    if (refresh) {
      _pageNum = 1;
      _customers.clear();
      _hasMore = true;
    }
    if (_loading || !_hasMore) return;

    _loading = true;
    notifyListeners();

    final res = await CustomerApi.list(
      pageNum: _pageNum,
      pageSize: _pageSize,
      keyword: _keyword.isNotEmpty ? _keyword : null,
    );

    if (res.isSuccess && res.data != null) {
      final rows = (res.data!['rows'] as List<dynamic>?)
              ?.map((e) => Customer.fromJson(e as Map<String, dynamic>))
              .toList() ?? [];
      _total = res.data!['total'] as int? ?? 0;
      _customers.addAll(rows);
      _pageNum++;
      _hasMore = _customers.length < _total;
    }

    _loading = false;
    notifyListeners();
  }

  /// 加载客户详情
  Future<void> loadDetail(int id) async {
    _loading = true;
    notifyListeners();

    final res = await CustomerApi.detail(id);
    if (res.isSuccess && res.data != null) {
      _currentCustomer = Customer.fromJson(res.data!);
    }

    _loading = false;
    notifyListeners();
  }

  /// 创建客户
  Future<bool> createCustomer(Map<String, dynamic> data) async {
    final res = await CustomerApi.create(data);
    return res.isSuccess;
  }

  /// 更新客户
  Future<bool> updateCustomer(int id, Map<String, dynamic> data) async {
    final res = await CustomerApi.update(id, data);
    return res.isSuccess;
  }

  /// 删除客户
  Future<bool> deleteCustomer(int id) async {
    final res = await CustomerApi.delete(id);
    if (res.isSuccess) {
      _customers.removeWhere((c) => c.id == id);
      notifyListeners();
      return true;
    }
    return false;
  }

  /// 搜索
  void setKeyword(String keyword) {
    _keyword = keyword;
    loadCustomers(refresh: true);
  }
}
