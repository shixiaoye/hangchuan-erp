import 'package:flutter/material.dart';

/// 文本选择工具条强制中文化
///
/// 将长按输入框弹出的复制/剪切/粘贴/全选等按钮强制显示中文，
/// 不依赖系统语言与本地化解析（即使设备为英文系统也显示中文）。
///
/// 用法：给所有 TextField / TextFormField 传入：
/// ```dart
/// contextMenuBuilder: buildZhContextMenu,
/// ```
Widget buildZhContextMenu(
    BuildContext context, EditableTextState editableTextState) {
  final items = editableTextState.contextMenuButtonItems
      .map((item) => item.copyWith(label: _zhLabel(item)))
      .toList();
  return AdaptiveTextSelectionToolbar.buttonItems(
    anchors: editableTextState.contextMenuAnchors,
    buttonItems: items,
  );
}

/// 按钮类型 → 中文文案（无中文映射的类型保留原 label）
String? _zhLabel(ContextMenuButtonItem item) {
  switch (item.type) {
    case ContextMenuButtonType.cut:
      return '剪切';
    case ContextMenuButtonType.copy:
      return '复制';
    case ContextMenuButtonType.paste:
      return '粘贴';
    case ContextMenuButtonType.selectAll:
      return '全选';
    case ContextMenuButtonType.delete:
      return '删除';
    case ContextMenuButtonType.lookUp:
      return '查询';
    case ContextMenuButtonType.searchWeb:
      return '网页搜索';
    case ContextMenuButtonType.share:
      return '分享';
    case ContextMenuButtonType.liveTextInput:
      return '实况文本';
    case ContextMenuButtonType.custom:
      return item.label;
  }
}
