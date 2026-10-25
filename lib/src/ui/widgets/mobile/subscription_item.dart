import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/subs/vm/subs_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/circle_button.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item_vm.dart';
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:clash_sing_app/src/utils/date_util.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

class SubscriptionItem extends ConsumerStatefulWidget {
  const SubscriptionItem({this.isHomePage = false, this.onTap, required this.profileId, super.key});
  final bool isHomePage;
  final int profileId;
  final VoidCallback? onTap;

  @override
  ConsumerState<SubscriptionItem> createState() => _SubscriptionItemState();
}

class _SubscriptionItemState extends ConsumerState<SubscriptionItem> {
  late SubscriptionItemState itemState;

  @override
  Widget build(BuildContext context) {
    final selectedProfileId = context.select<ProfileCubit, int>(
      (cubit) => cubit.state.profileId,
    );
    return ref
        .watch(subscriptionItemVMProvider(widget.profileId))
        .when(
          data: (data) {
            itemState = data;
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
          },
          error: (e, st) {
            return const SizedBox.shrink();
          },
          loading: () {
            return const SizedBox.shrink();
          },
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
              Text(itemState.profile.name, style: TextStyle(fontWeight: FontWeight.bold)),
              Row(
                mainAxisSize: MainAxisSize.max,
                children: [
                  if (itemState.profile.typed.webPageUrl != null) ...[
                    Flexible(
                      child: GestureDetector(
                        onTap: () {
                          launchUrl(Uri.parse(itemState.profile.typed.webPageUrl!));
                        },
                        child: Text(
                          itemState.profile.typed.webPageUrl!,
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
        if (itemState.syncStatus == SyncStatus.loading)
          const CupertinoActivityIndicator(radius: 14)
        else
          CircleButton(
            icon: itemState.syncStatus == SyncStatus.error ? Icons.sync_problem : Icons.sync,
            onPressed: () {
              ref.read(subscriptionItemVMProvider(widget.profileId).notifier).syncSubscription();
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
                  content: Text(S.of(context).confirmDeleteMsg(itemState.profile.name)),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(S.of(context).cancel),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        ref.read(subsVMProvider.notifier).delete(widget.profileId);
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
                itemState.profile.outboundsCount?.toString() ?? '--',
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
                itemState.profile.userInfo?.expire != null
                    ? DateUtil.formatDate(
                        itemState.profile.userInfo!.expire!,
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
              '${S.of(context).lastUpdated}：${DateUtil.formatDateTime(itemState.profile.typed.lastUpdated)}',
            ),
          ),
        ],
      ),
    );
  }
}
