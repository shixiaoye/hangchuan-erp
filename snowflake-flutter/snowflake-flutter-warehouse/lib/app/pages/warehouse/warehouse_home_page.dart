import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/warehouse_api.dart';

class WarehouseHomePage extends StatefulWidget {
  const WarehouseHomePage({super.key});

  @override
  State<WarehouseHomePage> createState() => _WarehouseHomePageState();
}

class _WarehouseHomePageState extends State<WarehouseHomePage> {
  List<dynamic> _warehouseList = [];
  Map<String, dynamic> _stats = {};
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    await Future.wait([_loadWarehouses(), _loadStats()]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadWarehouses() async {
    final res = await WarehouseApi.listWarehouses();
    if (res.isSuccess && res.data != null && mounted) {
      setState(() => _warehouseList = res.data!);
    }
  }

  Future<void> _loadStats() async {
    final res = await WarehouseApi.inventoryStats();
    if (res.isSuccess && res.data != null) {
      setState(() => _stats = res.data!);
    }
  }

  // ---- 仓库库存详情（独立页面：库存物料行数由数据决定，浮层装不下） ----
  void _openWarehouseDetail(Map<String, dynamic> warehouse) {
    // 库存物料行数由数据决定，仓库基础信息直接经列表项传入详情页
    context.push('/warehouse/stock-detail', extra: warehouse);
  }

  // ---- 库存预警（底部弹层：只读列表、无输入项） ----
  void _openWarningSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _WarningSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false, // 沉浸式：内容延伸到状态栏后面
        bottom: false, // 内容滚到屏幕底部，Dock 下方不留背景带
        child: RefreshIndicator(
          onRefresh: _loadData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            // 底部避让 Dock：滚动到底最后信息不被遮挡
            padding: const EdgeInsets.only(bottom: 140),
            child: _buildBody(),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 顶部避让灵动岛/状态栏（沉浸式下内容需与系统区域保持距离）
        SizedBox(height: MediaQuery.of(context).padding.top + 8),
        _buildStatsCard(),
        // 库存概览与下方间距收紧
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _buildSectionTitle('⚡', '快捷操作'),
        ),
        const SizedBox(height: 8),
        _buildQuickActions(),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _buildSectionTitle('🏭', '仓库列表'),
        ),
        const SizedBox(height: 10),
        if (_loading)
          const Center(child: Padding(
            padding: EdgeInsets.all(40),
            child: CircularProgressIndicator(strokeWidth: 2),
          ))
        else if (_warehouseList.isEmpty)
          _buildEmptyState()
        else
          ...List.generate(_warehouseList.length, (i) {
            final item = _warehouseList[i] as Map<String, dynamic>;
            return _buildWarehouseCard(item);
          }),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildEmptyState() {
    return const Center(child: Padding(
      padding: EdgeInsets.all(60),
      child: Column(
        children: [
          Text('🏭', style: TextStyle(fontSize: 64)),
          SizedBox(height: 12),
          Text('暂无仓库数据', style: TextStyle(fontSize: 16, color: kTextSecondary)),
          SizedBox(height: 4),
          Text('请联系管理员添加仓库', style: TextStyle(fontSize: 13, color: kTextTertiary)),
        ],
      ),
    ));
  }

  /// 统一毛玻璃卡片（与 uniapp/小程序 glass-card 一致）：白色半透明 + 圆角24 + 白色描边 + 柔和阴影
  BoxDecoration _cardDecoration({double radius = 24}) {
    return BoxDecoration(
      color: Colors.white.withOpacity(0.6),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
      boxShadow: [
        BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 32, offset: const Offset(0, 8)),
        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2)),
      ],
    );
  }

  /// 统一的区块标题（对齐 uniapp/小程序：图标 16px、文字 16px 600）
  Widget _buildSectionTitle(String icon, String title) {
    return Row(
      children: [
        Text(icon, style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 6),
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary)),
      ],
    );
  }

  Widget _buildStatsCard() {
    final totalMaterials = _stats['totalMaterials'] ?? _stats['materialTypeCount'] ?? 0;
    final totalQuantity = _stats['totalQuantity'] ?? 0;
    final warningCount = _stats['warningCount'] ?? 0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          // 标题 + 预警按钮（对齐 uniapp/小程序）
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildSectionTitle('📊', '库存概览'),
              GestureDetector(
                onTap: _openWarningSheet,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: (warningCount as int) > 0 ? kErrorColor.withOpacity(0.1) : const Color(0xFFF2F2F7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('⚠️', style: TextStyle(fontSize: 14)),
                      const SizedBox(width: 4),
                      Text('预警 $warningCount',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: warningCount > 0 ? kErrorColor : kTextSecondary,
                        )),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 三项统计横条（对齐 uniapp/小程序：蓝底横条 + 蓝色数值）
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            decoration: BoxDecoration(
              color: kInfoColor.withOpacity(0.05),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                _buildStatItem('$totalMaterials', '物料种类'),
                _buildStatDivider(),
                _buildStatItem('$totalQuantity', '库存总量'),
                _buildStatDivider(),
                _buildStatItem('${_warehouseList.length}', '仓库数量'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String value, String label) {
    return Expanded(
      child: Column(
        children: [
          // FittedBox: 数字过大时自动缩小字号，避免换行（如库存总量大数值）
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: kInfoColor)),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(fontSize: 12, color: kTextSecondary)),
        ],
      ),
    );
  }

  Widget _buildStatDivider() {
    return Container(width: 0.5, height: 40, color: Colors.black.withOpacity(0.1));
  }

  Widget _buildQuickActions() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 16, offset: const Offset(0, 4)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildAction('📥', '入库记录', () => context.push('/warehouse/inbound-list')),
            _buildAction('📤', '出库记录', () => context.push('/warehouse/outbound-list')),
            _buildAction('📋', '盘点管理', () => context.push('/warehouse/stock-check')),
          ],
        ),
      ),
    );
  }

  Widget _buildAction(String icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: kInfoColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(child: Text(icon, style: const TextStyle(fontSize: 22))),
            ),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kTextPrimary)),
          ],
        ),
      ),
    );
  }

  Widget _buildWarehouseCard(Map<String, dynamic> item) {
    return GestureDetector(
      onTap: () => _openWarehouseDetail(item),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.all(16),
        decoration: _cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // header：渐变头像 + 名称/编码 + 箭头（对齐 uniapp/小程序）
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: const LinearGradient(colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)]),
                  ),
                  child: const Center(child: Text('🏭', style: TextStyle(fontSize: 24))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item['whName'] ?? '未命名仓库',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kTextPrimary)),
                      if (item['whCode'] != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('编码：${item['whCode']}',
                            style: const TextStyle(fontSize: 13, color: kTextSecondary)),
                        ),
                    ],
                  ),
                ),
                const Text('›', style: TextStyle(fontSize: 24, color: kTextTertiary, fontWeight: FontWeight.w300)),
              ],
            ),
            // footer：地址 / 管理人（对齐 uniapp/小程序）
            if (item['address'] != null || item['manager'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Container(
                  padding: const EdgeInsets.only(top: 12),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Color(0x0D000000), width: 0.5)),
                  ),
                  child: Row(
                    children: [
                      if (item['address'] != null) ...[
                        const Text('📍', style: TextStyle(fontSize: 14)),
                        const SizedBox(width: 4),
                        Text('${item['address']}',
                          style: const TextStyle(fontSize: 13, color: kTextSecondary)),
                      ],
                      if (item['address'] != null && item['manager'] != null) const SizedBox(width: 12),
                      if (item['manager'] != null) ...[
                        const Text('👤', style: TextStyle(fontSize: 14)),
                        const SizedBox(width: 4),
                        Text('${item['manager']}',
                          style: const TextStyle(fontSize: 13, color: kTextSecondary)),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 库存预警底部弹层。
///
/// 预警列表由弹层自己拉：showModalBottomSheet 的 builder 只构建一次且挂在独立子树上，
/// 父页面 setState 触不到它。只读列表、无输入项，保留遮罩点击与下滑关闭。
///
/// 本页在 shell 的 branch Navigator 内，底部 Dock 会盖住弹层下沿，
/// 因此关闭入口只放头部，列表底部留空避让 Dock。
class _WarningSheet extends StatefulWidget {
  const _WarningSheet();

  @override
  State<_WarningSheet> createState() => _WarningSheetState();
}

class _WarningSheetState extends State<_WarningSheet> {
  List<dynamic> _list = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await WarehouseApi.inventoryWarning();
    if (!mounted) return;
    setState(() {
      _list = res.isSuccess && res.data != null ? res.data! : [];
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 拖拽条
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE5E5EA),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // 头部
              Container(
                padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                decoration: const BoxDecoration(
                  color: Color(0x0DFF3B30),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                  border: Border(bottom: BorderSide(color: Color(0x14000000), width: 0.5)),
                ),
                child: Row(
                  children: [
                    const Text('⚠️', style: TextStyle(fontSize: 18)),
                    const SizedBox(width: 8),
                    const Text('库存预警', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: kTextPrimary)),
                    const Spacer(),
                    if (!_loading && _list.isNotEmpty)
                      Text('${_list.length}项', style: const TextStyle(fontSize: 12, color: kTextSecondary)),
                    const SizedBox(width: 12),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: const Icon(Icons.close, color: kTextSecondary, size: 22),
                    ),
                  ],
                ),
              ),
              // 内容
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 16, 0, 0),
                  child: _loading
                    ? const Center(child: Padding(
                        padding: EdgeInsets.all(40),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ))
                    : _list.isEmpty
                      ? const Center(child: Padding(
                          padding: EdgeInsets.all(40),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('✅', style: TextStyle(fontSize: 48)),
                              SizedBox(height: 8),
                              Text('暂无库存预警', style: TextStyle(color: kTextSecondary, fontSize: 14)),
                            ],
                          ),
                        ))
                      : ListView.builder(
                          shrinkWrap: true,
                          // 底部避让 Dock，最后一项要能滚到遮罩区内
                          padding: const EdgeInsets.only(bottom: 150),
                          itemCount: _list.length,
                          itemBuilder: (_, i) => _buildWarningItem(_list[i] as Map<String, dynamic>),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWarningItem(Map<String, dynamic> item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kErrorColor.withOpacity(0.05),
        border: Border.all(color: kErrorColor.withOpacity(0.1)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item['materialName'] ?? '-',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kTextPrimary)),
                const SizedBox(height: 6),
                Text('仓库：${item['warehouseName'] ?? '-'}',
                  style: const TextStyle(fontSize: 12, color: kTextSecondary)),
                if (item['specification'] != null)
                  Text('规格：${item['specification']}',
                    style: const TextStyle(fontSize: 12, color: kTextSecondary)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text('当前库存', style: TextStyle(fontSize: 11, color: kTextSecondary)),
              Text('${item['quantity'] ?? 0}',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kErrorColor)),
            ],
          ),
        ],
      ),
    );
  }
}
