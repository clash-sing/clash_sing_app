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

String _$homeGroupVMHash() => r'bff2ea01f9602d4bf3c0990c28e38b916f512f3b';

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
