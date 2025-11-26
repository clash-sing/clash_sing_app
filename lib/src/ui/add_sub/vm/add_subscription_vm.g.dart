// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'add_subscription_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(AddSubscriptionVM)
const addSubscriptionVMProvider = AddSubscriptionVMProvider._();

final class AddSubscriptionVMProvider
    extends $NotifierProvider<AddSubscriptionVM, AddSubscriptionState> {
  const AddSubscriptionVMProvider._()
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

String _$addSubscriptionVMHash() => r'b8e69958a3bc2e73001be6af8ab817159db87ebc';

abstract class _$AddSubscriptionVM extends $Notifier<AddSubscriptionState> {
  AddSubscriptionState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<AddSubscriptionState, AddSubscriptionState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AddSubscriptionState, AddSubscriptionState>,
              AddSubscriptionState,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
