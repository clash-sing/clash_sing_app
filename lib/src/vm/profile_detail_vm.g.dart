// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'profile_detail_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(ProfileDetailVM)
final profileDetailVMProvider = ProfileDetailVMProvider._();

final class ProfileDetailVMProvider
    extends $NotifierProvider<ProfileDetailVM, ProfileDetailState> {
  ProfileDetailVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'profileDetailVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$profileDetailVMHash();

  @$internal
  @override
  ProfileDetailVM create() => ProfileDetailVM();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ProfileDetailState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ProfileDetailState>(value),
    );
  }
}

String _$profileDetailVMHash() => r'6a1c9d281b5cb06ec46429b5b26f1deec78c87f7';

abstract class _$ProfileDetailVM extends $Notifier<ProfileDetailState> {
  ProfileDetailState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<ProfileDetailState, ProfileDetailState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ProfileDetailState, ProfileDetailState>,
              ProfileDetailState,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}
