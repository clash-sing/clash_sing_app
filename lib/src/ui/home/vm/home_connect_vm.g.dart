// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'home_connect_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(HomeConnectVM)
final homeConnectVMProvider = HomeConnectVMProvider._();

final class HomeConnectVMProvider
    extends $AsyncNotifierProvider<HomeConnectVM, IpModel?> {
  HomeConnectVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homeConnectVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homeConnectVMHash();

  @$internal
  @override
  HomeConnectVM create() => HomeConnectVM();
}

String _$homeConnectVMHash() => r'1ce0f79b45f0afecffd5a5800e2fea63d30dbc54';

abstract class _$HomeConnectVM extends $AsyncNotifier<IpModel?> {
  FutureOr<IpModel?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<IpModel?>, IpModel?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<IpModel?>, IpModel?>,
              AsyncValue<IpModel?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
