import 'dart:ffi';
import 'dart:io' as io;

import 'package:clash_sing_app/src/desktop/mac_desktop_channel.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:ffi/ffi.dart';
import 'package:material_ui/material_ui.dart';
import 'package:win32/win32.dart';

/// 系统里有没有关掉动画：Windows 的「动画效果」、macOS 的「减弱动态效果」。
///
/// 这两个平台的引擎不把它告诉 App（[MediaQueryData.disableAnimations] 一直是 false），自己读。
/// 启动时读一次，窗口每次回到前台再读一次：用户去系统设置里改完，回来就生效。
class ReducedMotion extends ChangeNotifier {
  ReducedMotion({Future<bool> Function()? read}) : _read = read ?? _readSystem;

  /// 不是 final：测试里换成自己的一份。
  static ReducedMotion instance = ReducedMotion();

  final Future<bool> Function() _read;

  bool get value => _value;
  bool _value = false;

  Future<void> refresh() async {
    bool now;
    try {
      now = await _read();
    } catch (error) {
      AppLogger.w('读取系统的动画设置失败', error: error);
      now = false;
    }
    if (now == _value) return;
    _value = now;
    notifyListeners();
  }

  static Future<bool> _readSystem() async {
    if (io.Platform.isMacOS) return MacDesktopChannel.instance.getReduceMotion();
    if (!io.Platform.isWindows) return false;
    final on = calloc<Int32>()..value = 1;
    try {
      final ok = SystemParametersInfo(SPI_GETCLIENTAREAANIMATION, 0, on, const SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0));
      return ok.value && on.value == 0;
    } finally {
      calloc.free(on);
    }
  }
}

/// 把 [ReducedMotion] 放进 [MediaQuery]：里面照 [MediaQuery.disableAnimationsOf] 直接换、不放动画。
class ReducedMotionScope extends StatelessWidget {
  const ReducedMotionScope({super.key, required this.motion, required this.child});

  final ReducedMotion motion;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: motion,
    child: child,
    builder: (context, child) {
      final data = MediaQuery.of(context);
      return MediaQuery(
        data: data.copyWith(disableAnimations: data.disableAnimations || motion.value),
        child: child!,
      );
    },
  );
}
