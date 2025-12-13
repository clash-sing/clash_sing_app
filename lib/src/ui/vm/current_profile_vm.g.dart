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
    extends $NotifierProvider<CurrentProfileVM, CurrentProfileState> {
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

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CurrentProfileState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CurrentProfileState>(value),
    );
  }
}

String _$currentProfileVMHash() => r'1b7850037a26bb363e68600816910b2650304065';

abstract class _$CurrentProfileVM extends $Notifier<CurrentProfileState> {
  CurrentProfileState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<CurrentProfileState, CurrentProfileState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<CurrentProfileState, CurrentProfileState>,
              CurrentProfileState,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
