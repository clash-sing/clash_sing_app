// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'home_proxies_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(HomeProxiesVM)
final homeProxiesVMProvider = HomeProxiesVMProvider._();

final class HomeProxiesVMProvider
    extends $NotifierProvider<HomeProxiesVM, HomeProxiesState> {
  HomeProxiesVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homeProxiesVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homeProxiesVMHash();

  @$internal
  @override
  HomeProxiesVM create() => HomeProxiesVM();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(HomeProxiesState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<HomeProxiesState>(value),
    );
  }
}

String _$homeProxiesVMHash() => r'c686123ead8deca7747bf8548ad4a1cbe6f98ad0';

abstract class _$HomeProxiesVM extends $Notifier<HomeProxiesState> {
  HomeProxiesState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<HomeProxiesState, HomeProxiesState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<HomeProxiesState, HomeProxiesState>,
              HomeProxiesState,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}
