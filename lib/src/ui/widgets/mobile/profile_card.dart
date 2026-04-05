import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ProfileCard extends ConsumerStatefulWidget {
  const ProfileCard({super.key});

  @override
  ConsumerState<ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends ConsumerState<ProfileCard> {
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(12.0),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildTopView(context),
            SizedBox(height: 12.0),
            _buildMiddleView(context),
            SizedBox(height: 14.0),
            _buildBottomView(context),
          ],
        ),
      ),
    );
  }

  Widget _buildTopView(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("狗狗加速.com", style: TextStyle(fontWeight: FontWeight.bold)),
            Row(
              children: [
                Container(
                  width: 6.0,
                  height: 6.0,
                  decoration: BoxDecoration(color: Colors.green, shape: BoxShape.circle),
                ),
                SizedBox(width: 4.0),
                Text("正常  -  优先级: 高", style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ],
        ),
        Expanded(child: Container()),
        CircleButton(icon: Icons.sync, onPressed: () {}),
        SizedBox(width: 12.0),
        CircleButton(icon: Icons.edit_outlined, onPressed: () {}),
      ],
    );
  }

  Widget _buildMiddleView(BuildContext context) {
    return DefaultTextStyle(
      style: TextStyle(fontSize: Theme.of(context).textTheme.bodySmall?.fontSize ?? 12.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("52", style: TextStyle(fontWeight: FontWeight.bold)),
              Text("节点数"),
            ],
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("150GB/1000GB", style: TextStyle(fontWeight: FontWeight.bold)),
              Text("已用/总流量"),
            ],
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("2026-11-23", style: TextStyle(fontWeight: FontWeight.bold)),
              Text("到期时间"),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomView(BuildContext context) {
    return DefaultTextStyle(
      style: TextStyle(fontSize: 10.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: 0.3, minHeight: 4.0, borderRadius: BorderRadius.circular(2.0)),
                SizedBox(height: 2.0),
                Text("150GB/1000GB"),
              ],
            ),
          ),
          SizedBox(width: 12.0),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4.0),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
            child: Text("上次更新：2023-01-01 12:00:00"),
          ),
        ],
      ),
    );
  }
}

class CircleButton extends StatelessWidget {
  const CircleButton({super.key, required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: Ink(
          width: 32.0,
          height: 32.0,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Theme.of(context).colorScheme.outline, width: 1),
          ),
          child: Icon(icon, size: 16.0),
        ),
      ),
    );
  }
}
