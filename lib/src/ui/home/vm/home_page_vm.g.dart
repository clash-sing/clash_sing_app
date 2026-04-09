// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'home_page_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(HomePageVM)
final homePageVMProvider = HomePageVMProvider._();

final class HomePageVMProvider
    extends $NotifierProvider<HomePageVM, HomeState> {
  HomePageVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homePageVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homePageVMHash();

  @$internal
  @override
  HomePageVM create() => HomePageVM();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(HomeState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<HomeState>(value),
    );
  }
}

String _$homePageVMHash() => r'23c3814210d610266b3fd8cd15f622a3c2482aa2';

abstract class _$HomePageVM extends $Notifier<HomeState> {
  HomeState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<HomeState, HomeState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<HomeState, HomeState>,
              HomeState,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}
