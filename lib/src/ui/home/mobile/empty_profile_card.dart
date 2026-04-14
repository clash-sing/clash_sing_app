import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class EmptyProfileCard extends ConsumerWidget {
  const EmptyProfileCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      width: double.infinity,
      child: Card(
        clipBehavior: Clip.antiAlias, // ⭐ 关键：让波纹不超出 Card 圆角边界
        margin: EdgeInsets.zero,
        child: InkWell(
          onTap: () {
            context.push(AppRouter.editSub);
          },
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 16.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.file_open, size: 48.0),
                SizedBox(height: 8.0),
                Text('暂无订阅', style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(height: 8.0),
                Text('点击导入订阅以开始使用', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
