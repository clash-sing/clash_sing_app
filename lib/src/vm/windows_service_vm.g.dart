// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'windows_service_vm.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Windows 端 `clash_sing_service` 系统服务的状态查询与生命周期管理。
///
/// - 非 Windows 平台 [build] 短路返回 [WindowsServiceStatus.unsupported]，不调用 helper。
/// - `keepAlive: true`：状态常驻，多处 watch 共享同一次结果
///   （与原 common 手写 `FutureProvider` 的非常驻销毁语义一致）。
/// - 主动重测用 [refresh]；安装服务用 [install]。

@ProviderFor(WindowsServiceVM)
final windowsServiceVMProvider = WindowsServiceVMProvider._();

/// Windows 端 `clash_sing_service` 系统服务的状态查询与生命周期管理。
///
/// - 非 Windows 平台 [build] 短路返回 [WindowsServiceStatus.unsupported]，不调用 helper。
/// - `keepAlive: true`：状态常驻，多处 watch 共享同一次结果
///   （与原 common 手写 `FutureProvider` 的非常驻销毁语义一致）。
/// - 主动重测用 [refresh]；安装服务用 [install]。
final class WindowsServiceVMProvider
    extends $AsyncNotifierProvider<WindowsServiceVM, WindowsServiceStatus> {
  /// Windows 端 `clash_sing_service` 系统服务的状态查询与生命周期管理。
  ///
  /// - 非 Windows 平台 [build] 短路返回 [WindowsServiceStatus.unsupported]，不调用 helper。
  /// - `keepAlive: true`：状态常驻，多处 watch 共享同一次结果
  ///   （与原 common 手写 `FutureProvider` 的非常驻销毁语义一致）。
  /// - 主动重测用 [refresh]；安装服务用 [install]。
  WindowsServiceVMProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'windowsServiceVMProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$windowsServiceVMHash();

  @$internal
  @override
  WindowsServiceVM create() => WindowsServiceVM();
}

String _$windowsServiceVMHash() => r'fd23dbc97c2c0e3df9522c00824bcb3270920231';

/// Windows 端 `clash_sing_service` 系统服务的状态查询与生命周期管理。
///
/// - 非 Windows 平台 [build] 短路返回 [WindowsServiceStatus.unsupported]，不调用 helper。
/// - `keepAlive: true`：状态常驻，多处 watch 共享同一次结果
///   （与原 common 手写 `FutureProvider` 的非常驻销毁语义一致）。
/// - 主动重测用 [refresh]；安装服务用 [install]。

abstract class _$WindowsServiceVM extends $AsyncNotifier<WindowsServiceStatus> {
  FutureOr<WindowsServiceStatus> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<AsyncValue<WindowsServiceStatus>, WindowsServiceStatus>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<WindowsServiceStatus>,
                WindowsServiceStatus
              >,
              AsyncValue<WindowsServiceStatus>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
