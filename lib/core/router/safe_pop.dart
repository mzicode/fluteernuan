// 文件用途：提供统一的页面返回入口，兼容桌面端未挂载 StatefulNavigationShell 的布局。
// 核心逻辑：优先弹出当前 Navigator 上的页面；GoRouter 无法返回时回到首页，避免资料页卡住。
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// 返回当前页面。
///
/// 桌面端 HomePage 不挂载 StatefulNavigationShell，[GoRouter.pop] 可能抛出
/// 空断言或 “There is nothing to pop”。这里先走当前 Navigator，失败再回首页。
void popPage<T extends Object?>(BuildContext context, [T? result]) {
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.pop<T>(result);
    return;
  }
  final router = GoRouter.maybeOf(context);
  if (router == null) return;
  if (router.canPop()) {
    try {
      router.pop<T>(result);
      return;
    } catch (_) {}
  }
  router.go('/home');
}
