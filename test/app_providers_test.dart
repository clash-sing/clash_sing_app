import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/noop_flutter_sing_box.dart';

void main() {
  tearDown(sl.reset);

  // 电视端的主页不用 GroupCubit。它要等到有页面取用才创建的话，连上后的那次测速就不会发生。
  testWidgets('App 一启动就有 GroupCubit，不等页面取用', (tester) async {
    sl.registerLazySingleton<VpnBloc>(() => VpnBloc(singBox: NoopFlutterSingBox()));
    sl.registerLazySingleton<ProfileCubit>(() => ProfileCubit(vpnBloc: sl<VpnBloc>(), initialProfileId: 0));
    sl.registerLazySingleton<SubscriptionItemCubit>(() => SubscriptionItemCubit());
    sl.registerLazySingleton<GroupCubit>(() => GroupCubit());

    await tester.pumpWidget(appProviders(child: const SizedBox()));

    expect(sl.checkLazySingletonInstanceExists<GroupCubit>(), isTrue);
    expect(tester.element(find.byType(SizedBox)).read<GroupCubit>(), same(sl<GroupCubit>()));
  });
}
