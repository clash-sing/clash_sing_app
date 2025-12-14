// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'current_profile_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(_profileDetail)
const _profileDetailProvider = _ProfileDetailProvider._();

final class _ProfileDetailProvider
    extends
        $FunctionalProvider<
          AsyncValue<_ProfileDetail>,
          _ProfileDetail,
          FutureOr<_ProfileDetail>
        >
    with $FutureModifier<_ProfileDetail>, $FutureProvider<_ProfileDetail> {
  const _ProfileDetailProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'_profileDetailProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$_profileDetailHash();

  @$internal
  @override
  $FutureProviderElement<_ProfileDetail> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<_ProfileDetail> create(Ref ref) {
    return _profileDetail(ref);
  }
}

String _$_profileDetailHash() => r'a37d3eb8675ef29877ff55ddb1c999cc8a06b221';

@ProviderFor(CurrentProfileVM)
const currentProfileVMProvider = CurrentProfileVMProvider._();

final class CurrentProfileVMProvider
    extends $AsyncNotifierProvider<CurrentProfileVM, CurrentProfileState> {
  const CurrentProfileVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentProfileVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentProfileVMHash();

  @$internal
  @override
  CurrentProfileVM create() => CurrentProfileVM();
}

String _$currentProfileVMHash() => r'ef00c8c214b31a3f44662fa66503dc0939434848';

abstract class _$CurrentProfileVM extends $AsyncNotifier<CurrentProfileState> {
  FutureOr<CurrentProfileState> build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref =
        this.ref as $Ref<AsyncValue<CurrentProfileState>, CurrentProfileState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<CurrentProfileState>, CurrentProfileState>,
              AsyncValue<CurrentProfileState>,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
