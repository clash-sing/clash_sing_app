// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subs_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SubsVM)
final subsVMProvider = SubsVMProvider._();

final class SubsVMProvider extends $NotifierProvider<SubsVM, SubsState> {
  SubsVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'subsVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$subsVMHash();

  @$internal
  @override
  SubsVM create() => SubsVM();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SubsState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SubsState>(value),
    );
  }
}

String _$subsVMHash() => r'40d5fce2e79b08878d1c9fb2c43188920ba57058';

abstract class _$SubsVM extends $Notifier<SubsState> {
  SubsState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SubsState, SubsState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SubsState, SubsState>,
              SubsState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
