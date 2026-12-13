import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class EmptyState extends StatelessWidget {
  final String message;
  final IconData icon;

  const EmptyState({
    super.key,
    this.message = '暂无数据',
    this.icon = Icons.inbox_outlined,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64, color: kTextTertiary),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(
              color: kTextSecondary,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}
