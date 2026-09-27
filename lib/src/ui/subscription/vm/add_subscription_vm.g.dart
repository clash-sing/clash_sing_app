// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'add_subscription_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(AddSubscriptionVM)
final addSubscriptionVMProvider = AddSubscriptionVMProvider._();

final class AddSubscriptionVMProvider
    extends $NotifierProvider<AddSubscriptionVM, AddSubscriptionState> {
  AddSubscriptionVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'addSubscriptionVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$addSubscriptionVMHash();

  @$internal
  @override
  AddSubscriptionVM create() => AddSubscriptionVM();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AddSubscriptionState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AddSubscriptionState>(value),
    );
  }
}

String _$addSubscriptionVMHash() => r'930a6dd4183b583dee975734886fd293be5825e5';

abstract class _$AddSubscriptionVM extends $Notifier<AddSubscriptionState> {
  AddSubscriptionState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AddSubscriptionState, AddSubscriptionState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AddSubscriptionState, AddSubscriptionState>,
              AddSubscriptionState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
