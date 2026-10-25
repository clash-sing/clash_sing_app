part of 'windows_service_cubit.dart';

/// Windows 服务状态。
final class WindowsServiceState extends Equatable {
  final WindowsServiceStatus status;
  final bool isLoading;
  final String? error;

  const WindowsServiceState({
    this.status = WindowsServiceStatus.unknown,
    this.isLoading = true,
    this.error,
  });

  @override
  List<Object?> get props => [status, isLoading, error];

  WindowsServiceState copyWith({
    WindowsServiceStatus? status,
    bool? isLoading,
    String? error,
  }) {
    return WindowsServiceState(
      status: status ?? this.status,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}
