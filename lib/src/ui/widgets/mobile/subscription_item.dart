import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/widgets/circle_button.dart';
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:clash_sing_app/src/utils/date_util.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

class SubscriptionItem extends StatefulWidget {
  const SubscriptionItem({this.isHomePage = false, this.onTap, required this.profileId, super.key});
  final bool isHomePage;
  final int profileId;
  final VoidCallback? onTap;

  @override
  State<SubscriptionItem> createState() => _SubscriptionItemState();
}

class _SubscriptionItemState extends State<SubscriptionItem> {
  late SubscriptionItemEntry itemState;

  @override
  Widget build(BuildContext context) {
    final selectedProfileId = context.select<ProfileCubit, int>(
      (cubit) => cubit.state.profileId,
    );
    final entry = context.select<SubscriptionItemCubit, SubscriptionItemEntry?>(
      (cubit) => cubit.state.items[widget.profileId],
    );
    if (entry == null || entry.isLoading || entry.profile == null) {
      // 未加载 / 加载中 / 错误：触发懒加载并渲染占位（与原 AsyncValue 分支一致）
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.read<SubscriptionItemCubit>().ensureLoaded(widget.profileId);
        }
      });
      return const SizedBox.shrink();
    }
    itemState = entry;
    return Card(
      color: selectedProfileId == widget.profileId
          ? Theme.of(context).colorScheme.surfaceContainerHighest
          : null, // ⭐ 关键：让 Card 背景颜色与 Card 一致
      clipBehavior: Clip.antiAlias, // ⭐ 关键：让波纹不超出 Card 圆角边界
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: widget.onTap,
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
              Text(itemState.profile!.name, style: TextStyle(fontWeight: FontWeight.bold)),
              // 订阅主页链接（响应头 profile-web-page-url，随抓取更新列）：
              // 有值才渲染，点按经 url_launcher 打开（恢复旧交互形态）
              if (itemState.profile!.webPageUrl != null) ...[
                Row(
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          launchUrl(
                            Uri.parse(itemState.profile!.webPageUrl!),
                          );
                        },
                        child: Text(
                          itemState.profile!.webPageUrl!,
                          key: const ValueKey('profile_web_page_url'),
                          style: TextStyle(
                            color: Colors.blue,
                            fontSize:
                                Theme.of(context).textTheme.bodyMedium?.fontSize,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 8.0),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (itemState.syncStatus == SyncStatus.loading)
          const CupertinoActivityIndicator(radius: 14)
        else
          CircleButton(
            icon: itemState.syncStatus == SyncStatus.error ? Icons.sync_problem : Icons.sync,
            onPressed: () {
              context.read<SubscriptionItemCubit>().sync(widget.profileId);
            },
          ),
        SizedBox(width: 12.0),
        CircleButton(
          icon: Icons.edit_outlined,
          onPressed: () {
            context.push(AppRouter.editSub.replaceFirst(':id', widget.profileId.toString()));
          },
        ),
        if (!widget.isHomePage) ...[
          SizedBox(width: 12.0),
          CircleButton(
            icon: Icons.delete,
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(S.of(context).confirmDelete),
                  content: Text(S.of(context).confirmDeleteMsg(itemState.profile!.name)),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(S.of(context).cancel),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        context.read<SubsCubit>().delete(widget.profileId);
                      },
                      child: Text(S.of(context).delete),
                    ),
                  ],
                ),
              );
            },
          ),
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
                itemState.profile!.outboundsCount?.toString() ?? '--',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(S.of(context).proxyCount),
            ],
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DefaultTextStyle.merge(
                style: TextStyle(fontWeight: FontWeight.bold),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      itemState.usedData == null ? '--' : BytesFormat.format(itemState.usedData!),
                    ),
                    Text('/'),
                    Text(
                      itemState.totalData == null ? '--' : BytesFormat.format(itemState.totalData!),
                    ),
                  ],
                ),
              ),
              Text("${S.of(context).used}/${S.of(context).total}"),
            ],
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                itemState.profile!.expireAt != null
                    ? DateUtil.formatDate(
                        itemState.profile!.expireAt!,
                        format: DateUtil.yyyyMMdd,
                      )
                    : '--',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(S.of(context).expiryTime),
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
                  value: itemState.usedRate,
                  minHeight: 4.0,
                  borderRadius: BorderRadius.circular(2.0),
                ),
                SizedBox(height: 2.0),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      itemState.usedData == null ? '--' : BytesFormat.format(itemState.usedData!),
                    ),
                    Text(' / '),
                    Text(
                      itemState.totalData == null ? '--' : BytesFormat.format(itemState.totalData!),
                    ),
                  ],
                ),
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
            child: Text(
              // lastUpdated 迁移为 DateTime?（旧模型为非空 epoch 毫秒），
              // 空值兜底 '--'；DateTime 扩展直接格式化
              '${S.of(context).lastUpdated}：${itemState.profile!.lastUpdated?.formatDateTime() ?? '--'}',
            ),
          ),
        ],
      ),
    );
  }
}
