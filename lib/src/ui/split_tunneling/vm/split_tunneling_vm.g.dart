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

String _$splitTunnelingVmHash() => r'898f67356572ec6244d049f89b2e68f265019b60';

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
