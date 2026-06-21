// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'log_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(LogVM)
final logVMProvider = LogVMProvider._();

final class LogVMProvider extends $NotifierProvider<LogVM, LogState> {
  LogVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'logVMProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$logVMHash();

  @$internal
  @override
  LogVM create() => LogVM();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LogState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LogState>(value),
    );
  }
}

String _$logVMHash() => r'a590809e23ae86a80f77cb055aa7f927fcbbdbd7';

abstract class _$LogVM extends $Notifier<LogState> {
  LogState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<LogState, LogState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<LogState, LogState>,
              LogState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
