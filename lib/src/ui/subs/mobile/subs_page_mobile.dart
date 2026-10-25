import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/svg.dart';
import 'package:go_router/go_router.dart';

import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';

class SubsPageMobile extends ConsumerStatefulWidget {
  const SubsPageMobile({super.key});

  @override
  ConsumerState<SubsPageMobile> createState() => _SubsPageMobileState();
}

class _SubsPageMobileState extends ConsumerState<SubsPageMobile> {
  late SubsState state;
  @override
  Widget build(BuildContext context) {
    state = context.watch<SubsCubit>().state;
    return Scaffold(
      appBar: _buildAppBar(context),
      // body: SingleChildScrollView(
      //   child: Container(padding: const EdgeInsets.all(12.0), child: _buildSubs()),
      // ),
      body: Container(
        padding: const EdgeInsets.all(12.0),
        child: ListView.separated(
          itemBuilder: (context, index) => SubscriptionItem(
            profileId: state.profileIds[index],
            onTap: () => context.read<SubsCubit>().select(state.profileIds[index]),
          ),
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemCount: state.profileIds.length,
        ),
      ),
    );
  }

  AppBar _buildAppBar(BuildContext context) {
    return AppBar(
      title: Text(S.of(context).subscriptionManagement),
      actions: [
        IconButton(
          icon: SvgPicture.asset(
            'assets/icons/synchronization.svg',
            width: 24,
            colorFilter: ColorFilter.mode(Theme.of(context).iconTheme.color!, BlendMode.srcIn),
          ),
          onPressed: state.profileIds.isEmpty
              ? null
              : () {
                  context.read<SubsCubit>().syncAll();
                },
        ),
        IconButton(
          icon: Icon(Icons.add, fontWeight: FontWeight.bold),
          onPressed: () {
            context.push(AppRouter.editSub);
          },
        ),
      ],
    );
  }
}
