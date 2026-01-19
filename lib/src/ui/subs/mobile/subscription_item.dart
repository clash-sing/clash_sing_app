import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/vm/profile_detail_vm.dart';
import 'package:clash_sing_app/src/vm/update_subs_vm.dart';
import 'package:clash_sing_app/src/ui/subs/vm/subs_vm.dart';
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:clash_sing_app/src/utils/date_util.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';

class SubscriptionItem extends ConsumerWidget {
  final Profile profile;

  const SubscriptionItem(this.profile, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final UpdateResult? updateResult = ref.watch(
        updateSubsVMProvider.select((state) => state.updateResults[profile.id])
    );
    if (updateResult?.status == UpdateSubsStatus.success) {
      Profile? newProfile = ProfileManager().getProfile(profile.id);
      if (newProfile != null) {
        profile.name = newProfile.name;
        profile.userInfo = newProfile.userInfo;
        profile.typed = newProfile.typed;
        profile.order = newProfile.order;
      }
    } else if (updateResult?.errorMsg != null) {
      Future(() {
        SnackBarUtil.showError(updateResult!.errorMsg!);
        ref.read(updateSubsVMProvider.notifier).removeErrorMsg(profile.id);
      });
    }

    final bool isSelected = ref.watch(profileDetailVMProvider).profile?.id == profile.id;
    return InkWell(
      onTap: isSelected
          ? null
          : () => ref.read(profileDetailVMProvider.notifier).update(profileId: profile.id),
      child: Card(
        color: isSelected ? Theme.of(context).colorScheme.inversePrimary : null,
        margin: EdgeInsets.all(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(profile.typed.type == ProfileType.local ? Icons.folder : Icons.link),
                  Text('  '),
                  Expanded(child: Text(profile.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  _buildSyncButton(context, ref, updateResult),
                  IconButton(
                    onPressed: updateResult?.status == UpdateSubsStatus.loading ? null : () {
                      context.push(AppRouter.editSub.replaceFirst(':id', profile.id.toString()));
                    },
                    icon: Icon(Icons.edit),
                  ),
                  IconButton(
                    onPressed: updateResult?.status == UpdateSubsStatus.loading ? null : () async {
                      bool? confirm = await showDialog<bool>(
                        context: context,
                        builder: (BuildContext context) {
                          return AlertDialog(
                            title: Text(S.of(context).confirmDelete),
                            content: Text(S.of(context).confirmDeleteMsg(profile.name)),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(false),
                                child: Text(S.of(context).cancel),
                              ),
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(true),
                                child: Text(S.of(context).delete),
                              ),
                            ],
                          );
                        },
                      );
                      if (confirm == true) {
                        ref.read(subsVMProvider.notifier).delete(profile.id);
                      }
                    },
                    icon: Icon(Icons.delete),
                  ),
                ],
              ),
              Row(
                children: [
                  Text('${S.of(context).expirationDate}: '),
                  Text(
                    profile.userInfo?.expire != null
                        ? DateUtil.formatDate(
                            profile.userInfo!.expire!,
                            locale: Localizations.localeOf(context),
                          )
                        : '--',
                  ),
                ],
              ),
              _buildDataUsage(context, ref),
              Row(
                children: [
                  Text('${S.of(context).lastUpdatedDate}: '),
                  Text(DateUtil.formatDateTime(profile.typed.lastUpdated)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSyncButton(BuildContext context, WidgetRef ref, UpdateResult? updateResult) {
    if (profile.typed.type == ProfileType.local) {
      return SizedBox.shrink();
    }
    late final Widget icon;
    if (updateResult?.status == UpdateSubsStatus.loading) {
      icon = SizedBox(
        width: IconTheme.of(context).size,
        height: IconTheme.of(context).size,
        child: CircularProgressIndicator(),
      );
    } else if (updateResult?.status == UpdateSubsStatus.error) {
      icon = Icon(Icons.sync_problem);
    } else {
      icon = Icon(Icons.sync);
    }
    return IconButton(onPressed: updateResult?.status == UpdateSubsStatus.loading ? null : () {
      ref.read(updateSubsVMProvider.notifier).updateSubscribe(profile.id);
    }, icon: icon,);
  }

  Widget _buildDataUsage(BuildContext context, WidgetRef ref) {
    final total = profile.userInfo?.total;
    final int? upload = profile.userInfo?.upload;
    final int? download = profile.userInfo?.download;
    int? used;
    if (upload != null || download != null) {
      used = (upload ?? 0) + (download ?? 0);
    }
    return Row(
      children: [
        Text('${S.of(context).dataUsed}/${S.of(context).totalData}: '),
        Text(used == null ? '--' : BytesFormat.format(used)),
        Text('/'),
        Text(total == null ? '--' : BytesFormat.format(total)),
      ],
    );
  }
}
