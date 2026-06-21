// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'split_tunneling_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SplitTunnelingVm)
final splitTunnelingVmProvider = SplitTunnelingVmProvider._();

final class SplitTunnelingVmProvider
    extends $AsyncNotifierProvider<SplitTunnelingVm, SplitTunnelingState> {
  SplitTunnelingVmProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'splitTunnelingVmProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$splitTunnelingVmHash();

  @$internal
  @override
  SplitTunnelingVm create() => SplitTunnelingVm();
}

String _$splitTunnelingVmHash() => r'e003e3886d51fc37c40d469003c53184cf257da2';

abstract class _$SplitTunnelingVm extends $AsyncNotifier<SplitTunnelingState> {
  FutureOr<SplitTunnelingState> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<AsyncValue<SplitTunnelingState>, SplitTunnelingState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<SplitTunnelingState>, SplitTunnelingState>,
              AsyncValue<SplitTunnelingState>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(appIcon)
final appIconProvider = AppIconFamily._();

final class AppIconProvider
    extends
        $FunctionalProvider<
          AsyncValue<Uint8List?>,
          Uint8List?,
          FutureOr<Uint8List?>
        >
    with $FutureModifier<Uint8List?>, $FutureProvider<Uint8List?> {
  AppIconProvider._({
    required AppIconFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'appIconProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$appIconHash();

  @override
  String toString() {
    return r'appIconProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<Uint8List?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<Uint8List?> create(Ref ref) {
    final argument = this.argument as String;
    return appIcon(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is AppIconProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$appIconHash() => r'799ecc6cdffcbb5a9686ff549b2a4193976485d2';

final class AppIconFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<Uint8List?>, String> {
  AppIconFamily._()
    : super(
        retry: null,
        name: r'appIconProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  AppIconProvider call(String packageName) =>
      AppIconProvider._(argument: packageName, from: this);

  @override
  String toString() => r'appIconProvider';
}
