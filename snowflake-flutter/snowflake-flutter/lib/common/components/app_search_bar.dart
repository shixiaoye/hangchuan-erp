import 'dart:async';

import 'package:flutter/material.dart';

import '../utils/chinese_context_menu.dart';

/// 列表页通用搜索框
///
/// 各列表页此前各自复制了一份搜索栏，样式（圆角/底色/字号）和行为（防抖、清除）
/// 都略有差异。这里统一收敛：输入 600ms 防抖后回调、键盘“搜索”立即回调、
/// 有内容时右侧显示清除按钮（左侧已有放大镜，右侧不再重复放一个）。
///
/// 防抖定时器由组件自己持有并释放，页面只需提供 controller 和 [onSearch]。
class AppSearchBar extends StatefulWidget {
  final TextEditingController controller;
  final String hintText;

  /// 防抖结束或按下键盘搜索后触发，参数已去掉首尾空格
  final ValueChanged<String> onSearch;

  final EdgeInsets margin;

  final Duration debounceDuration;

  const AppSearchBar({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onSearch,
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 12),
    this.debounceDuration = const Duration(milliseconds: 600),
  });

  @override
  State<AppSearchBar> createState() => _AppSearchBarState();
}

class _AppSearchBarState extends State<AppSearchBar> {
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  /// 取消未触发的防抖并立即回调，避免回车后旧定时器再补一次请求
  void _emit(String value) {
    _debounce?.cancel();
    widget.onSearch(value.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: widget.margin,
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
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: widget.controller,
        builder: (context, value, _) => TextField(
          controller: widget.controller,
          // 文本选择工具条强制中文
          contextMenuBuilder: chineseContextMenuBuilder,
          decoration: InputDecoration(
            hintText: widget.hintText,
            prefixIcon: const Icon(Icons.search, color: Color(0xFF8E8E93), size: 20),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close, color: Color(0xFF8E8E93), size: 20),
                    onPressed: () {
                      widget.controller.clear();
                      _emit('');
                    },
                  ),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            hintStyle: const TextStyle(color: Color(0xFFC7C7CC), fontSize: 15),
          ),
          textInputAction: TextInputAction.search,
          onSubmitted: _emit,
          onChanged: (value) {
            _debounce?.cancel();
            _debounce = Timer(widget.debounceDuration, () {
              if (mounted) _emit(value);
            });
          },
        ),
      ),
    );
  }
}
