import 'package:flutter/material.dart';

// 主色调（已全端收敛到 iOS 蓝：与各业务详情页/列表页实际在用的
// 0xFF007AFF 对齐，首页、登录、意向详情、NavBar 不再单独用紫蓝）
const Color kPrimaryColor = Color(0xFF007AFF);
const Color kPrimaryLightColor = Color(0xFF5AC8FA);

// 背景色（与各页 Scaffold 实际用的 0xFFF2F2F7 对齐）
const Color kBackgroundColor = Color(0xFFF2F2F7);
const Color kCardColor = Colors.white;

// 文字色
const Color kTextPrimary = Color(0xFF1C1C1E);
const Color kTextSecondary = Color(0xFF8E8E93);
const Color kTextTertiary = Color(0xFFC7C7CC);

// 边框/分割线
const Color kDividerColor = Color(0xFFE5E5EA);
const Color kBorderColor = Color(0xFFD1D1D6);

// 状态色
const Color kSuccessColor = Color(0xFF34C759);
const Color kWarningColor = Color(0xFFFF9500);
const Color kErrorColor = Color(0xFFFF3B30);
const Color kInfoColor = Color(0xFF007AFF);

// 导航栏
const Color kNavBarBg = Color(0xB8F2F2F7); // rgba(242,242,247,0.72)
const Color kNavBarBorder = Color(0x0F000000); // rgba(0,0,0,0.06)

// TabBar
const Color kTabActiveColor = kPrimaryColor;
const Color kTabInactiveColor = Color(0xFF8E8E93);

// 列表卡片（毛玻璃）统一口径
// 客户/合同/跟进/意向/消息五个列表页的卡片此前圆角 10 / 20 / 24、阴影层数、玻璃浓度各写各的，
// 这里收敛成一套：24 与各页编辑/详情主卡片、仓库端列表卡片同值；阴影用「远淡 + 近浓」两层。
const double kCardRadius = 24;
const double kCardPadding = 16;
const double kCardGap = 12;
const Color kCardGlassBorderColor = Color(0xCCFFFFFF); // white 0.8
const double kCardBorderWidth = 0.5;
const List<BoxShadow> kCardShadow = [
  BoxShadow(color: Color(0x14000000), blurRadius: 32, offset: Offset(0, 8)), // black 0.08
  BoxShadow(color: Color(0x0A000000), blurRadius: 8, offset: Offset(0, 2)), // black 0.04
];

/// 列表卡片装饰：五个列表页共用。alpha 是白底透明度（页面底色统一为 kBackgroundColor，
/// 0.85 接近纯白、数值越低越"透"），需要弱化（如已读条目）时调低 alpha 即可。
BoxDecoration cardGlass({double alpha = 0.85}) => BoxDecoration(
      color: Colors.white.withValues(alpha: alpha),
      borderRadius: BorderRadius.circular(kCardRadius),
      border: Border.all(color: kCardGlassBorderColor, width: kCardBorderWidth),
      boxShadow: kCardShadow,
    );
