import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/widgets/circle_button.dart';
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:clash_sing_app/src/utils/date_util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

class ProfileCard extends ConsumerStatefulWidget {
  const ProfileCard({this.isHomePage = false, required this.profile, super.key});
  final bool isHomePage;
  final Profile profile;

  @override
  ConsumerState<ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends ConsumerState<ProfileCard> {
  String _usedData = '--';
  String _totalData = '--';
  double _usedRate = 0.0;

  @override
  Widget build(BuildContext context) {
    if (widget.profile.userInfo?.total != null) {
      _totalData = BytesFormat.format(widget.profile.userInfo!.total!);
    }
    final int? upload = widget.profile.userInfo?.upload;
    final int? download = widget.profile.userInfo?.download;
    if (upload != null || download != null) {
      final int numUsed = (upload ?? 0) + (download ?? 0);
      _usedData = BytesFormat.format(numUsed);
      _usedRate = numUsed / (widget.profile.userInfo?.total ?? numUsed);
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildTopView(context),
            SizedBox(height: 16.0),
            _buildMiddleView(context),
            Divider(height: 32.0),
            _buildBottomView(context),
          ],
        ),
      ),
    );
  }

  Widget _buildTopView(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.profile.name, style: TextStyle(fontWeight: FontWeight.bold)),
              Row(
                mainAxisSize: MainAxisSize.max,
                children: [
                  if (widget.profile.typed.webPageUrl != null) ...[
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          launchUrl(Uri.parse(widget.profile.typed.webPageUrl!));
                        },
                        child: Text(
                          widget.profile.typed.webPageUrl!,
                          style: TextStyle(
                            color: Colors.blue,
                            fontSize: Theme.of(context).textTheme.bodyMedium?.fontSize,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 8.0),
                  ],
                ],
              ),
            ],
          ),
        ),
        CircleButton(icon: Icons.sync, onPressed: () {}),
        SizedBox(width: 12.0),
        CircleButton(
          icon: Icons.edit_outlined,
          onPressed: () {
            context.push(AppRouter.editSub.replaceFirst(':id', widget.profile.id.toString()));
          },
        ),
        if (!widget.isHomePage) ...[
          SizedBox(width: 12.0),
          CircleButton(icon: Icons.delete, onPressed: () {}),
        ],
      ],
    );
  }

  Widget _buildMiddleView(BuildContext context) {
    return DefaultTextStyle.merge(
      style: TextStyle(fontSize: Theme.of(context).textTheme.bodySmall?.fontSize),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.profile.outboundsCount?.toString() ?? '--',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text("节点数"),
            ],
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("$_usedData/$_totalData", style: TextStyle(fontWeight: FontWeight.bold)),
              Text("已用/总流量"),
            ],
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.profile.userInfo?.expire != null
                    ? DateUtil.formatDate(
                        widget.profile.userInfo!.expire!,
                        format: DateUtil.yyyyMMdd,
                      )
                    : '--',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text("到期时间"),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomView(BuildContext context) {
    return DefaultTextStyle.merge(
      style: TextStyle(fontSize: (Theme.of(context).textTheme.bodySmall?.fontSize ?? 12.0) - 2.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: _usedRate,
                  minHeight: 4.0,
                  borderRadius: BorderRadius.circular(2.0),
                ),
                SizedBox(height: 2.0),
                Text("$_usedData/$_totalData"),
              ],
            ),
          ),
          SizedBox(width: 12.0),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4.0),
              color: Theme.of(context).splashColor,
            ),
            child: Text("上次更新：${DateUtil.formatDateTime(widget.profile.typed.lastUpdated)}"),
          ),
        ],
      ),
    );
  }
}
