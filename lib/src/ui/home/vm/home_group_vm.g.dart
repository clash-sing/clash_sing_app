// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'home_group_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(HomeGroupVM)
const homeGroupVMProvider = HomeGroupVMProvider._();

final class HomeGroupVMProvider
    extends $NotifierProvider<HomeGroupVM, HomeGroupState> {
  const HomeGroupVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homeGroupVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homeGroupVMHash();

  @$internal
  @override
  HomeGroupVM create() => HomeGroupVM();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(HomeGroupState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<HomeGroupState>(value),
    );
  }
}

String _$homeGroupVMHash() => r'a6ac56d30fca1dda187322997c9660c82a291d83';

abstract class _$HomeGroupVM extends $Notifier<HomeGroupState> {
  HomeGroupState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<HomeGroupState, HomeGroupState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<HomeGroupState, HomeGroupState>,
              HomeGroupState,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
