// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'group_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(GroupVM)
final groupVMProvider = GroupVMProvider._();

final class GroupVMProvider extends $NotifierProvider<GroupVM, GroupState> {
  GroupVMProvider._()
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

String _$groupVMHash() => r'59fa30ee16584583d785d55f54bf25f89ca10632';

abstract class _$GroupVM extends $Notifier<GroupState> {
  GroupState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<GroupState, GroupState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<GroupState, GroupState>,
              GroupState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
