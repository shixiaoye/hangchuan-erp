import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

class NavBar extends StatelessWidget implements PreferredSizeWidget {
  final String? title;
  final bool showBack;
  final String? backText;
  final bool marginBottom;
  final bool transparent;
  final List<Widget>? actions;
  final VoidCallback? onBack;

  const NavBar({
    super.key,
    this.title,
    this.showBack = true,
    this.backText = '返回',
    this.marginBottom = false,
    this.transparent = false,
    this.actions,
    this.onBack,
  });

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final statusBarHeight = MediaQuery.of(context).padding.top;
    final bottomPadding = marginBottom ? 12.0 : 0.0;

    return Container(
      padding: EdgeInsets.only(top: statusBarHeight),
      margin: EdgeInsets.only(bottom: bottomPadding),
      decoration: BoxDecoration(
        color: transparent ? Colors.transparent : kNavBarBg,
        border: Border(
          bottom: BorderSide(
            color: transparent ? Colors.transparent : kNavBarBorder,
            width: 0.5,
          ),
        ),
      ),
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // 左侧：返回按钮
                if (showBack)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    child: GestureDetector(
                      onTap: onBack ?? () {
                        final router = GoRouter.of(context);
                        if (router.canPop()) {
                          router.pop();
                        } else {
                          // 兜底：路由栈不可弹时尝试系统返回
                          Navigator.maybePop(context);
                        }
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.arrow_back_ios,
                            size: 18,
                            color: kPrimaryColor,
                          ),
                          if (backText != null)
                            Text(
                              backText!,
                              style: const TextStyle(
                                color: kPrimaryColor,
                                fontSize: 16,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                // 中间：标题
                if (title != null)
                  Positioned(
                    left: 60,
                    right: 60,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: Text(
                        title!,
                        style: AppTextStyles.navTitle,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                // 右侧：操作区
                if (actions != null)
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: actions!,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
