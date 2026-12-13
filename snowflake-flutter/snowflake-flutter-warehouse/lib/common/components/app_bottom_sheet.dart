import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'zh_context_menu.dart';

/// 底部弹层统一外壳（短表单/确认类）。
///
/// 为什么要抽这一份：仓库端 `_buildActionModal`（手搓居中弹窗）已经在 5 个页面里各复制
/// 了一份（inbound_list / requisition_list / outbound_list / stock_check_detail /
/// submit_detail），样式与键盘避让逻辑全靠抄，改一处漏四处。
///
/// 形态约定（与业务端/供应商端/发货端已有的 showModalBottomSheet 用法对齐）：
///   - 输入项 ≤2 且无动态明细行 → 本弹层；
///   - 有动态明细行（行数由数据决定）→ 独立页面，别硬塞进弹层（确认入库就是这么崩的）。
///
/// 三个 showModalBottomSheet 的固有坑，这里一次性兜住：
///   1. 它不处理软键盘 → 必须自行用 viewInsets 上推并压缩最大高度；
///   2. builder 只构建一次，外部页面 setState 触不到它 → busy 状态由本外壳自己管，
///      所以 onConfirm 是 `Future<bool> Function()`：返回 true 才关闭，false 留在原地重试；
///   3. 下拉手势和点遮罩会静默丢掉已输入内容 → 有输入项时把 dismissible 设为 false，
///      用户只能走关闭按钮或确认按钮这类显式出口。
class AppActionSheetConfig {
  const AppActionSheetConfig({
    required this.title,
    this.hint,
    this.children = const [],
    required this.confirmText,
    this.onConfirm,
    this.secondaryText,
    this.onSecondary,
    this.secondaryColor = kErrorColor,
    this.confirmColor = kInfoColor,
    this.dismissible = true,
  });

  final String title;
  final String? hint;

  /// 表单区：一般放 AppSheetInput，controller 由调用页面持有
  final List<Widget> children;

  final String confirmText;

  /// 返回 true 表示业务成功、关闭弹层；返回 false 保持打开（按钮自动恢复可点）
  final Future<bool> Function()? onConfirm;

  final String? secondaryText;
  final Future<bool> Function()? onSecondary;
  final Color secondaryColor;
  final Color confirmColor;

  /// 是否允许下拉/点遮罩关闭；弹层里有输入项时应传 false
  final bool dismissible;
}

/// 弹出底部操作面板。
///
/// 返回值：true 表示点了确认且业务成功（弹层已关闭）；false 表示被关闭/取消。
/// 需要拿确认结果做后续处理的调用方（例如弹层里编辑一条明细）可以直接 await。
///
/// 调用方示例：
/// ```dart
/// await showAppActionSheet(context, AppActionSheetConfig(
///   title: '✅ 审核收货单',
///   hint: '通过后进入已审核状态，可确认入库',
///   children: [AppSheetInput(controller: _reviewerCtrl, hint: '审核人（可选）')],
///   confirmText: '确认通过',
///   onConfirm: () async => _review(pass: true),
///   secondaryText: '驳回',
///   onSecondary: () async => _review(pass: false),
///   dismissible: false,
/// ));
/// ```
Future<bool> showAppActionSheet(
  BuildContext context,
  AppActionSheetConfig config,
) async {
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    enableDrag: config.dismissible,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => _AppActionSheetBody(config: config),
  );
  return confirmed ?? false;
}

class _AppActionSheetBody extends StatefulWidget {
  const _AppActionSheetBody({required this.config});

  final AppActionSheetConfig config;

  @override
  State<_AppActionSheetBody> createState() => _AppActionSheetBodyState();
}

class _AppActionSheetBodyState extends State<_AppActionSheetBody> {
  // busy 必须活在本组件自己的 State 里：弹层挂在独立子树上，放 StatelessWidget
  // 的字段会被每次重建重置，提交中状态一刷就没了
  bool _busy = false;

  AppActionSheetConfig get config => widget.config;

  // showModalBottomSheet 没有 barrierDismissible 开关，遮罩点击/系统返回只能靠
  // 弹层根部的 PopScope 拦；拦下后需要退出时先放开这个标记再 pop
  late bool _allowClose = config.dismissible;

  void _close({bool confirmed = false}) {
    if (!mounted) return;
    setState(() => _allowClose = true);
    // 同一帧内直接 pop 会被仍为旧值的 canPop 拦回来，必须等重建完成
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(confirmed);
    });
  }

  /// 跑一个动作：置 busy → 等业务返回 → 成功则关闭弹层，失败则恢复按钮
  Future<void> _run(Future<bool> Function()? action) async {
    if (action == null || _busy) return;
    setState(() => _busy = true);
    final ok = await action();
    if (!mounted) return;
    if (!ok) {
      setState(() => _busy = false);
      return;
    }
    _close(confirmed: true);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    // 键盘弹起时可用高度会被吃掉一半以上，留 260 下限保证表单至少还能滚
    var maxH = mq.size.height * 0.85 - mq.viewInsets.bottom;
    if (maxH < 260) maxH = 260;

    return Padding(
      // 整个面板上推，避免输入框被键盘盖住
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: PopScope(
          // 提交中、或弹层里有未提交的输入时，不让遮罩点击/返回键静默丢掉内容
          canPop: _allowClose && !_busy,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            FocusScope.of(context).unfocus();
          },
          child: GestureDetector(
            // 点面板空白处收起键盘（输入框自身消费点击，不冲突）
            onTap: () => FocusScope.of(context).unfocus(),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _dragHandle(),
                  _header(),
                  Flexible(child: _form()),
                  _actions(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dragHandle() {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      width: 36,
      height: 4,
      decoration: BoxDecoration(
        color: const Color(0xFFE0E0E5),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              config.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: kTextPrimary,
              ),
            ),
          ),
          IconButton(
            onPressed: _busy ? null : _close,
            icon: const Icon(Icons.close, color: kTextSecondary, size: 24),
          ),
        ],
      ),
    );
  }

  Widget _form() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (config.hint != null) ...[
            Text(
              config.hint!,
              style: const TextStyle(fontSize: 13, color: kTextSecondary),
            ),
            const SizedBox(height: 12),
          ],
          ...config.children,
        ],
      ),
    );
  }

  Widget _actions() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Row(
        children: [
          if (config.secondaryText != null) ...[
            Expanded(
              child: _button(
                text: config.secondaryText!,
                bg: config.secondaryColor,
                onTap: () => _run(config.onSecondary),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: _button(
              text: config.confirmText,
              bg: config.confirmColor,
              onTap: () => _run(config.onConfirm),
            ),
          ),
        ],
      ),
    );
  }

  Widget _button({
    required String text,
    required Color bg,
    required VoidCallback onTap,
  }) {
    return TextButton(
      onPressed: _busy ? null : onTap,
      style: TextButton.styleFrom(
        backgroundColor: bg,
        disabledBackgroundColor: bg.withOpacity(0.5),
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        padding: const EdgeInsets.symmetric(vertical: 14),
      ),
      child: Text(
        _busy ? '处理中...' : text,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// 弹层里的单行输入，样式与页面内 `_actionInput` 保持一致（白底白框 + 淡阴影）。
class AppSheetInput extends StatelessWidget {
  const AppSheetInput({
    super.key,
    required this.controller,
    required this.hint,
    this.maxLines = 1,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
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
        child: TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          // 文本选择工具条强制中文
          contextMenuBuilder: buildZhContextMenu,
          style: const TextStyle(fontSize: 15, color: kTextPrimary),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Color(0xFFC7C7CC), fontSize: 15),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Colors.white, width: 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Colors.white, width: 1),
            ),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
    );
  }
}

/// 底部单选抽屉的一项
class AppPickerOption {
  const AppPickerOption({required this.label, this.subtitle});

  final String label;
  final String? subtitle;
}

/// 单选底部抽屉：返回选中项下标，取消/下滑返回 null。
///
/// 仓库、状态、出库类型这类「一列候选」都用它，替代原来各自手搓的居中弹窗。
/// 需要服务端搜索的物料库不适合一次性传全量选项，另建专用弹层。
///
/// [bottomInset] 用于底部有悬浮 Dock 的 tab 页：Dock 会盖住抽屉下沿，
/// 把列表末尾顶到 Dock 上方；push 出来的全屏页无需传。
Future<int?> showAppPickerSheet(
  BuildContext context, {
  required String title,
  required List<AppPickerOption> options,
  int? selectedIndex,
  bool searchable = false,
  String searchHint = '搜索',
  String emptyText = '暂无可选项',
  double bottomInset = 0,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _AppPickerSheetBody(
      title: title,
      options: options,
      selectedIndex: selectedIndex,
      searchable: searchable,
      searchHint: searchHint,
      emptyText: emptyText,
      bottomInset: bottomInset,
    ),
  );
}

class _AppPickerSheetBody extends StatefulWidget {
  const _AppPickerSheetBody({
    required this.title,
    required this.options,
    required this.selectedIndex,
    required this.searchable,
    required this.searchHint,
    required this.emptyText,
    required this.bottomInset,
  });

  final String title;
  final List<AppPickerOption> options;
  final int? selectedIndex;
  final bool searchable;
  final String searchHint;
  final String emptyText;
  final double bottomInset;

  @override
  State<_AppPickerSheetBody> createState() => _AppPickerSheetBodyState();
}

class _AppPickerSheetBodyState extends State<_AppPickerSheetBody> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _keyword = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// 保留原始下标，选中后直接回传，调用方不必再做一次文本匹配
  List<int> get _visibleIndexes {
    if (_keyword.isEmpty) {
      return List<int>.generate(widget.options.length, (i) => i);
    }
    final k = _keyword.toLowerCase();
    return [
      for (var i = 0; i < widget.options.length; i++)
        if (widget.options[i].label.toLowerCase().contains(k) ||
            (widget.options[i].subtitle ?? '').toLowerCase().contains(k))
          i,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final maxH = mq.size.height * 0.8 - mq.viewInsets.bottom;
    final visible = _visibleIndexes;

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH < 240 ? 240 : maxH),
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
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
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
              if (widget.searchable)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _keyword = v.trim()),
                    contextMenuBuilder: buildZhContextMenu,
                    decoration: InputDecoration(
                      hintText: widget.searchHint,
                      hintStyle: const TextStyle(color: kTextTertiary),
                      prefixIcon: const Icon(
                        Icons.search,
                        size: 18,
                        color: kTextSecondary,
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
                child: visible.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(40),
                        child: Text(
                          widget.emptyText,
                          style: const TextStyle(
                            fontSize: 13,
                            color: kTextSecondary,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          4,
                          16,
                          16 + widget.bottomInset,
                        ),
                        itemCount: visible.length,
                        itemBuilder: (_, i) {
                          final index = visible[i];
                          final option = widget.options[index];
                          final selected = widget.selectedIndex == index;
                          return GestureDetector(
                            onTap: () => Navigator.of(context).pop(index),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? const Color(0xFFE8F4FF)
                                    : const Color(0xFFF7F7FA),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: selected
                                      ? const Color(0xFF007AFF)
                                      : Colors.transparent,
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          option.label,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                            color: selected
                                                ? const Color(0xFF007AFF)
                                                : kTextPrimary,
                                          ),
                                        ),
                                        if (option.subtitle != null) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            option.subtitle!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: kTextSecondary,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (selected)
                                    const Text(
                                      '✓',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF007AFF),
                                      ),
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
