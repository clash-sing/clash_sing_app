// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'split_tunneling_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SplitTunnelingVm)
final splitTunnelingVmProvider = SplitTunnelingVmProvider._();

final class SplitTunnelingVmProvider
    extends $AsyncNotifierProvider<SplitTunnelingVm, SplitTunnelingState> {
  SplitTunnelingVmProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'splitTunnelingVmProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$splitTunnelingVmHash();

  @$internal
  @override
  SplitTunnelingVm create() => SplitTunnelingVm();
}

String _$splitTunnelingVmHash() => r'2a59c26de6d105f9a37a7d1303a40b2573245782';

abstract class _$SplitTunnelingVm extends $AsyncNotifier<SplitTunnelingState> {
  FutureOr<SplitTunnelingState> build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref =
        this.ref as $Ref<AsyncValue<SplitTunnelingState>, SplitTunnelingState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<SplitTunnelingState>, SplitTunnelingState>,
              AsyncValue<SplitTunnelingState>,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}
