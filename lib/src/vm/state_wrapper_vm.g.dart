// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'state_wrapper_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(StateWrapperVM)
final stateWrapperVMProvider = StateWrapperVMProvider._();

final class StateWrapperVMProvider
    extends $NotifierProvider<StateWrapperVM, StateWrapper> {
  StateWrapperVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'stateWrapperVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$stateWrapperVMHash();

  @$internal
  @override
  StateWrapperVM create() => StateWrapperVM();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StateWrapper value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StateWrapper>(value),
    );
  }
}

String _$stateWrapperVMHash() => r'68a2069a5b76b55ff6d4d6f89409e113296faaf1';

abstract class _$StateWrapperVM extends $Notifier<StateWrapper> {
  StateWrapper build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<StateWrapper, StateWrapper>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<StateWrapper, StateWrapper>,
              StateWrapper,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
