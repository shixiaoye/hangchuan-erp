import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/write_off_sheet.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/utils/date_format.dart';
import '../../../common/utils/storage.dart';
import '../../api/supplier_api.dart';
import '../../../common/components/app_toast.dart';

/// 供应商首页（对齐小程序 pkgSupplierPortal/home：交付状态视角）
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Map<String, dynamic>? _supplierInfo;

  // 滚动越过头部卡片后切深色状态栏文字，回到顶部切白色（对齐仓库端工作台）
  bool _darkStatusBar = false;

  // 交付状态统计
  int _waitingCount = 0;
  int _receivedCount = 0;
  int _discrepancyCount = 0;
  int _replenishCount = 0;

  // 待发货采购订单数
  int _pendingOrderCount = 0;

  // 最近送货单
  List<Map<String, dynamic>> _recentSubmits = [];
  bool _recentLoading = false;

  // 差异送货单
  List<Map<String, dynamic>> _discrepancyList = [];
  bool _showDiscrepancySection = false;

  @override
  void initState() {
    super.initState();
    _loadSupplierInfo();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 每次回到页面刷新数据
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshAll();
    });
  }

  void _loadSupplierInfo() {
    final infoStr = Storage.supplierInfo;
    if (infoStr != null && infoStr.isNotEmpty) {
      try {
        _supplierInfo = jsonDecode(infoStr) as Map<String, dynamic>;
      } catch (_) {}
    }
  }

  void _refreshAll() {
    _loadDeliveryStats();
    _loadRecentSubmits();
    _loadDiscrepancyData();
  }

  /// 加载交付状态统计
  Future<void> _loadDeliveryStats() async {
    final info = _supplierInfo;
    if (info == null || info['id'] == null) return;
    final supplierId = (info['id'] as num).toInt();

    // 待收货 = 0待确认/1已确认/2已审核（已提交待仓库收货）
    final waiting = await SupplierApi.getSubmitList(
        pageNum: 1, pageSize: 1, statusList: '0,1,2');
    // 已收货 = 3（已入库）
    final pending = await SupplierApi.getSubmitList(
        pageNum: 1, pageSize: 1, status: '3');
    // 有差异
    final disc = await SupplierApi.getDiscrepancyCount(supplierId);
    // 待补发
    final repl = await SupplierApi.getReplenishCount(supplierId);
    // 待发货采购订单
    final pendOrder = await SupplierApi.getMyPurchaseOrderPendingCount();

    if (!mounted) return;
    setState(() {
      _waitingCount = _totalOf(waiting);
      _receivedCount = _totalOf(pending);
      _discrepancyCount = _countOf(disc);
      _replenishCount = _countOf(repl);
      _pendingOrderCount = _countOf(pendOrder);
    });
  }

  int _totalOf(dynamic res) {
    final data = res?.data;
    if (data is Map<String, dynamic>) {
      return (data['total'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  int _countOf(dynamic res) {
    final data = res?.data;
    if (data is Map<String, dynamic>) {
      return (data['count'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  /// 加载最近送货单
  Future<void> _loadRecentSubmits() async {
    setState(() => _recentLoading = true);
    final res = await SupplierApi.getSubmitList(pageNum: 1, pageSize: 5);
    if (!mounted) return;
    final data = res.data;
    final rows = (data is Map<String, dynamic> ? data['rows'] : null) as List?;
    setState(() {
      _recentSubmits = (rows ?? [])
          .whereType<Map<String, dynamic>>()
          .map((e) {
            final item = Map<String, dynamic>.from(e);
            item['_statusText'] =
                _deliveryStatusText(item['status'], item['checkStatus']);
            item['_statusType'] =
                _deliveryStatusType(item['status'], item['checkStatus']);
            return item;
          })
          .toList();
      _recentLoading = false;
    });
  }

  /// 加载差异送货单
  Future<void> _loadDiscrepancyData() async {
    final info = _supplierInfo;
    if (info == null || info['id'] == null) return;
    final supplierId = (info['id'] as num).toInt();

    final res = await SupplierApi.getDiscrepancyList(supplierId);
    if (!mounted) return;
    final list = res.data ?? [];
    setState(() {
      _discrepancyList = list
          .whereType<Map<String, dynamic>>()
          .map((e) {
            final item = Map<String, dynamic>.from(e);
            final details = ((item['detailList'] as List?) ?? [])
                .whereType<Map<String, dynamic>>()
                .where((d) =>
                    d['checkStatus'] == '2' ||
                    (d['discrepancyType'] != null &&
                        d['discrepancyType'] != '0'))
                .toList();
            item['_discrepancyDetails'] = details;
            item['_discrepancyItemCount'] = details.length;
            item['_checkTimeStr'] =
                formatBizTime(item['checkTime']);
            item['_expanded'] = false;
            return item;
          })
          .toList();
    });
  }

  // ==================== 工具方法 ====================

  /// 交付状态文字（对齐提交记录页）
  String _deliveryStatusText(String? status, String? checkStatus) {
    // Go 状态机：0待确认→1已确认→2已审核→3已入库 / 4差异 / 9驳回
    if (status == '9') return '已取消';
    if (status == '3') return '已收货';
    if (checkStatus == '2') return '有差异';
    if (status == '0' || status == '1' || status == '2') return '待收货';
    if (checkStatus == '1') return '全部送达';
    return '处理中';
  }

  /// 交付状态类型（对齐提交记录页）
  String _deliveryStatusType(String? status, String? checkStatus) {
    if (status == '9') return 'cancelled';
    if (status == '3') return 'received';
    if (checkStatus == '2') return 'discrepancy';
    if (checkStatus == '1') return 'complete';
    if (status == '0' || status == '1' || status == '2') return 'waiting';
    return 'default';
  }

  /// 交付状态颜色（对齐提交记录页）
  Color _statusColor(String type) {
    switch (type) {
      case 'waiting':
        return kWarningColor;
      case 'received':
        return kInfoColor;
      case 'complete':
        return kSuccessColor;
      case 'discrepancy':
        return kErrorColor;
      case 'rejected':
        return const Color(0xFFFF6961);
      case 'cancelled':
        return kTextTertiary;
      default:
        return kTextSecondary;
    }
  }

  // ==================== 页面构建 ====================

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // 沉浸式顶部：头部蓝色卡片时白色状态栏文字，滚动后切深色（对齐仓库端工作台）
      value: _darkStatusBar
          ? SystemUiOverlayStyle.dark
          : const SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: Brightness.light,
              statusBarBrightness: Brightness.dark,
            ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        body: Stack(
          children: [
            // 背景装饰（液态玻璃色块）
            ..._buildBgBlobs(),
            SafeArea(
              top: false, // 沉浸式：内容延伸到状态栏后面
              bottom: false, // 内容滚到屏幕底部，Dock 下方不留背景带
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  // 滚动越过头部卡片后切深色状态栏文字，回到顶部切白色（带滞回避免抖动）
                  if (n.metrics.pixels > 160 && !_darkStatusBar) {
                    setState(() => _darkStatusBar = true);
                  } else if (n.metrics.pixels < 90 && _darkStatusBar) {
                    setState(() => _darkStatusBar = false);
                  }
                  return false;
                },
                child: RefreshIndicator(
                  onRefresh: () async => _refreshAll(),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    // 底部避让 Dock：滚动到底最后信息不被遮挡
                    padding: const EdgeInsets.only(bottom: 140),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 顶部与屏幕间距：避让灵动岛/信号/时间（沉浸无背景带）
                        SizedBox(
                            height:
                                MediaQuery.of(context).padding.top + 8),
                        // 用户头部（蓝色渐变问候卡，对齐仓库端工作台）
                        _buildUserHeader(),
                        const SizedBox(height: 16),
                        Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 16),
                          child: _buildStatsCard(),
                        ),
                      // 待发货采购订单提醒（流程闭环入口）
                      if (_pendingOrderCount > 0) ...[
                        const SizedBox(height: 12),
                        _buildPendingOrderAlert(),
                      ],
                      // 差异提醒
                    if (_discrepancyCount > 0) ...[
                      const SizedBox(height: 20),
                      Padding(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 16),
                        child: _buildSectionHeader('差异提醒',
                            isWarning: true),
                      ),
                      const SizedBox(height: 12),
                      _buildDiscrepancySection(),
                    ],
                    // 待补发提醒
                    if (_replenishCount > 0) ...[
                      const SizedBox(height: 20),
                      Padding(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 16),
                        child: _buildReplenishAlert(),
                      ),
                    ],
                    // 最近送货
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          _buildSectionIndicator(false),
                          const SizedBox(width: 8),
                          const Text(
                            '最近送货',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: kTextPrimary),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: () =>
                                context.go('/submit-history'),
                            child: Row(
                              children: [
                                Text(
                                  '查看全部',
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: kTextSecondary),
                                ),
                                const Icon(Icons.chevron_right,
                                    size: 18, color: kTextTertiary),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildRecentList(),
                    const SizedBox(height: 28),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
      ),
      ),
    );
  }

  List<Widget> _buildBgBlobs() {
    final size = MediaQuery.of(context).size;
    return [
      Positioned(
          top: -100,
          right: -80,
          child: _blob(220, const Color(0x404A90D9))),
      Positioned(
          bottom: 120,
          left: -120,
          child: _blob(200, const Color(0x2E9C27B0))),
      Positioned(
          top: size.height * 0.45,
          right: -60,
          child: _blob(140, const Color(0x330096FF))),
    ];
  }

  Widget _blob(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withOpacity(0)],
        ),
      ),
    );
  }

  // ---------- 用户头部（对齐仓库端工作台蓝色渐变问候卡） ----------
  Widget _buildUserHeader() {
    final now = DateTime.now();
    final weekdays = [
      '星期日',
      '星期一',
      '星期二',
      '星期三',
      '星期四',
      '星期五',
      '星期六'
    ];
    final weekday = weekdays[now.weekday % 7];
    final dateStr = '${now.month}月${now.day}日';
    final day = now.day.toString();
    final months = [
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC'
    ];
    final month = months[now.month - 1];
    final name = (_supplierInfo?['supplierName'] as String?) ?? '供应商';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
              color: kInfoColor.withOpacity(0.2),
              blurRadius: 32,
              offset: const Offset(0, 8)),
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 左侧：问候 + 供应商名称 + 日期
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$weekday好，',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w300,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      dateStr,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              // 右侧：日期卡片
              Container(
                width: 64,
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      day,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      month,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- 交付状态统计 ----------
  Widget _buildStatsCard() {
    final items = [
      ('📦', _waitingCount, '待收货', _waitingCount > 0, kWarningColor),
      ('✅', _receivedCount, '已收货', false, kInfoColor),
      ('⚠️', _discrepancyCount, '有差异',
          _discrepancyCount > 0, kErrorColor),
      ('🔄', _replenishCount, '待补发',
          _replenishCount > 0, kWarningColor),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: List.generate(items.length * 2 - 1, (i) {
          if (i.isOdd) {
            return Container(
                width: 0.5, height: 36, color: kDividerColor);
          }
          final idx = i ~/ 2;
          final item = items[idx];
          return Expanded(
            child: GestureDetector(
              onTap: () => _onStatClick(
                  item.$5 == kWarningColor && item.$1 == '📦'
                      ? 'waiting'
                      : item.$1 == '✅'
                          ? 'received'
                          : item.$1 == '⚠️'
                              ? 'discrepancy'
                              : 'replenish'),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: item.$5.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child:
                          Text(item.$1, style: const TextStyle(fontSize: 19)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${item.$2}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: item.$4 ? item.$5 : kTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.$3,
                    style: const TextStyle(
                        fontSize: 12, color: kTextSecondary),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  void _onStatClick(String type) {
    String query = '';
    switch (type) {
      case 'waiting':
        query = '?statusList=0,1,2';
        break;
      case 'received':
        query = '?status=3';
        break;
      case 'discrepancy':
        query = '?checkStatus=2';
        break;
      case 'replenish':
        query = '?replenishStatus=1';
        break;
      case 'rejected':
        query = '?status=9';
        break;
    }
    // 用 go 跳转 Dock 内 Tab 页，确保底部 Dock 高亮同步切换
    context.go('/submit-history$query');
  }

  // ---------- 待发货采购订单提醒 ----------
  Widget _buildPendingOrderAlert() {
    return GestureDetector(
      // 进入采购订单页默认展示全部状态（status=0 无对应筛选选项，会导致空列表）
      onTap: () => context.go('/purchase-order-list'),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: kInfoColor.withOpacity(0.25),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Center(
                  child: Text('📦', style: TextStyle(fontSize: 19)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$_pendingOrderCount 个待发货采购订单',
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white),
                  ),
                  const SizedBox(height: 2),
                  const Text('点击查看并立即发货',
                      style: TextStyle(
                          fontSize: 12, color: Colors.white70)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right,
                color: Colors.white70),
          ],
        ),
      ),
    );
  }

  // ---------- 区块标题 ----------
  Widget _buildSectionHeader(String title, {required bool isWarning}) {
    return Row(
      children: [
        _buildSectionIndicator(isWarning),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
              fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary),
        ),
      ],
    );
  }

  Widget _buildSectionIndicator(bool isWarning) {
    return Container(
      width: 4,
      height: 16,
      decoration: BoxDecoration(
        color: isWarning ? kWarningColor : kInfoColor,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  // ---------- 差异提醒 ----------
  Widget _buildDiscrepancySection() {
    return Column(
      children: [
        // 汇总条（点击展开/收起）
        GestureDetector(
          onTap: () => setState(
              () => _showDiscrepancySection = !_showDiscrepancySection),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E6),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x33FF9500)),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: kWarningColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Center(
                      child: Text('⚠️', style: TextStyle(fontSize: 18))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '$_discrepancyCount 个送货单存在差异',
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: kTextPrimary),
                  ),
                ),
                Icon(
                  _showDiscrepancySection
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: kTextTertiary,
                ),
              ],
            ),
          ),
        ),
        // 差异列表
        if (_showDiscrepancySection)
          ..._discrepancyList.map((item) => _buildDiscrepancyCard(item)),
      ],
    );
  }

  Widget _buildDiscrepancyCard(Map<String, dynamic> item) {
    final details =
        (item['_discrepancyDetails'] as List?) ?? [];
    final no = (item['submitNo'] as String?) ??
        (item['deliveryNoteNo'] as String?) ??
        '送货单';
    final checkTime = (item['_checkTimeStr'] as String?) ?? '';
    final checkRemark = (item['checkRemark'] as String?) ?? '';
    final expanded = item['_expanded'] == true;
    final replenishStatus = item['replenishStatus']?.toString() ?? '0';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 头部
          GestureDetector(
            onTap: () => setState(() {
              item['_expanded'] = !expanded;
            }),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: kWarningColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(no,
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: kTextPrimary)),
                      if (checkTime.isNotEmpty)
                        Text('盘点: $checkTime',
                            style: const TextStyle(
                                fontSize: 12, color: kTextSecondary)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: kWarningColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${details.length} 项差异',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: kWarningColor),
                  ),
                ),
                _buildReplenishBadge(replenishStatus),
                Icon(
                  expanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 20,
                  color: kTextTertiary,
                ),
              ],
            ),
          ),
          // 盘点备注
          if (checkRemark.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              '备注: $checkRemark',
              style: const TextStyle(
                  fontSize: 12, color: kTextSecondary),
            ),
          ],
          // 差异明细
          if (expanded)
            ...details.map((d) => _buildDiffDetailItem(d)),
          // 未处理时可申请核销（免补发，等待仓库确认）
          if (expanded && replenishStatus == '0') ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 38,
              child: OutlinedButton.icon(
                onPressed: () => _showCardWriteOff(item),
                icon: const Icon(Icons.check_circle_outline,
                    size: 16, color: kInfoColor),
                label: const Text('申请核销（免补发）',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: kInfoColor)),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                      color: kInfoColor.withOpacity(0.4)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
          // 查看详情
          const SizedBox(height: 10),
          Divider(color: kDividerColor.withOpacity(0.5), height: 1),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => context.push('/submit-detail?id=${item['id']}'),
            child: Row(
              children: [
                const Spacer(),
                const Text('查看完整送货单',
                    style: TextStyle(
                        fontSize: 13, color: kInfoColor)),
                const Icon(Icons.chevron_right,
                    size: 18, color: kInfoColor),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 补发/核销状态徽标（1待补发 2已补发 3核销申请中 4已核销）
  Widget _buildReplenishBadge(String status) {
    final (text, color) = _replenishStatusInfo(status);
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w600, color: color)),
    );
  }

  (String, Color) _replenishStatusInfo(String? status) {
    switch (status) {
      case '1':
        return ('待补发', kWarningColor);
      case '2':
        return ('已补发', kSuccessColor);
      case '3':
        return ('核销申请中', kInfoColor);
      case '4':
        return ('已核销', kSuccessColor);
      default:
        return ('', kWarningColor);
    }
  }

  /// 差异卡片申请核销（免补发），弹层形式由公共组件统一提供
  void _showCardWriteOff(Map<String, dynamic> item) {
    final no = (item['submitNo'] as String?) ?? '送货单';
    showWriteOffSheet(
      context,
      subtitle: '送货单 $no：不再补发，等待仓库确认后关闭差异',
      onSubmit: (type, remark) => _submitCardWriteOff(item, type, remark),
    );
  }

  /// 提交核销申请并刷新差异数据；返回 true 让弹层自行关闭
  Future<bool> _submitCardWriteOff(
      Map<String, dynamic> item, String writeOffType, String remark) async {
    final id = (item['id'] as num?)?.toInt() ?? 0;
    final res = await SupplierApi.applyWriteOff(id,
        writeOffType: writeOffType, writeOffRemark: remark);
    if (!mounted) return false;
    if (res.isSuccess) {
      _toast(res.msg ?? '核销申请已提交，等待仓库确认');
      _loadDiscrepancyData();
      _loadDeliveryStats();
      return true;
    }
    _toast(res.msg ?? '申请失败，请稍后重试');
    return false;
  }

  void _toast(String msg) {
    if (!mounted) return;
    AppToast.show(context, msg);
  }

  Widget _buildDiffDetailItem(Map<String, dynamic> d) {
    final name = (d['materialName'] as String?) ?? '未命名物料';
    final spec = (d['specification'] as String?) ?? '';
    final type = (d['discrepancyType'] as String?) ?? '';
    final typeText = _diffTypeText(type);
    final qty = (d['quantity'] as num?)?.toString() ?? '0';
    final actual = (d['actualQuantity'] as num?)?.toString() ?? '0';
    final diff = (d['discrepancyQuantity'] as num?)?.toString() ?? '';
    final unit = (d['unit'] as String?) ?? '';
    final remark = (d['discrepancyRemark'] as String?) ?? '';

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9FB),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: kTextPrimary)),
                    if (spec.isNotEmpty)
                      Text(spec,
                          style: const TextStyle(
                              fontSize: 11, color: kTextSecondary)),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _diffTypeColor(type).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  typeText,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _diffTypeColor(type)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _qtyItem('送货数量', '$qty $unit'),
              const SizedBox(width: 12),
              const Icon(Icons.arrow_forward,
                  size: 14, color: kTextTertiary),
              const SizedBox(width: 12),
              _qtyItem('实际收货', '$actual $unit'),
              if (diff.isNotEmpty) ...[
                const SizedBox(width: 12),
                _qtyItem('差异', diff.startsWith('-')
                    ? '$diff $unit'
                    : '+$diff $unit',
                    color: kErrorColor),
              ],
            ],
          ),
          if (remark.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('💬 $remark',
                style: const TextStyle(
                    fontSize: 12, color: kTextSecondary)),
          ],
        ],
      ),
    );
  }

  Widget _qtyItem(String label, String value, {Color? color}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 11, color: kTextSecondary)),
          const SizedBox(height: 2),
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color ?? kTextPrimary)),
        ],
      ),
    );
  }

  String _diffTypeText(String type) {
    switch (type) {
      case '1':
        return '缺少';
      case '2':
        return '多余';
      case '3':
        return '损坏';
      case '4':
        return '规格不符';
      default:
        return '有差异';
    }
  }

  Color _diffTypeColor(String type) {
    switch (type) {
      case '1':
        return kWarningColor;
      case '2':
        return kInfoColor;
      case '3':
        return kErrorColor;
      case '4':
        return const Color(0xFF9C27B0);
      default:
        return kWarningColor;
    }
  }

  // ---------- 待补发提醒 ----------
  Widget _buildReplenishAlert() {
    return GestureDetector(
      onTap: () => _onStatClick('replenish'),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFEAF6FF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x33007AFF)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: kInfoColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child:
                  const Center(child: Text('🔄', style: TextStyle(fontSize: 18))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$_replenishCount 个待补发单',
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: kTextPrimary)),
                  const SizedBox(height: 2),
                  const Text('已生成补发计划，点击查看详情',
                      style: TextStyle(
                          fontSize: 12, color: kTextSecondary)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right,
                color: kTextTertiary),
          ],
        ),
      ),
    );
  }

  // ---------- 最近送货 ----------
  Widget _buildRecentList() {
    if (_recentLoading && _recentSubmits.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (_recentSubmits.isEmpty) {
      // 无记录时占满剩余可视高度：提示全屏居中显示
      final viewH = MediaQuery.of(context).size.height;
      // 上方已占用：状态栏间距 + 用户头部 + 统计卡 + 标题行 + 各处间距（约 390）
      final topUsed = MediaQuery.of(context).padding.top + 390;
      final emptyH = (viewH - topUsed).clamp(240.0, viewH);
      return SizedBox(
        height: emptyH,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Text('📋', style: TextStyle(fontSize: 48)),
              SizedBox(height: 12),
              Text('暂无送货记录',
                  style: TextStyle(
                      fontSize: 14, color: kTextSecondary)),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: _recentSubmits.map((item) {
          final id = item['id'];
          final no = (item['submitNo'] as String?) ?? '';
          final isReplenish = item['isReplenish'] == true ||
              item['isReplenish'] == 'true' ||
              item['isReplenish'] == 1;
          final statusText = item['_statusText'] ?? '';
          final statusType = item['_statusType'] ?? 'default';
          final warehouseName = (item['warehouseName'] as String?) ?? '';
          final deliveryNoteNo = (item['deliveryNoteNo'] as String?) ?? '';
          final deliveryDate = (item['deliveryDate'] as String?) ?? '';
          final totalAmount =
              (item['totalAmount'] as num?)?.toString() ?? '0.00';
          final createTime = (item['createTime'] as String?) ?? '';
          final status = item['status']?.toString() ?? '';
          // 车辆信息（车牌/司机/司机电话）
          final licensePlate = (item['licensePlate'] as String?) ?? '';
          final driverName = (item['driverName'] as String?) ?? '';
          final driverPhone = (item['driverPhone'] as String?) ?? '';

          // 审核/差异信息
          final inboundReceiptNo =
              (item['inboundReceiptNo'] as String?) ?? '';
          final reviewRemark = (item['reviewRemark'] as String?) ?? '';
          final discrepancyCount =
              (item['discrepancyCount'] as num?)?.toInt() ?? 0;
          final checkStatus = item['checkStatus']?.toString() ?? '';

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white, width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 头部：单号 + 状态（对齐提交记录页）
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                no,
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: kTextPrimary),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isReplenish) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: kInfoColor.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text('补发单',
                                    style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: kInfoColor)),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _statusColor(statusType).withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statusText,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _statusColor(statusType)),
                        ),
                      ),
                    ],
                  ),
                ),
                // 内容：核心字段（对齐提交记录页）
                GestureDetector(
                  onTap: () => context.push('/submit-detail?id=$id'),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                    child: Column(
                      children: [
                        _infoRow('目标仓库',
                            warehouseName.isEmpty ? '-' : warehouseName),
                        _infoRow('送货单号',
                            deliveryNoteNo.isEmpty ? '-' : deliveryNoteNo),
                        _infoRow('送货日期',
                            formatBizTime(deliveryDate, isDate: true)),
                        if (licensePlate.isNotEmpty ||
                            driverName.isNotEmpty ||
                            driverPhone.isNotEmpty)
                          _infoRow('车辆信息', [
                            if (licensePlate.isNotEmpty) licensePlate,
                            if (driverName.isNotEmpty) driverName,
                            if (driverPhone.isNotEmpty) driverPhone,
                          ].join(' · ')),
                        _infoRow(
                            '总金额',
                            '¥${double.tryParse(totalAmount)?.toStringAsFixed(2) ?? totalAmount}',
                            isAmount: true),
                      ],
                    ),
                  ),
                ),
                // 审核/差异信息
                if (status == '3' && inboundReceiptNo.isNotEmpty)
                  _reviewBox('✅', '入库单号：$inboundReceiptNo', kSuccessColor),
                if (status == '9' && reviewRemark.isNotEmpty)
                  _reviewBox('⚠️', '驳回原因：$reviewRemark', kErrorColor),
                if (checkStatus == '2' && discrepancyCount > 0)
                  _reviewBox('⚠️',
                      '差异物料 $discrepancyCount 项，仓库盘点发现与送货单不符',
                      kWarningColor),
                // 底部：时间 + 查看详情
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Row(
                    children: [
                      Text(
                        formatBizTime(createTime),
                        style: const TextStyle(
                            fontSize: 12, color: kTextTertiary),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () =>
                            context.push('/submit-detail?id=$id'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: kInfoColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text('查看详情',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: kInfoColor)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  /// 信息行（对齐提交记录页）
  Widget _infoRow(String label, String value, {bool isAmount = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 70,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 13, color: kTextSecondary)),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isAmount ? FontWeight.w600 : FontWeight.w400,
                color: isAmount ? kErrorColor : kTextPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  /// 审核/差异提示框（对齐提交记录页）
  Widget _reviewBox(String icon, String text, Color color) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Text(icon, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: color),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
