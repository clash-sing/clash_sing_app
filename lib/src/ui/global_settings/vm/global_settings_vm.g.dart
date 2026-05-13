// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'global_settings_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(GlobalSettingsVM)
final globalSettingsVMProvider = GlobalSettingsVMProvider._();

final class GlobalSettingsVMProvider
    extends $AsyncNotifierProvider<GlobalSettingsVM, GlobalSettingsState> {
  GlobalSettingsVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'globalSettingsVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$globalSettingsVMHash();

  @$internal
  @override
  GlobalSettingsVM create() => GlobalSettingsVM();
}

String _$globalSettingsVMHash() => r'941d33e22e793cf8a4540f8fd5590802c15e18d1';

abstract class _$GlobalSettingsVM extends $AsyncNotifier<GlobalSettingsState> {
  FutureOr<GlobalSettingsState> build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref =
        this.ref as $Ref<AsyncValue<GlobalSettingsState>, GlobalSettingsState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<GlobalSettingsState>, GlobalSettingsState>,
              AsyncValue<GlobalSettingsState>,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}
