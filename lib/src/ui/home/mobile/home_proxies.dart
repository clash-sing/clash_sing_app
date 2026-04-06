import 'package:clash_sing_app/src/ui/widgets/square_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeProxies extends ConsumerStatefulWidget {
  const HomeProxies({super.key});

  @override
  ConsumerState<HomeProxies> createState() => _HomeProxiesState();
}

class _HomeProxiesState extends ConsumerState<HomeProxies> {
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildTopView(context),
        SizedBox(height: 8.0),
        _buildMiddleView(context),
      ],
    );
  }

  Widget _buildTopView(BuildContext context) {
    return Row(
      children: [
        Text('节点选择', style: TextStyle(fontWeight: FontWeight.bold)),
        Expanded(child: Container()),
        SquareButton(icon: Icons.sync, onPressed: () {}),
        SizedBox(width: 12.0),
        SquareButton(icon: Icons.settings, onPressed: () {}),
        SizedBox(width: 12.0),
        MaterialButton(
          height: 32.0,
          onPressed: () {},
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8.0),
            side: BorderSide(color: Theme.of(context).colorScheme.onSurface, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.list_outlined, size: 16.0),
              SizedBox(width: 8.0),
              Text('全部节点', style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMiddleView(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(Icons.flag, color: Colors.red),
        title: Text('香港 01 -Premium'),
        subtitle: Row(
          children: [
            Container(
              padding: EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
              decoration: BoxDecoration(
                color: Theme.of(context).splashColor,
                borderRadius: BorderRadius.circular(4.0),
              ),
              child: Center(child: Text('25ms', style: Theme.of(context).textTheme.bodySmall)),
            ),
            SizedBox(width: 8.0),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
              decoration: BoxDecoration(
                color: Theme.of(context).splashColor,
                borderRadius: BorderRadius.circular(4.0),
              ),
              child: Center(child: Text('TROJAN', style: Theme.of(context).textTheme.bodySmall)),
            ),
            SizedBox(width: 8.0),
            Icon(Icons.signal_cellular_alt),
          ],
        ),
        trailing: SquareButton(icon: Icons.speed, onPressed: () {},),
      ),
    );
  }
}
