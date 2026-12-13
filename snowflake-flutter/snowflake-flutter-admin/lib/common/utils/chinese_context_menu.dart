import 'package:flutter/material.dart';

/// 中文上下文菜单构建器
/// 将系统默认的英文复制/粘贴/全选等菜单项显示为中文
AdaptiveTextSelectionToolbar chineseContextMenuBuilder(
  BuildContext context,
  EditableTextState editableTextState,
) {
  final List<ContextMenuButtonItem> buttonItems =
      editableTextState.contextMenuButtonItems;

  final List<ContextMenuButtonItem> chineseItems = buttonItems.map((item) {
    final String? label = _translateLabel(item.type, item.label);
    return ContextMenuButtonItem(
      label: label,
      onPressed: item.onPressed,
      type: item.type,
    );
  }).toList();

  return AdaptiveTextSelectionToolbar.buttonItems(
    buttonItems: chineseItems,
    anchors: editableTextState.contextMenuAnchors,
  );
}

String? _translateLabel(ContextMenuButtonType type, String? originalLabel) {
  switch (type) {
    case ContextMenuButtonType.copy:
      return '复制';
    case ContextMenuButtonType.paste:
      return '粘贴';
    case ContextMenuButtonType.selectAll:
      return '全选';
    case ContextMenuButtonType.cut:
      return '剪切';
    case ContextMenuButtonType.delete:
      return '删除';
    case ContextMenuButtonType.lookUp:
      return '查询';
    case ContextMenuButtonType.share:
      return '分享';
    case ContextMenuButtonType.searchWeb:
      return '网页搜索';
    case ContextMenuButtonType.liveTextInput:
      return '实况文本';
    case ContextMenuButtonType.custom:
      return originalLabel;
  }
}
