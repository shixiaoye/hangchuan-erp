import 'package:flutter/material.dart';
import '../api/follow_up_api.dart';
import '../models/follow_up.dart';

class FollowUpProvider extends ChangeNotifier {
  List<FollowUp> _followUps = [];
  bool _loading = false;
  String? _listError;
  int _total = 0;
  bool _hasMore = true;
  int _pageNum = 1;
  String _keyword = '';
  int? _status;
  static const int _pageSize = 20;

  List<FollowUp> get followUps => _followUps;
  /// 首屏/刷新加载失败原因；非空时列表页展示可重试空态
  String? get listError => _listError;
  bool get loading => _loading;
  int get total => _total;
  bool get hasMore => _hasMore;
  int? get status => _status;

  /// 加载跟进列表
  /// [refresh] = true 时重置页码，从第一页开始
  Future<void> loadFollowUps({int? customerId, bool refresh = false, String? keyword, int? status}) async {
    if (refresh) {
      _pageNum = 1;
      _hasMore = true;
      if (keyword != null) _keyword = keyword;
      // status 传 null 表示「全部」，必须无条件赋值，否则选中「全部」时旧筛选值会残留
      _status = status;
    }
    if (!_hasMore && !refresh) return;

    _loading = true;
    if (refresh) _listError = null;
    notifyListeners();

    final res = await FollowUpApi.list(
      customerId: customerId,
      pageNum: _pageNum,
      pageSize: _pageSize,
      keyword: _keyword.isNotEmpty ? _keyword : null,
      status: _status,
    );
    if (res.isSuccess && res.data != null) {
      final rows = (res.data!['rows'] as List<dynamic>?)
              ?.map((e) => FollowUp.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [];
      final total = res.data!['total'] as int? ?? 0;

      if (refresh) {
        _followUps = rows;
      } else {
        _followUps.addAll(rows);
      }
      _total = total;
      _hasMore = (_pageNum * _pageSize) < total;
      _pageNum++;
      _listError = null;
    } else if (refresh || _followUps.isEmpty) {
      _listError = res.msg ?? '跟进列表加载失败';
    }

    _loading = false;
    notifyListeners();
  }

  /// 加载更多（滚动到底部时调用）
  Future<void> loadMore({int? customerId}) async {
    if (!_hasMore || _loading) return;
    await loadFollowUps(customerId: customerId);
  }
}

