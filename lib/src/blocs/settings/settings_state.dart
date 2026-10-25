part of 'settings_cubit.dart';

/// copyWith 哨兵，区分「未传入」与「显式传 null」（locale 需要显式清空）。
const _unset = Object();

/// 应用设置状态：主题与语言。
///
/// 其他设置项（托盘、自动更新等）由 GlobalSettingsCubit 管理，此处只承接
/// 原 ThemeNotifier / LocaleNotifier 的合并职责。
final class SettingsState extends Equatable {
  final ThemeMode themeMode;
  final Locale? locale;

  const SettingsState({this.themeMode = ThemeMode.system, this.locale});

  @override
  List<Object?> get props => [themeMode, locale];

  SettingsState copyWith({ThemeMode? themeMode, Object? locale = _unset}) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      locale: identical(locale, _unset) ? this.locale : locale as Locale?,
    );
  }
}
