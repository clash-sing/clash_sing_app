import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/ui/subs/vm/subs_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';

class HomePageMobile extends ConsumerStatefulWidget {
  const HomePageMobile({super.key});

  @override
  ConsumerState<HomePageMobile> createState() => _HomePageMobileState();
}

class _HomePageMobileState extends ConsumerState<HomePageMobile> {
  @override
  Widget build(BuildContext context) {
    ref.watch(subsVMProvider);
    return Scaffold(
      floatingActionButton: _buildActionButton(),
      body: SafeArea(
        child: Column(
          children: [
            OutlinedButton(
              onPressed: () {
                context.push(AppRouter.addSub);
              },
              child: Text(AppRouter.addSub),
            ),
            OutlinedButton(
              onPressed: () {
                context.go(AppRouter.subs);
              },
              child: Text(AppRouter.subs),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton() {
    final asyncProxyState = ref.watch(proxyStateStreamProvider);
    return FloatingActionButton(
      onPressed: () {
        asyncProxyState.when(
          data: (proxyState) async {
            if (proxyState == ProxyState.started) {
              await ref.read(flutterSingBoxProvider).stopVpn();
            } else if (proxyState == ProxyState.stopped) {
              if (ProfileManager().getProfiles().isEmpty) {
                context.push(AppRouter.addSub);
              } else if (ProfileManager().getSelectedProfile() == null) {
                context.push(AppRouter.subs);
              } else {
                await ref.read(flutterSingBoxProvider).startVpn();
              }
            }
          },
          error: (error, stackTrace) {},
          loading: () {},
        );
      },
      child: asyncProxyState.when(
        data: (proxyState) {
          if (proxyState == ProxyState.started) {
            return const Icon(Icons.stop);
          } else if (proxyState == ProxyState.stopped) {
            if (ProfileManager().getProfiles().isEmpty) {
              return const Icon(Icons.add);
            } else if (ProfileManager().getSelectedProfile() == null) {
                return const Icon(Icons.subscriptions_outlined);
            } else {
              return const Icon(Icons.play_arrow);
            }
          } else {
            return const CircularProgressIndicator();
          }
        },
        error: (error, stackTrace) {
          return const Icon(Icons.error);
        },
        loading: () {
          return const CircularProgressIndicator();
        },
      ),
    );
  }
}
