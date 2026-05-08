// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_item_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SubscriptionItemVM)
final subscriptionItemVMProvider = SubscriptionItemVMFamily._();

final class SubscriptionItemVMProvider
    extends $AsyncNotifierProvider<SubscriptionItemVM, SubscriptionItemState> {
  SubscriptionItemVMProvider._({
    required SubscriptionItemVMFamily super.from,
    required int super.argument,
  }) : super(
         retry: null,
         name: r'subscriptionItemVMProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$subscriptionItemVMHash();

  @override
  String toString() {
    return r'subscriptionItemVMProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  SubscriptionItemVM create() => SubscriptionItemVM();

  @override
  bool operator ==(Object other) {
    return other is SubscriptionItemVMProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$subscriptionItemVMHash() =>
    r'ba42889c08b8f403cbd314f735608a248c669c05';

final class SubscriptionItemVMFamily extends $Family
    with
        $ClassFamilyOverride<
          SubscriptionItemVM,
          AsyncValue<SubscriptionItemState>,
          SubscriptionItemState,
          FutureOr<SubscriptionItemState>,
          int
        > {
  SubscriptionItemVMFamily._()
    : super(
        retry: null,
        name: r'subscriptionItemVMProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  SubscriptionItemVMProvider call(int profileId) =>
      SubscriptionItemVMProvider._(argument: profileId, from: this);

  @override
  String toString() => r'subscriptionItemVMProvider';
}

abstract class _$SubscriptionItemVM
    extends $AsyncNotifier<SubscriptionItemState> {
  late final _$args = ref.$arg as int;
  int get profileId => _$args;

  FutureOr<SubscriptionItemState> build(int profileId);
  @$mustCallSuper
  @override
  void runBuild() {
    final ref =
        this.ref
            as $Ref<AsyncValue<SubscriptionItemState>, SubscriptionItemState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<SubscriptionItemState>,
                SubscriptionItemState
              >,
              AsyncValue<SubscriptionItemState>,
              Object?,
              Object?
            >;
    element.handleCreate(ref, () => build(_$args));
  }
}
