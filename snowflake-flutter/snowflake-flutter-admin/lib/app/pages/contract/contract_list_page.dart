import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/empty_state.dart';
import '../../../common/utils/chinese_context_menu.dart';
import '../../providers/contract_provider.dart';
import '../../providers/tab_provider.dart';
import '../../models/contract.dart';

class ContractListPage extends StatefulWidget {
  const ContractListPage({super.key});

  @override
  State<ContractListPage> createState() => _ContractListPageState();
}

class _ContractListPageState extends State<ContractListPage> {
  late final TabRefreshNotifier _tabRefreshNotifier;
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounce;
  int _activeFilter = 0; // 0=全部, 1=待审核, 2=已生效, 3=已驳回, 4=失败签约

  static const _filterOptions = ['全部', '待审核', '已生效', '已驳回', '失败签约'];

  @override
  void initState() {
    super.initState();
    _tabRefreshNotifier = context.read<TabRefreshNotifier>();
    _tabRefreshNotifier.addListener(_onTabRefresh);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ContractProvider>().loadContracts(refresh: true);
    });
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _tabRefreshNotifier.removeListener(_onTabRefresh);
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onTabRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ContractProvider>().loadContracts(refresh: true);
      }
    });
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      final provider = context.read<ContractProvider>();
      if (!provider.loadingMore && provider.hasMore) {
        provider.loadContracts();
      }
    }
  }

  Future<void> _onSearch(String value) async {
    await context.read<ContractProvider>().search(value);
  }

  Future<void> _onFilterChange(int index) async {
    if (index == _activeFilter) return;
    setState(() => _activeFilter = index);
    await context.read<ContractProvider>().filterByStatus(index);
  }

  Future<void> _makePhoneCall(String phone) async {
    if (phone.isEmpty) return;
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  String _formatAmount(dynamic amount) {
    if (amount == null) return '金额待定';
    return '¥${amount.toStringAsFixed(2)}';
  }

  String _formatDate(String? time) {
    if (time == null || time.isEmpty) return '-';
    try {
      final dt = DateTime.parse(time).toLocal();
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return time.length >= 10 ? time.substring(0, 10) : time;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(
          title: '合同管理',
          showBack: false,
        ),
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Column(
          children: [
            // 搜索栏
            _buildSearchBar(),
            // 状态筛选标签
            _buildFilterTabs(),
            const SizedBox(height: 4),
            // 合同列表
            Expanded(child: _buildContractList()),
          ],
        ),
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 100),
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF007AFF).withValues(alpha: 0.4),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: const Color(0xFF5AC8FA).withValues(alpha: 0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: FloatingActionButton(
            heroTag: 'contract_add',
            onPressed: () => context.push('/contract/create'),
            backgroundColor: Colors.transparent,
            elevation: 0,
            child: const Icon(Icons.add, color: Colors.white, size: 24),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F7),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        // 文本选择工具条强制中文
        contextMenuBuilder: chineseContextMenuBuilder,
        decoration: InputDecoration(
          hintText: '搜索合同名称、合同编号或联系人',
          prefixIcon: const Icon(Icons.search, color: Color(0xFF8E8E93), size: 20),
          suffixIcon: IconButton(
            icon: const Icon(Icons.search, color: Color(0xFF007AFF), size: 20),
            onPressed: () => _onSearch(_searchController.text),
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          hintStyle: const TextStyle(color: Color(0xFFC7C7CC), fontSize: 15),
        ),
        textInputAction: TextInputAction.search,
        onSubmitted: _onSearch,
        onChanged: (value) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 600), () {
            if (mounted) _onSearch(value);
          });
        },
      ),
    );
  }

  Widget _buildFilterTabs() {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: List.generate(_filterOptions.length, (i) {
          final isActive = i == _activeFilter;
          final label = _filterOptions[i];
          final isLast = i == _filterOptions.length - 1;
          return Padding(
            padding: EdgeInsets.only(right: isLast ? 0 : 8),
            child: GestureDetector(
              onTap: () => _onFilterChange(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: isActive
                      ? const Color(0xFF007AFF).withValues(alpha: 0.15)
                      : Colors.white.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isActive
                        ? const Color(0xFF007AFF)
                        : const Color(0x0F000000),
                    width: 1.5,
                  ),
                ),
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: isActive
                          ? const Color(0xFF007AFF)
                          : const Color(0xFF3C3C43),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildContractList() {
    return Consumer<ContractProvider>(
      builder: (context, provider, _) {
        if (provider.loading && provider.contracts.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (provider.contracts.isEmpty) {
          return const EmptyState(
            message: '暂无合同数据',
          );
        }
        return RefreshIndicator(
          onRefresh: () => provider.refresh(),
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            itemCount: provider.contracts.length + (provider.hasMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index >= provider.contracts.length) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                );
              }
              return _buildContractCard(provider.contracts[index]);
            },
          ),
        );
      },
    );
  }

  Color _getStatusColor(int status) {
    switch (status) {
      case 0: return const Color(0xFFFF9500); // 待审核 - 橙色
      case 1: return const Color(0xFF34C759); // 已生效 - 绿色
      case 2: return const Color(0xFFFF3B30); // 已驳回 - 红色
      case 3: return const Color(0xFF8E8E93); // 失败签约 - 灰色
      default: return const Color(0xFF8E8E93);
    }
  }

  Color _getStatusBg(int status) {
    switch (status) {
      case 0: return const Color(0xFFFF9500).withValues(alpha: 0.15);
      case 1: return const Color(0xFF34C759).withValues(alpha: 0.15);
      case 2: return const Color(0xFFFF3B30).withValues(alpha: 0.15);
      case 3: return const Color(0xFF8E8E93).withValues(alpha: 0.15);
      default: return const Color(0xFF8E8E93).withValues(alpha: 0.15);
    }
  }

  String _getStatusIcon(int status) {
    switch (status) {
      case 0: return '⏳'; // 待审核
      case 1: return '✅'; // 已生效
      case 2: return '⛔'; // 已驳回
      case 3: return '❌'; // 失败签约
      default: return '📄';
    }
  }

  Widget _buildContractCard(Contract contract) {
    final statusColor = _getStatusColor(contract.status);
    final statusBg = _getStatusBg(contract.status);

    return GestureDetector(
      onTap: () => context.push('/contract/${contract.id}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 32,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.8),
            width: 0.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ===== 头部：合同名 + 客户名 + 状态徽章 =====
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        contract.contractName ?? '未命名合同',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1C1C1E),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if ((contract.companyName ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            contract.companyName!,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF8E8E93),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_getStatusIcon(contract.status),
                          style: const TextStyle(fontSize: 14)),
                      const SizedBox(width: 4),
                      Text(
                        contract.statusLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ===== 信息区域 =====
            // 合同编号
            if ((contract.contractNo ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Text('🔖', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 8),
                    Text(
                      '编号：${contract.contractNo}',
                      style: const TextStyle(fontSize: 14, color: Color(0xFF5E5E5E)),
                    ),
                  ],
                ),
              ),

            // 联系人与电话
            Row(
              children: [
                const Text('👤', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    contract.contactName ?? '-',
                    style: const TextStyle(fontSize: 14, color: Color(0xFF5E5E5E)),
                  ),
                ),
                if ((contract.contactMobile ?? '').isNotEmpty) ...[
                  const Text('•',
                      style: TextStyle(fontSize: 12, color: Color(0xFFD1D1D6))),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => _makePhoneCall(contract.contactMobile!),
                    child: Text(
                      contract.contactMobile!,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFF007AFF),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),

            // 金额
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('💰', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _formatAmount(contract.amount),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFF9500),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 签约日期
            if ((contract.contractDate ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Text('📅', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 8),
                    Text(
                      '签约日期：${_formatDate(contract.contractDate)}',
                      style: const TextStyle(fontSize: 14, color: Color(0xFF5E5E5E)),
                    ),
                  ],
                ),
              ),

            // 跟进员工
            if ((contract.followUserName ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Text('📈', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 8),
                    Text(
                      '跟进员工：${contract.followUserName}',
                      style: const TextStyle(fontSize: 14, color: Color(0xFF5E5E5E)),
                    ),
                  ],
                ),
              ),

            // 合同文件数
            Row(
              children: [
                const Text('📄', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
                Text(
                  (contract.fileCount ?? 0) > 0
                      ? '合同文件 ${contract.fileCount} 份'
                      : '暂无合同文件',
                  style: TextStyle(
                    fontSize: 14,
                    color: (contract.fileCount ?? 0) > 0
                        ? const Color(0xFF34C759)
                        : const Color(0xFFC7C7CC),
                    fontWeight: (contract.fileCount ?? 0) > 0
                        ? FontWeight.w500
                        : FontWeight.normal,
                  ),
                ),
              ],
            ),

            // ===== 备注 =====
            if ((contract.remark ?? '').isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.only(top: 12),
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: Color(0x0D000000),
                      width: 0.5,
                    ),
                  ),
                ),
                child: Text(
                  '备注：${contract.remark}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF8E8E93),
                    height: 1.5,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
