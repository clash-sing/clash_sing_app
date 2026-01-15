import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:clash_sing_app/src/utils/date_util.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/vm/profile_detail_vm.dart';
import 'package:clash_sing_app/src/vm/update_subs_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class CurrentProfile extends ConsumerWidget {
  const CurrentProfile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileState = ref.watch(profileDetailVMProvider);
    if (profileState.profile == null) {
      return const SizedBox.shrink();
    }

    final UpdateResult? updateResult = ref.watch(
        updateSubsVMProvider.select((state) => state.updateResults[profileState.profile!.id])
    );
    if (updateResult?.status == UpdateSubsStatus.success) {
      Profile? newProfile = ProfileManager().getProfile(profileState.profile!.id);
      if (newProfile != null) {
        profileState.profile!.name = newProfile.name;
        profileState.profile!.userInfo = newProfile.userInfo;
        profileState.profile!.typed = newProfile.typed;
        profileState.profile!.order = newProfile.order;
      }
    } else if (updateResult?.errorMsg != null) {
      Future(() {
        SnackBarUtil.showError(updateResult!.errorMsg!);
        ref.read(updateSubsVMProvider.notifier).removeErrorMsg(profileState.profile!.id);
      });
    }

    return Card(
        margin: EdgeInsets.all(4),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(profileState.profile!.typed.type == ProfileType.local ? Icons.folder : Icons.link),
                  Text('  '),
                  Expanded(child: Text(profileState.profile!.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  _buildSyncButton(context, ref, profileState.profile!, updateResult?.status),
                ],
              ),
              Row(
                children: [
                  Text('${S.of(context).expirationDate}: '),
                  Text(
                    profileState.profile!.userInfo?.expire != null
                        ? DateUtil.formatDate(
                      profileState.profile!.userInfo!.expire!,
                      locale: Localizations.localeOf(context),
                    )
                        : '--',
                  ),
                ],
              ),
              _buildDataUsage(context, ref, profileState.profile!),
              Row(
                children: [
                  Text('${S.of(context).lastUpdatedDate}: '),
                  Text(DateUtil.formatDateTime(profileState.profile!.typed.lastUpdated)),
                ],
              ),
            ],
          ),
        ),
    );
  }
  Widget _buildSyncButton(BuildContext context, WidgetRef ref, Profile profile, UpdateSubsStatus? status) {
    if (profile.typed.type == ProfileType.local) {
      return SizedBox.shrink();
    }
    late final Widget icon;
    if (status == UpdateSubsStatus.loading) {
      icon = SizedBox(
        width: IconTheme.of(context).size,
        height: IconTheme.of(context).size,
        child: CircularProgressIndicator(),
      );
    } else if (status == UpdateSubsStatus.error) {
      icon = Icon(Icons.sync_problem);
    } else {
      icon = Icon(Icons.sync);
    }
    return IconButton(onPressed: status == UpdateSubsStatus.loading ? null : () {
      ref.read(updateSubsVMProvider.notifier).updateSubscribe(profile.id);
    }, icon: icon,);
  }

  Widget _buildDataUsage(BuildContext context, WidgetRef ref, Profile profile) {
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

