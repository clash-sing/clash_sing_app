// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subs_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SubsVM)
const subsVMProvider = SubsVMProvider._();

final class SubsVMProvider extends $NotifierProvider<SubsVM, SubsState> {
  const SubsVMProvider._()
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

String _$subsVMHash() => r'ce2df11be287f7d1961037a6850f7a9bbb1a2897';

abstract class _$SubsVM extends $Notifier<SubsState> {
  SubsState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<SubsState, SubsState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SubsState, SubsState>,
              SubsState,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
