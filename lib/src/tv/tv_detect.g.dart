// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tv_detect.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(isTv)
final isTvProvider = IsTvProvider._();

final class IsTvProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  IsTvProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'isTvProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$isTvHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return isTv(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$isTvHash() => r'd277675fc2c5f219ad7f8b55df1930f0a47c48d8';
