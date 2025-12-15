// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'group_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(GroupVM)
const groupVMProvider = GroupVMProvider._();

final class GroupVMProvider
    extends $AsyncNotifierProvider<GroupVM, GroupState> {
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
}

String _$groupVMHash() => r'c36b4c3e3eb637ca0685c1ae4053dbaf8fc14ccd';

abstract class _$GroupVM extends $AsyncNotifier<GroupState> {
  FutureOr<GroupState> build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<AsyncValue<GroupState>, GroupState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<GroupState>, GroupState>,
              AsyncValue<GroupState>,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
