import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_bottom_sheet.dart';
import 'zh_context_menu.dart';

/// 核销原因候选（1=损坏 2=规格不符 3=已协商免补发，与后端 writeOffType 对齐）
const _reasons = [
  ('1', '损坏'),
  ('2', '规格不符'),
  ('3', '已协商免补发'),
];

/// 申请核销（免补发）底部弹层 —— 首页差异卡片与送货单详情页共用
///
/// 此前这两个页面各写了一份 showModalBottomSheet（含 viewInsets 键盘避让、
/// StatefulBuilder 局部刷新、提交中禁用），改一处必漏另一处；现统一走
/// [showAppActionSheet] 外壳，键盘避让/防溢出/防静默丢内容由外壳兜住。
///
/// [subtitle] 为空时用通用说明；首页按送货单号带出更具体的提示。
/// [onSubmit] 返回 true 表示提交成功（弹层随即关闭），false 留在原地重试；
/// 失败提示与数据刷新都由调用方在 onSubmit 内完成，弹层不关心业务语义。
Future<void> showWriteOffSheet(
  BuildContext context, {
  String? subtitle,
  required Future<bool> Function(String writeOffType, String remark) onSubmit,
}) async {
  final remarkCtrl = TextEditingController();
  var writeOffType = _reasons.first.$1;

  await showAppActionSheet(
    context,
    AppActionSheetConfig(
      title: '📝 申请核销（免补发）',
      hint: subtitle ?? '不再补发，提交后等待仓库确认，确认后差异关闭',
      children: [
        _ReasonSelector(
          initial: writeOffType,
          onChanged: (v) => writeOffType = v,
        ),
        const SizedBox(height: 12),
        // 核销说明（灰底圆角，沿用原两处样式）
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFF5F5F7),
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            controller: remarkCtrl,
            maxLines: 3,
            maxLength: 200,
            style: const TextStyle(fontSize: 14, color: kTextPrimary),
            // 文本选择工具条强制中文（复制/粘贴/全选）
            contextMenuBuilder: buildZhContextMenu,
            decoration: const InputDecoration(
              hintText: '核销说明（可选，如：物料已协商无需补发）',
              hintStyle: TextStyle(fontSize: 13, color: Color(0xFFC7C7CC)),
              border: InputBorder.none,
              counterText: '',
            ),
          ),
        ),
      ],
      confirmText: '提交核销申请',
      onConfirm: () => onSubmit(writeOffType, remarkCtrl.text.trim()),
      // 有说明输入，禁用下拉/遮罩关闭，避免静默丢掉已填内容
      dismissible: false,
    ),
  );
  remarkCtrl.dispose();
}

/// 原因单选 chips
///
/// 选中态必须活在这个组件自己的 State 里：弹层挂在独立子树上，调用页的
/// setState 触不到它，若由调用页持有当前原因，点选后不会刷新。
class _ReasonSelector extends StatefulWidget {
  const _ReasonSelector({required this.initial, required this.onChanged});

  final String initial;
  final ValueChanged<String> onChanged;

  @override
  State<_ReasonSelector> createState() => _ReasonSelectorState();
}

class _ReasonSelectorState extends State<_ReasonSelector> {
  late String _selected = widget.initial;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _reasons.map((r) {
        final selected = _selected == r.$1;
        return GestureDetector(
          onTap: () {
            if (selected) return;
            setState(() => _selected = r.$1);
            widget.onChanged(r.$1);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: selected
                  ? kInfoColor.withOpacity(0.1)
                  : const Color(0xFFF5F5F7),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? kInfoColor : Colors.transparent,
                width: 1,
              ),
            ),
            child: Text(
              r.$2,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? kInfoColor : kTextPrimary,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
