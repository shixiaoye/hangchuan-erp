import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 车牌号专用输入面板（自绘键盘）。
///
/// 系统 IME 没有车牌键盘（Flutter TextInputType 也无对应类型），故按国标
/// 「省份简称 + 发牌机关字母 + 序号」自绘：
///   - 第 1 格只出 31 个省份简称；
///   - 第 2 格只出字母（发牌机关必须为字母）；
///   - 其余格出字母 + 数字；字母集排除易与 1/0 混淆的 I、O；
///   - 普通牌 7 位、新能源 8 位可切换，普通牌末格允许 挂/学/警/港/澳。
class PlateInputSheet extends StatefulWidget {
  const PlateInputSheet({
    super.key,
    required this.initial,
    this.manualFallbackEnabled = true,
  });

  final String initial;

  /// 是否显示「改用系统键盘」入口（非国标车牌的兜底输入）
  final bool manualFallbackEnabled;

  static Future<PlateInputResult> show(
    BuildContext context, {
    String initial = '',
    bool manualFallbackEnabled = true,
  }) async {
    final result = await showModalBottomSheet<PlateInputResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PlateInputSheet(
        initial: initial,
        manualFallbackEnabled: manualFallbackEnabled,
      ),
    );
    return result ?? const PlateInputResult.cancelled();
  }

  @override
  State<PlateInputSheet> createState() => _PlateInputSheetState();
}

/// 面板返回值：提交的车牌，或请求改走系统键盘，或取消。
class PlateInputResult {
  const PlateInputResult.cancelled()
      : plate = null,
        useSystemKeyboard = false;
  const PlateInputResult.submitted(this.plate) : useSystemKeyboard = false;
  const PlateInputResult.toSystemKeyboard()
      : plate = null,
        useSystemKeyboard = true;

  final String? plate;
  final bool useSystemKeyboard;
}

const List<String> kPlateProvinces = [
  '京', '津', '冀', '晋', '蒙', '辽', '吉', '黑',
  '沪', '苏', '浙', '皖', '闽', '赣', '鲁', '豫',
  '鄂', '湘', '粤', '桂', '琼', '渝', '川', '贵',
  '云', '藏', '陕', '甘', '青', '宁', '新',
];

// 字母集不含 I、O
const List<String> kPlateLetters = [
  'Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'P',
  'A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L',
  'Z', 'X', 'C', 'V', 'B', 'N', 'M',
];

const List<String> kPlateDigits = [
  '1', '2', '3', '4', '5', '6', '7', '8', '9', '0',
];

const List<String> kPlateSuffixes = ['挂', '学', '警', '港', '澳'];

class _PlateInputSheetState extends State<PlateInputSheet> {
  late bool _newEnergy;
  late List<String> _cells;
  int _cursor = 0;
  String? _error;

  int get _len => _newEnergy ? 8 : 7;

  @override
  void initState() {
    super.initState();
    final raw = widget.initial.replaceAll('·', '').trim();
    _newEnergy = raw.length == 8;
    _cells = List.filled(_len, '');
    for (var i = 0; i < raw.length && i < _len; i++) {
      _cells[i] = raw[i];
    }
    _cursor = _cells.takeWhile((c) => c.isNotEmpty).length;
    if (_cursor >= _len) _cursor = _len - 1;
  }

  void _setLength(int len) {
    final next = List<String>.filled(len, '');
    for (var i = 0; i < _cells.length && i < len; i++) {
      next[i] = _cells[i];
    }
    _cells = next;
    _cursor = _cursor.clamp(0, len - 1);
  }

  void _tapKey(String key) {
    setState(() {
      _error = null;
      _cells[_cursor] = key;
      if (_cursor < _len - 1) _cursor++;
    });
  }

  void _backspace() {
    setState(() {
      _error = null;
      if (_cells[_cursor].isEmpty && _cursor > 0) _cursor--;
      _cells[_cursor] = '';
    });
  }

  void _clearAll() {
    setState(() {
      _error = null;
      _cells = List.filled(_len, '');
      _cursor = 0;
    });
  }

  /// 国标格式校验：简称 + 字母 + 字母/数字，末格可挂/学/警/港/澳
  String? _validate() {
    if (_cells.any((c) => c.isEmpty)) return '车牌号未填完整';
    if (!kPlateProvinces.contains(_cells[0])) return '首字需为省份简称';
    if (!kPlateLetters.contains(_cells[1])) return '第 2 位需为字母（不含 I、O）';
    for (var i = 2; i < _len; i++) {
      final c = _cells[i];
      final ok = kPlateLetters.contains(c) || kPlateDigits.contains(c);
      final okSuffix =
          !_newEnergy && i == _len - 1 && kPlateSuffixes.contains(c);
      if (!ok && !okSuffix) return '第 ${i + 1} 位字符不符合车牌格式';
    }
    return null;
  }

  void _submit() {
    final err = _validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.of(context).pop(PlateInputResult.submitted(_cells.join()));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF7F7FA),
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(),
            _buildPreview(),
            const SizedBox(height: 12),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!,
                    style: const TextStyle(fontSize: 12, color: kErrorColor)),
              ),
            _buildKeyboard(),
            _buildActions(),
            _buildManualFallback(),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 6),
      child: Row(
        children: [
          const Expanded(
            child: Text('车牌号输入',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: kTextPrimary)),
          ),
          _buildModeSwitch(),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, size: 22, color: kTextSecondary),
          ),
        ],
      ),
    );
  }

  /// 普通牌 / 新能源（7 位 / 8 位）切换
  Widget _buildModeSwitch() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE5E5EA)),
      ),
      child: Row(
        children: [
          _modeChip('普通', false),
          _modeChip('新能源', true),
        ],
      ),
    );
  }

  Widget _modeChip(String text, bool value) {
    final active = _newEnergy == value;
    return GestureDetector(
      onTap: () => setState(() {
        _newEnergy = value;
        _setLength(value ? 8 : 7);
        _error = null;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? kInfoColor : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 12, color: active ? Colors.white : kTextSecondary)),
      ),
    );
  }

  Widget _buildPreview() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < _len; i++) ...[
            if (i == 1) const _Dot(),
            _buildCell(i),
          ],
        ],
      ),
    );
  }

  Widget _buildCell(int i) {
    final selected = i == _cursor;
    return GestureDetector(
      onTap: () => setState(() => _cursor = i),
      child: Container(
        width: 30,
        height: 40,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
              color: selected ? kInfoColor : const Color(0xFFE5E5EA),
              width: selected ? 1.6 : 1),
        ),
        child: Text(
          _cells[i].isEmpty ? '·' : _cells[i],
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: _cells[i].isEmpty ? kTextTertiary : kTextPrimary,
          ),
        ),
      ),
    );
  }

  Widget _buildKeyboard() {
    // 第 1 格出简称，第 2 格出字母，其余出字母+数字；普通牌末格追加后缀键
    final List<String> keys;
    if (_cursor == 0) {
      keys = kPlateProvinces;
    } else if (_cursor == 1) {
      keys = kPlateLetters;
    } else if (!_newEnergy && _cursor == _len - 1) {
      keys = [...kPlateLetters, ...kPlateDigits, ...kPlateSuffixes];
    } else {
      keys = [...kPlateLetters, ...kPlateDigits];
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: LayoutBuilder(
        builder: (context, cons) {
          const gaps = 8;
          final perRow = _cursor == 0 ? 8 : 10;
          final w = (cons.maxWidth - (perRow - 1) * 4.0 - gaps) / perRow;
          return Wrap(
            spacing: 4,
            runSpacing: 5,
            children: keys
                .map((k) => _buildKey(k, w))
                .toList(growable: false),
          );
        },
      ),
    );
  }

  Widget _buildKey(String label, double width) {
    return GestureDetector(
      onTap: () => _tapKey(label),
      child: Container(
        width: width,
        height: 34,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Text(label,
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: kTextPrimary)),
      ),
    );
  }

  Widget _buildActions() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _clearAll,
              style: _actionStyle(),
              child: const Text('清空'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              onPressed: _backspace,
              style: _actionStyle(),
              child: const Text('退格'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ElevatedButton(
              onPressed: _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: kInfoColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: const Text('完成',
                  style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  ButtonStyle _actionStyle() => OutlinedButton.styleFrom(
        foregroundColor: kTextSecondary,
        side: const BorderSide(color: Color(0xFFD5D5DB)),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(vertical: 12),
      );

  Widget _buildManualFallback() {
    if (!widget.manualFallbackEnabled) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TextButton(
        onPressed: () => Navigator.of(context)
            .pop(const PlateInputResult.toSystemKeyboard()),
        child: const Text('改用系统键盘输入（军牌/使领牌等）',
            style: TextStyle(fontSize: 12, color: kTextSecondary)),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 3),
      child: Text('·',
          style: TextStyle(fontSize: 16, color: kTextTertiary)),
    );
  }
}