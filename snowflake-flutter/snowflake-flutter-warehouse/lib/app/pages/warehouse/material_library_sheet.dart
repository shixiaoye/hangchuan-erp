import 'dart:async';
import 'package:flutter/material.dart';
import '../../../common/theme/app_colors.dart';
import '../../../common/components/zh_context_menu.dart';
import '../../api/warehouse_api.dart';

/// 物料库选择弹层（服务端搜索，500ms 防抖）
///
/// 手工入库、领料、出库共用：选中后必须把物料 id 一并带回，
/// 只回填名称/编号会让后端拿到 materialId=0，库存和统计都会挂到一条不存在的物料上。
Future<Map<String, dynamic>?> showMaterialLibrarySheet(BuildContext context) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const MaterialLibrarySheet(),
  );
}

class MaterialLibrarySheet extends StatefulWidget {
  const MaterialLibrarySheet({super.key});

  @override
  State<MaterialLibrarySheet> createState() => _MaterialLibrarySheetState();
}

class _MaterialLibrarySheetState extends State<MaterialLibrarySheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _timer;
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final keyword = _searchCtrl.text.trim();
    final res = await WarehouseApi.listMaterials(
      pageNum: 1,
      pageSize: 50,
      keyword: keyword.isEmpty ? null : keyword,
    );
    if (!mounted) return;
    setState(() {
      _rows = res.isSuccess && res.data != null
          ? ((res.data!['rows'] as List<dynamic>?) ?? [])
                .whereType<Map<String, dynamic>>()
                .toList()
          : [];
      _loading = false;
    });
  }

  void _onSearch(String v) {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), _load);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mq.size.height * 0.85),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 10),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE0E0E5),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 16, 0),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '📦 从物料库选择',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: kTextPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close,
                        color: kTextSecondary,
                        size: 24,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearch,
                  contextMenuBuilder: buildZhContextMenu,
                  decoration: InputDecoration(
                    hintText: '搜索物料名称或编号',
                    hintStyle: const TextStyle(color: kTextTertiary),
                    prefixIcon: const Icon(
                      Icons.search,
                      size: 18,
                      color: kTextSecondary,
                    ),
                    suffixIcon: GestureDetector(
                      onTap: () {
                        _searchCtrl.clear();
                        _onSearch('');
                      },
                      child: const Icon(
                        Icons.clear,
                        size: 18,
                        color: kTextSecondary,
                      ),
                    ),
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF2F2F7),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(40),
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : _rows.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(40),
                        child: Text(
                          '暂无物料，可点击上方搜索',
                          style: TextStyle(fontSize: 13, color: kTextSecondary),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: _rows.length,
                        itemBuilder: (_, i) {
                          final m = _rows[i];
                          return GestureDetector(
                            onTap: () => Navigator.of(context).pop(m),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8F8FA),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          m['materialName']?.toString() ?? '-',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: kTextPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          [
                                                m['materialCode'],
                                                m['specification'],
                                                m['unit'],
                                              ]
                                              .where(
                                                (e) =>
                                                    e != null &&
                                                    e.toString().isNotEmpty,
                                              )
                                              .map((e) => e.toString())
                                              .join(' / '),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: kTextSecondary,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right,
                                    size: 18,
                                    color: kTextTertiary,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}