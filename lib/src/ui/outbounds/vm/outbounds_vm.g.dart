// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'outbounds_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(OutboundsVm)
final outboundsVmProvider = OutboundsVmProvider._();

final class OutboundsVmProvider
    extends $NotifierProvider<OutboundsVm, OutboundsState> {
  OutboundsVmProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'outboundsVmProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$outboundsVmHash();

  @$internal
  @override
  OutboundsVm create() => OutboundsVm();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(OutboundsState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<OutboundsState>(value),
    );
  }
}

String _$outboundsVmHash() => r'2546054c1484c40ff45ff3e087e3b79bd252ad3d';

abstract class _$OutboundsVm extends $Notifier<OutboundsState> {
  OutboundsState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<OutboundsState, OutboundsState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<OutboundsState, OutboundsState>,
              OutboundsState,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}
