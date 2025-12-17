// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'group_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(GroupVM)
const groupVMProvider = GroupVMProvider._();

final class GroupVMProvider extends $NotifierProvider<GroupVM, GroupState> {
  const GroupVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'groupVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$groupVMHash();

  @$internal
  @override
  GroupVM create() => GroupVM();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GroupState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GroupState>(value),
    );
  }
}

String _$groupVMHash() => r'994adfe8a467fe1b4a7c7053c8a21181a6e604ee';

abstract class _$GroupVM extends $Notifier<GroupState> {
  GroupState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<GroupState, GroupState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<GroupState, GroupState>,
              GroupState,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
