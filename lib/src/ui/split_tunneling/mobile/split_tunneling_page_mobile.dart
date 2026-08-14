import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/vm/app_package_model.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/vm/split_tunneling_vm.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SplitTunnelingPageMobile extends ConsumerStatefulWidget {
  const SplitTunnelingPageMobile({super.key});

  @override
  ConsumerState<SplitTunnelingPageMobile> createState() => _AccessControlPageMobileState();
}

class _AccessControlPageMobileState extends ConsumerState<SplitTunnelingPageMobile> {
  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(splitTunnelingVmProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).splitTunneling),
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: () {
              ref.read(splitTunnelingVmProvider.notifier).save();
            },
          ),
        ],
        bottom: asyncState.when(
          loading: () => null,
          error: (error, stack) => null,
          data: (state) => state.mode == SplitTunnelingMode.off
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(32),
                  child: Expanded(
                    child: Align(
                      alignment: Alignment.center,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Row(
                          children: [
                            Text(
                              state.mode == SplitTunnelingMode.whitelist
                                  ? S.of(context).whitelistDesc
                                  : S.of(context).blacklistDesc,
                            ),
                            Expanded(child: Container()),
                            Text(
                              '${S.of(context).selected} ${state.selectedPackages.length}',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
      body: asyncState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text(error.toString())),
        data: (state) => Column(
          children: [
            _buildModeSelector(state),
            if (state.mode != SplitTunnelingMode.off) Expanded(child: _buildAppList(state)),
            if (state.mode == SplitTunnelingMode.off)
              const Expanded(
                child: Center(
                  child: Icon(Icons.do_not_disturb_on_outlined, size: 64, color: Colors.grey),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeSelector(SplitTunnelingState state) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
      child: Row(
        children: [
          Expanded(
            child: SegmentedButton<SplitTunnelingMode>(
              segments: [
                ButtonSegment(value: SplitTunnelingMode.off, label: Text(S.of(context).off)),
                ButtonSegment(
                  value: SplitTunnelingMode.whitelist,
                  label: Text(S.of(context).whitelist),
                ),
                ButtonSegment(
                  value: SplitTunnelingMode.blacklist,
                  label: Text(S.of(context).blacklist),
                ),
              ],
              selected: {state.mode},
              onSelectionChanged: (Set<SplitTunnelingMode> newSelection) {
                ref.read(splitTunnelingVmProvider.notifier).updateMode(newSelection.first);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppList(SplitTunnelingState state) {
    return ListView.builder(
      itemExtent: 72,
      itemCount: state.appList.length,
      itemBuilder: (context, index) {
        final appPackage = state.appList[index];
        final isSelected = state.selectedPackages.contains(appPackage.packageName);
        return _AppItem(
          appPackage: appPackage,
          isSelected: isSelected,
          onChanged: (value) {
            ref.read(splitTunnelingVmProvider.notifier).toggleApp(appPackage.packageName);
          },
        );
      },
    );
  }
}

class _AppItem extends StatelessWidget {
  const _AppItem({required this.appPackage, required this.isSelected, required this.onChanged});

  final AppPackageModel appPackage;
  final bool isSelected;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: RepaintBoundary(child: _AppIcon(packageName: appPackage.packageName)),
      title: Text(appPackage.appName, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(appPackage.packageName, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Checkbox(value: isSelected, onChanged: onChanged),
      onTap: () => onChanged(!isSelected),
    );
  }
}

class _AppIcon extends ConsumerWidget {
  const _AppIcon({required this.packageName});

  final String packageName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final iconAsync = ref.watch(appIconProvider(packageName));

    return iconAsync.when(
      data: (icon) => icon != null
          ? Image.memory(
              icon,
              width: 40,
              height: 40,
              cacheWidth: 80,
              cacheHeight: 80,
              filterQuality: FilterQuality.low,
              gaplessPlayback: true,
            )
          : const Icon(Icons.android, size: 40),
      loading: () => const SizedBox(width: 40, height: 40),
      error: (_, _) => const Icon(Icons.error, size: 40),
    );
  }
}
