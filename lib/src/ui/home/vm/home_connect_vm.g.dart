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

String _$homeConnectVMHash() => r'c9fbefdd9655f84035df718e726bb481ad4554cf';

abstract class _$HomeConnectVM extends $AsyncNotifier<IpModel?> {
  FutureOr<IpModel?> build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<AsyncValue<IpModel?>, IpModel?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<IpModel?>, IpModel?>,
              AsyncValue<IpModel?>,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}
