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

String _$globalSettingsVMHash() => r'3af27de0948d1c6a5cb9cee09875c72045a983f4';

abstract class _$GlobalSettingsVM extends $AsyncNotifier<GlobalSettingsState> {
  FutureOr<GlobalSettingsState> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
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
    return element.handleCreate(ref, build);
  }
}
