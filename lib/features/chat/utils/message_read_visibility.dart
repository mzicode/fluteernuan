// 文件用途：定义消息真正曝光后才允许上报已读的可见性规则。
// 核心逻辑：普通消息至少显示一半；超长消息显示 48px 即视为用户已看到。
import 'dart:ui' show AppLifecycleState;

const double messageReadMinVisibleFraction = 0.5;
const double messageReadMinVisiblePixels = 48;

/// 应用是否在前台、曝光的消息可以上报已读。
///
/// 手机端引擎只在前台报 [AppLifecycleState.resumed]，沿用严格判定。
///
/// Windows 端引擎按顶层窗口是否持有键盘焦点区分 resumed / inactive，而 runner 在
/// WM_ACTIVATE 里把焦点交给了 Flutter 子窗口，顶层窗口长期是 inactive，首个窗口
/// 事件之前甚至没有任何状态（null）。窗口此时仍然可见，所以只有最小化或隐藏到托盘
/// （hidden、paused、detached）才算离开前台。
bool isAppForegroundForMessageRead(
  AppLifecycleState? state, {
  required bool isWindows,
}) {
  if (isWindows) {
    return state != AppLifecycleState.hidden &&
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.detached;
  }
  return state == AppLifecycleState.resumed;
}

bool shouldMarkMessageAsExposed({
  required bool isIncoming,
  required int sequence,
  required bool appIsResumed,
  required double visibleFraction,
  required double itemHeight,
}) {
  if (!isIncoming || sequence <= 0 || !appIsResumed || itemHeight <= 0) {
    return false;
  }

  final normalizedFraction = visibleFraction.clamp(0.0, 1.0).toDouble();
  final halfHeight = itemHeight * messageReadMinVisibleFraction;
  final requiredVisibleHeight = halfHeight < messageReadMinVisiblePixels
      ? halfHeight
      : messageReadMinVisiblePixels;

  return normalizedFraction * itemHeight >= requiredVisibleHeight;
}
