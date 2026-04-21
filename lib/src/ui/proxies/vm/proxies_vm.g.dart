// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'proxies_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(ProxiesViewModel)
final proxiesViewModelProvider = ProxiesViewModelProvider._();

final class ProxiesViewModelProvider
    extends $NotifierProvider<ProxiesViewModel, ProxiesState> {
  ProxiesViewModelProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'proxiesViewModelProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$proxiesViewModelHash();

  @$internal
  @override
  ProxiesViewModel create() => ProxiesViewModel();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ProxiesState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ProxiesState>(value),
    );
  }
}

String _$proxiesViewModelHash() => r'bd76b5a83749c08e472b40bf43b55349a263f2ef';

abstract class _$ProxiesViewModel extends $Notifier<ProxiesState> {
  ProxiesState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<ProxiesState, ProxiesState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ProxiesState, ProxiesState>,
              ProxiesState,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}
