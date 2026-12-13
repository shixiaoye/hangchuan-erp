import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/app_bottom_sheet.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../../common/theme/app_colors.dart';
import '../../api/warehouse_api.dart';

/// 物料管理页 — 复刻 uniapp/小程序 pages/material/index
class MaterialStockPage extends StatefulWidget {
  const MaterialStockPage({super.key});

  @override
  State<MaterialStockPage> createState() => _MaterialStockPageState();
}

class _MaterialStockPageState extends State<MaterialStockPage> {
  List<Map<String, dynamic>> _list = [];
  bool _loading = false;
  bool _hasMore = true;
  int _pageNum = 1;
  static const int _pageSize = 20;
  String _searchKeyword = '';
  Timer? _searchTimer;

  // 分类筛选
  List<Map<String, dynamic>> _categoryOptions = [
    {'id': '', 'categoryName': '全部分类'},
  ];
  String _filterCategoryId = '';
  String _filterCategoryName = '';
  bool get _hasFilter => _filterCategoryId.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _loadList(reset: true);
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final res = await WarehouseApi.materialCategories();
    if (res.isSuccess && res.data != null) {
      final opts = [
        {'id': '', 'categoryName': '全部分类'},
        ...res.data!.map(
          (e) => {
            'id': e['id']?.toString() ?? '',
            'categoryName': e['categoryName'] ?? '未命名分类',
          },
        ),
      ];
      setState(() => _categoryOptions = opts.cast<Map<String, dynamic>>());
    }
  }

  Future<void> _loadList({bool reset = false}) async {
    if (_loading) return;
    if (reset) {
      _pageNum = 1;
      _list = [];
      _hasMore = true;
    }
    setState(() => _loading = true);

    final res = await WarehouseApi.listMaterials(
      pageNum: _pageNum,
      pageSize: _pageSize,
      keyword: _searchKeyword.isNotEmpty ? _searchKeyword : null,
      categoryId: _filterCategoryId.isNotEmpty ? _filterCategoryId : null,
    );
    if (res.isSuccess && res.data != null) {
      final rows = res.data!['rows'] as List<dynamic>? ?? [];
      setState(() {
        _list = reset
            ? rows.cast<Map<String, dynamic>>()
            : [..._list, ...rows.cast<Map<String, dynamic>>()];
        _hasMore = rows.length >= _pageSize;
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String v) {
    _searchKeyword = v;
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 500), () {
      _loadList(reset: true);
    });
  }

  void _clearSearch() {
    _searchKeyword = '';
    _loadList(reset: true);
  }

  void _onRefresh() {
    _loadCategories();
    _loadList(reset: true);
  }

  // ---- 筛选（底部单选抽屉，精简流程） ----
  Future<void> _showFilter() async {
    FocusScope.of(context).unfocus();
    final idx = await showAppPickerSheet(
      context,
      title: '📁 选择分类',
      searchable: true,
      searchHint: '搜索分类',
      // tab 页底部有悬浮 Dock，选项多时末项会被盖住
      bottomInset: 180,
      options: [
        for (final c in _categoryOptions)
          AppPickerOption(label: c['categoryName']?.toString() ?? ''),
      ],
      selectedIndex: _categoryOptions.indexWhere(
        (c) => c['id'] == _filterCategoryId,
      ),
    );
    if (idx == null || !mounted) return;
    final category = _categoryOptions[idx];
    setState(() {
      _filterCategoryId = category['id'] as String? ?? '';
      _filterCategoryName = _filterCategoryId.isNotEmpty
          ? (category['categoryName']?.toString() ?? '')
          : '';
    });
    _loadList(reset: true);
  }

  void _clearCategoryFilter() {
    setState(() {
      _filterCategoryId = '';
      _filterCategoryName = '';
    });
    _loadList(reset: true);
  }

  // ---- 详情（独立页面：各仓库存行数由数据决定，弹窗装不下） ----
  void _onItemClick(Map<String, dynamic> material) {
    FocusScope.of(context).unfocus();
    // 接口没有单条物料查询，基础字段直接把列表项传给详情页
    context.push('/warehouse/material-detail', extra: material);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        top: false, // 沉浸式：NavBar 自带状态栏高度，内容延伸到状态栏后面
        bottom: false, // 内容滚到屏幕底部，Dock 下方不留背景带
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Column(
            children: [
              // 顶部避让灵动岛/状态栏（沉浸式，与其他 tab 页一致）
              SizedBox(height: MediaQuery.of(context).padding.top + 8),
              _buildHeader(),
              Expanded(
                child: _list.isEmpty && !_loading
                    ? _buildEmptyState()
                    : RefreshIndicator(
                        onRefresh: () async => _onRefresh(),
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (s) {
                            if (s is ScrollEndNotification &&
                                !_loading &&
                                _hasMore) {
                              final pos = s.metrics.pixels;
                              final max = s.metrics.maxScrollExtent;
                              if (pos >= max - 100) {
                                _pageNum++;
                                _loadList();
                              }
                            }
                            return false;
                          },
                          child: ListView.builder(
                            // 底部避让 Dock：滚动到底最后信息不被遮挡
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 140),
                            itemCount: _list.length + 1,
                            itemBuilder: (_, i) {
                              if (i == _list.length) return _buildLoadMore();
                              return _buildMaterialItem(_list[i]);
                            },
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---- 顶部：标题 + 搜索 + 筛选（与其他 tab 页白卡片风格统一） ----
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 页面标题（与其他 tab 页区块标题风格一致）
          const Row(
            children: [
              Text('📦', style: TextStyle(fontSize: 16)),
              SizedBox(width: 6),
              Text(
                '物料管理',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: kTextPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              // 搜索框（白底 + 白色外边框 + 白色内边框 + 淡阴影，与入库记录一致）
              Expanded(
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Text(
                        '🔍',
                        style: TextStyle(fontSize: 16, color: kTextSecondary),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          // 文本选择工具条强制中文
                          contextMenuBuilder: buildZhContextMenu,
                          decoration: InputDecoration(
                            hintText: '搜索物料名称或编码...',
                            hintStyle: const TextStyle(
                              color: Color(0xFFC7C7CC),
                              fontSize: 15,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: Colors.white,
                                width: 1,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: Colors.white,
                                width: 1,
                              ),
                            ),
                            contentPadding: EdgeInsets.zero,
                            isDense: true,
                          ),
                          style: const TextStyle(
                            fontSize: 15,
                            color: kTextPrimary,
                          ),
                          onChanged: _onSearchChanged,
                        ),
                      ),
                      if (_searchKeyword.isNotEmpty)
                        GestureDetector(
                          onTap: _clearSearch,
                          child: const Text(
                            '✕',
                            style: TextStyle(
                              fontSize: 20,
                              color: kTextSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // 筛选按钮（与搜索框等高 36）
              GestureDetector(
                onTap: _showFilter,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: kInfoColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: kInfoColor.withOpacity(0.25),
                          width: 0.5,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('⚙️', style: TextStyle(fontSize: 16)),
                          SizedBox(width: 6),
                          Text(
                            '筛选',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: kInfoColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_hasFilter)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: kErrorColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          // 筛选条件标签
          if (_hasFilter)
            Container(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0x1A007AFF), Color(0x1A5AC8FA)],
                        ),
                        border: Border.all(
                          color: kInfoColor.withOpacity(0.3),
                          width: 1,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('📁', style: TextStyle(fontSize: 12)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              _filterCategoryName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: kInfoColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: _clearCategoryFilter,
                            child: const Text(
                              '✕',
                              style: TextStyle(fontSize: 14, color: kInfoColor),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _filterCategoryId = '';
                        _filterCategoryName = '';
                      });
                      _loadList(reset: true);
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Text(
                        '清空',
                        style: TextStyle(
                          fontSize: 13,
                          color: kErrorColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  // ---- 空状态 ----
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            '📄',
            style: TextStyle(fontSize: 64, color: Color(0x4D8E8E93)),
          ),
          const SizedBox(height: 16),
          const Text(
            '暂无物料数据',
            style: TextStyle(fontSize: 16, color: kTextSecondary),
          ),
          const SizedBox(height: 8),
          Text(
            '请联系管理员添加物料',
            style: TextStyle(fontSize: 13, color: kTextTertiary),
          ),
        ],
      ),
    );
  }

  // ---- 物料卡片 ----
  Widget _buildMaterialItem(Map<String, dynamic> item) {
    return GestureDetector(
      onTap: () => _onItemClick(item),
      child: Container(
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.6),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withOpacity(0.8), width: 0.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 32,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 头部：编码 + 分类
            Container(
              padding: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: Colors.black.withOpacity(0.08),
                    width: 0.5,
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      item['materialCode']?.toString() ?? '-',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: kInfoColor,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  if (item['categoryName'] != null &&
                      item['categoryName'].toString().isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: kSuccessColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('📁', style: TextStyle(fontSize: 12)),
                          const SizedBox(width: 4),
                          Text(
                            item['categoryName'].toString(),
                            style: const TextStyle(
                              fontSize: 12,
                              color: kSuccessColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // 主体：名称 + 规格
            const SizedBox(height: 12),
            Text(
              item['materialName']?.toString() ?? '-',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: kTextPrimary,
              ),
            ),
            if (item['specification'] != null &&
                item['specification'].toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '规格：${item['specification']}',
                  style: const TextStyle(fontSize: 14, color: kTextSecondary),
                ),
              ),
            // 属性网格
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildStockAttr(item['stock'], item['unit'], item['minStock']),
                if (item['unit'] != null && item['unit'].toString().isNotEmpty)
                  _buildAttrItem('📦', '单位: ${item['unit']}'),
                if (item['materialType'] != null &&
                    item['materialType'].toString().isNotEmpty)
                  _buildAttrItem('🔧', '材料: ${item['materialType']}'),
                if (item['length'] != null &&
                    item['length'].toString().isNotEmpty)
                  _buildAttrItem('📏', '长度: ${_fmtLength(item['length'])}'),
              ],
            ),
            // 操作
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Colors.black.withOpacity(0.05),
                    width: 0.5,
                  ),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '查看详情',
                    style: TextStyle(
                      fontSize: 13,
                      color: kInfoColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(width: 4),
                  Text(
                    '›',
                    style: TextStyle(
                      fontSize: 16,
                      color: kInfoColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 库存数量标签（按库存量分档着色：缺货红 / 低库存橙 / 充足绿）
  Widget _buildStockAttr(dynamic stock, dynamic unit, dynamic minStock) {
    final n = (stock as num?)?.toDouble() ?? 0;
    final min = (minStock as num?)?.toDouble() ?? 0;
    final unitStr = unit != null && unit.toString().isNotEmpty
        ? ' ${unit}'
        : '';
    // 分档：<=0 缺货红、< minStock 低库存橙、其余充足绿（minStock 未设置为 0 时，>0 即绿）
    final Color color;
    if (n <= 0) {
      color = kErrorColor;
    } else if (min > 0 && n < min) {
      color = kWarningColor;
    } else {
      color = kSuccessColor;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('📦', style: TextStyle(fontSize: 12)),
          const SizedBox(width: 4),
          Text(
            '库存: ',
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF3C3C43),
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            _fmtNum(n),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          if (unitStr.isNotEmpty)
            Text(
              unitStr,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF3C3C43),
                fontWeight: FontWeight.w500,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAttrItem(String icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: kTextSecondary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(icon, style: const TextStyle(fontSize: 12)),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF3C3C43),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadMore() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: Text(
            '⏳ 加载中...',
            style: TextStyle(fontSize: 13, color: kTextSecondary),
          ),
        ),
      );
    }
    if (!_hasMore && _list.isNotEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: Text(
            '没有更多了',
            style: TextStyle(fontSize: 13, color: kTextSecondary),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  String _fmtNum(dynamic v) {
    if (v == null) return '0';
    if (v is num) {
      return v % 1 == 0 ? v.toInt().toString() : v.toString();
    }
    return v.toString();
  }

  /// 长度：纯数字拼 mm，已带单位原样显示
  String _fmtLength(dynamic v) {
    if (v == null || v.toString().isEmpty) return '';
    final s = v.toString().trim();
    return RegExp(r'^\d+(\.\d+)?$').hasMatch(s) ? '$s mm' : s;
  }
}
