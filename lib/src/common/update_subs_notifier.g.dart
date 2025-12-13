// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'update_subs_notifier.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(UpdateSubsNotifier)
const updateSubsProvider = UpdateSubsNotifierProvider._();

final class UpdateSubsNotifierProvider
    extends $NotifierProvider<UpdateSubsNotifier, UpdateSubsSate> {
  const UpdateSubsNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'updateSubsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$updateSubsNotifierHash();

  @$internal
  @override
  UpdateSubsNotifier create() => UpdateSubsNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(UpdateSubsSate value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<UpdateSubsSate>(value),
    );
  }
}

String _$updateSubsNotifierHash() =>
    r'58797dc2f47167af570e5cc9bf41ed2417c89c47';

abstract class _$UpdateSubsNotifier extends $Notifier<UpdateSubsSate> {
  UpdateSubsSate build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<UpdateSubsSate, UpdateSubsSate>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<UpdateSubsSate, UpdateSubsSate>,
              UpdateSubsSate,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
