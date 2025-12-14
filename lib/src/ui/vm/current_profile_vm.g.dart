// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'current_profile_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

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

String _$currentProfileVMHash() => r'ef54d5c6227a61761d57638b626f95cd41ff2ef8';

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
