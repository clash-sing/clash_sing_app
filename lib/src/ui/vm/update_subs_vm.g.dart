// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'update_subs_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(UpdateSubsVM)
const updateSubsVMProvider = UpdateSubsVMProvider._();

final class UpdateSubsVMProvider
    extends $NotifierProvider<UpdateSubsVM, UpdateSubsSate> {
  const UpdateSubsVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'updateSubsVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$updateSubsVMHash();

  @$internal
  @override
  UpdateSubsVM create() => UpdateSubsVM();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(UpdateSubsSate value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<UpdateSubsSate>(value),
    );
  }
}

String _$updateSubsVMHash() => r'530c1694c584e53e42c2a6de3d7e2dd10445f432';

abstract class _$UpdateSubsVM extends $Notifier<UpdateSubsSate> {
  UpdateSubsSate build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<UpdateSubsSate, UpdateSubsSate>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<UpdateSubsSate, UpdateSubsSate>,
              UpdateSubsSate,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
