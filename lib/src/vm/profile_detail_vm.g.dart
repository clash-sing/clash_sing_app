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

String _$profileDetailVMHash() => r'5ce0ff336c684056c6dc0833a009e98424fc5939';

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
