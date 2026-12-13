import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/components/empty_state.dart';
import '../../../common/utils/chinese_context_menu.dart';
import '../../providers/follow_up_provider.dart';
import '../../providers/tab_provider.dart';
import '../../models/follow_up.dart';

class FollowUpListPage extends StatefulWidget {
  const FollowUpListPage({super.key});

  @override
  State<FollowUpListPage> createState() => _FollowUpListPageState();
}

class _FollowUpListPageState extends State<FollowUpListPage> {
  late final TabRefreshNotifier _tabRefreshNotifier;
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  int? _selectedStatus;

  static const _statusFilters = [
    {'value': null, 'name': '全部', 'color': 0xFF8E8E93},
    {'value': 1, 'name': '初步接触', 'color': 0xFF5AC8FA},
    {'value': 2, 'name': '待跟进', 'color': 0xFF007AFF},
    {'value': 3, 'name': '跟进中', 'color': 0xFFFF9500},
    {'value': 4, 'name': '意向客户', 'color': 0xFF5856D6},
    {'value': 5, 'name': '失败', 'color': 0xFFFF3B30},
    {'value': 6, 'name': '完成跟进', 'color': 0xFF34C759},
  ];

  @override
  void initState() {
    super.initState();
    _tabRefreshNotifier = context.read<TabRefreshNotifier>();
    _tabRefreshNotifier.addListener(_onTabRefresh);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<FollowUpProvider>().loadFollowUps(refresh: true);
    });
    _scrollController.addListener(_onScroll);
  }

  void _onTabRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<FollowUpProvider>().loadFollowUps(refresh: true, keyword: _searchController.text, status: _selectedStatus);
      }
    });
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      context.read<FollowUpProvider>().loadMore();
    }
  }

  @override
  void dispose() {
    _tabRefreshNotifier.removeListener(_onTabRefresh);
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  String _formatTime(String? time) {
    if (time == null || time.isEmpty) return '';
    try {
      final dt = DateTime.parse(time).toLocal();
      final M = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return '$M-$d $h:$m';
    } catch (_) {
      return time.length >= 16 ? time.substring(5, 16) : time;
    }
  }

  String _formatAmount(double? amount) {
    if (amount == null || amount == 0) return '';
    if (amount >= 10000) {
      return '${(amount / 10000).toStringAsFixed(1)}万';
    }
    return amount.toInt().toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(
          title: '跟进记录',
          showBack: false,
        ),
      ),
      body: Column(
        children: [
          // 搜索栏
          _buildSearchBar(),
          // 状态筛选
          _buildStatusFilter(),
          // 列表
          Expanded(
            child: Consumer<FollowUpProvider>(
              builder: (context, provider, _) {
                if (provider.loading && provider.followUps.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (provider.followUps.isEmpty) {
                  return const EmptyState(message: '暂无跟进记录');
                }
                return RefreshIndicator(
                  onRefresh: () => provider.loadFollowUps(refresh: true, keyword: _searchController.text, status: _selectedStatus),
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount:
                        provider.followUps.length + (provider.hasMore ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index >= provider.followUps.length) {
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2),
                            ),
                          ),
                        );
                      }
                      return _buildFollowUpCard(provider.followUps[index]);
                    },
                  ),
                );
              },
            ),
          ),
        ],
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
              color: const Color(0xFF007AFF).withOpacity(0.4),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: const Color(0xFF5AC8FA).withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: FloatingActionButton(
          heroTag: 'follow_up_add',
          onPressed: () async {
            await context.push('/follow-up/create');
            if (mounted) {
              context
                  .read<FollowUpProvider>()
                  .loadFollowUps(refresh: true, keyword: _searchController.text, status: _selectedStatus);
            }
          },
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: const Icon(Icons.add, color: Colors.white, size: 24),
        ),
      ),
    ),
    );
  }

  // ========== 搜索栏 ==========

  Widget _buildSearchBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F7),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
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
          hintText: '搜索跟进名称、联系人或公司...',
          prefixIcon: GestureDetector(
            onTap: () => _doSearch(_searchController.text),
            child: const Icon(Icons.search, color: Color(0xFF8E8E93), size: 20),
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          hintStyle: const TextStyle(color: Color(0xFFC7C7CC), fontSize: 15),
        ),
        textInputAction: TextInputAction.search,
        onSubmitted: (value) {
          _doSearch(value);
        },
      ),
    );
  }
  
  void _doSearch(String value) {
    context.read<FollowUpProvider>().loadFollowUps(refresh: true, keyword: value, status: _selectedStatus);
  }

  // ========== 状态筛选栏 ==========

  Widget _buildStatusFilter() {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemCount: _statusFilters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = _statusFilters[index];
          final value = filter['value'] as int?;
          final isActive = value == _selectedStatus;
          final color = Color(filter['color'] as int);
          return GestureDetector(
            onTap: () {
              if (value == _selectedStatus) return;
              setState(() => _selectedStatus = value);
              context
                  .read<FollowUpProvider>()
                  .loadFollowUps(refresh: true, keyword: _searchController.text, status: value);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: isActive ? color.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.8),
                border: Border.all(color: isActive ? color.withValues(alpha: 0.4) : Colors.black.withValues(alpha: 0.06)),
              ),
              child: Center(
                child: Text(
                  filter['name'] as String,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                    color: isActive ? color : const Color(0xFF3C3C43),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ========== 跟进卡片 ==========

  Widget _buildFollowUpCard(FollowUp item) {
    final statusColor = Color(item.statusColorHex);
    final statusBg = statusColor.withOpacity(0.15);

    return GestureDetector(
      onTap: () async {
        await context.push('/follow-up/${item.id}');
        if (mounted) {
          context.read<FollowUpProvider>().loadFollowUps(refresh: true, keyword: _searchController.text, status: _selectedStatus);
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.6),
          borderRadius: BorderRadius.circular(24),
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
          border: Border.all(
            color: Colors.white.withOpacity(0.8),
            width: 0.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题 + 状态徽章
            _buildHeader(item, statusColor, statusBg),

            const SizedBox(height: 12),

            // 公司信息
            if (item.customerName != null && item.customerName!.isNotEmpty)
              _buildCompanyRow(item),

            // 联系人
            _buildContactRow(item),

            // 跟进内容预览
            if (item.content != null && item.content!.isNotEmpty)
              _buildContentPreview(item),

            // 报价
            if (item.contactAmount != null && item.contactAmount! > 0)
              _buildPriceRow(item),

            // 下次跟进
            if ((item.upFollowTime != null && item.upFollowTime!.isNotEmpty) ||
                (item.nextFollowTime != null && item.nextFollowTime!.isNotEmpty) ||
                (item.nextFollowDesc != null && item.nextFollowDesc!.isNotEmpty))
              _buildNextFollowUp(item),

            // 底部：处理人 + 时间
            _buildFooter(item),
          ],
        ),
      ),
    );
  }

  // ---------- 头部 ----------

  Widget _buildHeader(FollowUp item, Color statusColor, Color statusBg) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            item.content ?? '跟进记录',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1C1C1E),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: statusBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: statusColor.withOpacity(0.2)),
          ),
          child: Text(
            item.statusName,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: statusColor,
            ),
          ),
        ),
      ],
    );
  }

  // ---------- 公司 ----------

  Widget _buildCompanyRow(FollowUp item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Text('🏢', style: TextStyle(fontSize: 16)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.customerName ?? '',
              style: const TextStyle(color: Color(0xFF3C3C43), fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- 联系人 ----------

  Widget _buildContactRow(FollowUp item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Text('👤', style: TextStyle(fontSize: 16)),
          const SizedBox(width: 8),
          Text(
            item.contact ?? '未知联系人',
            style: const TextStyle(color: Color(0xFF3C3C43), fontSize: 14),
          ),
          if (item.contactMobile != null && item.contactMobile!.isNotEmpty) ...[
            const SizedBox(width: 12),
            const Text('📱', style: TextStyle(fontSize: 14)),
            const SizedBox(width: 6),
            Text(
              item.contactMobile!,
              style: const TextStyle(color: Color(0xFF007AFF), fontSize: 14),
            ),
          ],
        ],
      ),
    );
  }

  // ---------- 跟进内容预览 ----------

  Widget _buildContentPreview(FollowUp item) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F7).withOpacity(0.8),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        item.content!,
        style: const TextStyle(
          color: Color(0xFF5E5E5E),
          fontSize: 14,
          height: 1.5,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  // ---------- 报价 ----------

  Widget _buildPriceRow(FollowUp item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          const Text('💰', style: TextStyle(fontSize: 16)),
          const SizedBox(width: 8),
          const Text(
            '初步报价：',
            style: TextStyle(color: Color(0xFF5E5E5E), fontSize: 14),
          ),
          Text(
            '¥${_formatAmount(item.contactAmount)}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF34C759),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- 下次跟进 ----------

  Widget _buildNextFollowUp(FollowUp item) {
    // 下次跟进时间优先取最新跟进计划，回退到跟进记录的计划跟进时间
    final nextTime = (item.nextFollowTime != null && item.nextFollowTime!.isNotEmpty)
        ? item.nextFollowTime
        : item.upFollowTime;
    final desc = item.nextFollowDesc ?? '';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF007AFF).withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF007AFF).withOpacity(0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('📅', style: TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              const Text(
                '下次跟进',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF007AFF),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                _formatTime(nextTime),
                style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
              ),
            ],
          ),
          // 下次跟进内容
          if (desc.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              desc,
              style: const TextStyle(fontSize: 12, color: Color(0xFF6E6E73)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  // ---------- 底部 ----------

  Widget _buildFooter(FollowUp item) {
    final handler = item.handler?.isNotEmpty == true ? item.handler! : null;
    return Container(
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: Color(0x0D000000), width: 0.5),
        ),
      ),
      child: Row(
        children: [
          // 处理人头像
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF5856D6), Color(0xFF7B79E8)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                handler?.isNotEmpty == true ? handler!.characters.first : '?',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              handler ?? '用户',
              style: const TextStyle(color: Color(0xFF3C3C43), fontSize: 14),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const Text('🕐', style: TextStyle(fontSize: 14)),
          const SizedBox(width: 4),
          Text(
            _formatTime(item.createTime),
            style: const TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
          ),
        ],
      ),
    );
  }
}
