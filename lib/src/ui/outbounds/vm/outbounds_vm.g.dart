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
    extends $NotifierProvider<OutboundsVm, GroupState> {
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
  Override overrideWithValue(GroupState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GroupState>(value),
    );
  }
}

String _$outboundsVmHash() => r'b5e7662fedec897187eea5a046d00ea9d7788124';

abstract class _$OutboundsVm extends $Notifier<GroupState> {
  GroupState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<GroupState, GroupState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<GroupState, GroupState>,
              GroupState,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}
