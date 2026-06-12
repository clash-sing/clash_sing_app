// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'append_rules_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(AppendRulesVm)
final appendRulesVmProvider = AppendRulesVmProvider._();

final class AppendRulesVmProvider
    extends $NotifierProvider<AppendRulesVm, AppendRulesState> {
  AppendRulesVmProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appendRulesVmProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appendRulesVmHash();

  @$internal
  @override
  AppendRulesVm create() => AppendRulesVm();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppendRulesState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppendRulesState>(value),
    );
  }
}

String _$appendRulesVmHash() => r'f669dc7a26b608d5da6b84256bb9da29cbec2850';

abstract class _$AppendRulesVm extends $Notifier<AppendRulesState> {
  AppendRulesState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AppendRulesState, AppendRulesState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AppendRulesState, AppendRulesState>,
              AppendRulesState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
