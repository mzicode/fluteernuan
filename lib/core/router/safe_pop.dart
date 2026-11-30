// 文件用途：提供统一的页面返回入口，兼容桌面端未挂载 StatefulNavigationShell 的布局。
// 核心逻辑：正常情况沿用 GoRouter.pop()；仅当壳路由的分支 Navigator 未挂载时，改由最近的 Navigator 完成返回。
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// 当前匹配到的壳路由分支 Navigator 是否都已挂载。
///
/// [GoRouter.pop] 会沿匹配链取每个 ShellRoute 分支 Navigator 的 state。桌面端
/// HomePage 直接渲染 HomeDesktopPage，没有挂载 StatefulNavigationShell，这些
/// state 为 null，直接 pop 会抛出空断言。
bool _shellNavigatorsMounted(GoRouter router) {
  final matches = router.routerDelegate.currentConfiguration.matches;
  if (matches.isEmpty) return true;
  var walker = matches.last;
  while (walker is ShellRouteMatch) {
    if (walker.navigatorKey.currentState == null) return false;
    walker = walker.matches.last;
  }
  return true;
}

/// 返回当前页面，语义与 `context.pop()` 一致，但在桌面端布局下不会失效。
///
/// 适用于 `Navigator.push` 压入的整页（例如用户资料页）以及 go_router 管理的页面。
void popPage<T extends Object?>(BuildContext context, [T? result]) {
  final router = GoRouter.maybeOf(context);
  if (router != null && _shellNavigatorsMounted(router)) {
    router.pop<T>(result);
    return;
  }
  Navigator.of(context).maybePop<T>(result);
}
