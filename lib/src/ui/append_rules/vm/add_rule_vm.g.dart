// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'add_rule_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(AddRuleVm)
final addRuleVmProvider = AddRuleVmProvider._();

final class AddRuleVmProvider
    extends $NotifierProvider<AddRuleVm, AddRuleState> {
  AddRuleVmProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'addRuleVmProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$addRuleVmHash();

  @$internal
  @override
  AddRuleVm create() => AddRuleVm();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AddRuleState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AddRuleState>(value),
    );
  }
}

String _$addRuleVmHash() => r'9fc67415d925358926837824636dd1375372be3e';

abstract class _$AddRuleVm extends $Notifier<AddRuleState> {
  AddRuleState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AddRuleState, AddRuleState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AddRuleState, AddRuleState>,
              AddRuleState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
