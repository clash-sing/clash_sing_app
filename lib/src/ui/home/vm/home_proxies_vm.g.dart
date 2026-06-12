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

String _$homeProxiesVMHash() => r'bb233b6d5d3c0aa9750c560909211fdf37eb6f66';

abstract class _$HomeProxiesVM extends $Notifier<HomeProxiesState> {
  HomeProxiesState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<HomeProxiesState, HomeProxiesState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<HomeProxiesState, HomeProxiesState>,
              HomeProxiesState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
