// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'proxies_page_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(ProxiesPageViewModel)
final proxiesPageViewModelProvider = ProxiesPageViewModelProvider._();

final class ProxiesPageViewModelProvider
    extends $NotifierProvider<ProxiesPageViewModel, ProxiesPageState> {
  ProxiesPageViewModelProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'proxiesPageViewModelProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$proxiesPageViewModelHash();

  @$internal
  @override
  ProxiesPageViewModel create() => ProxiesPageViewModel();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ProxiesPageState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ProxiesPageState>(value),
    );
  }
}

String _$proxiesPageViewModelHash() =>
    r'87f7079c8f327251914dee730fe11fe257ed20b7';

abstract class _$ProxiesPageViewModel extends $Notifier<ProxiesPageState> {
  ProxiesPageState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ProxiesPageState, ProxiesPageState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ProxiesPageState, ProxiesPageState>,
              ProxiesPageState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
