import 'package:customer/core/router/safe_pop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// [mountNavigationShell] 为 false 时模拟桌面端 HomePage：只渲染自己的布局，
/// 不挂载 StatefulNavigationShell，分支 Navigator 的 state 因此为 null。
Widget _buildApp({required bool mountNavigationShell}) {
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => mountNavigationShell
            ? navigationShell
            : const _HomePage(label: 'shell home'),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) =>
                    const _HomePage(label: 'branch home'),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/routed',
        pageBuilder: (context, state) => CustomTransitionPage(
          key: state.pageKey,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          transitionsBuilder: (_, __, ___, child) => child,
          child: const _DetailPage(label: 'routed page'),
        ),
      ),
    ],
  );

  return MaterialApp.router(routerConfig: router);
}

/// 首页上的两个入口：一个用 Navigator.push 压入整页，一个走 go_router 路由。
class _HomePage extends StatelessWidget {
  final String label;

  const _HomePage({required this.label});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const _DetailPage(label: 'pushed page'),
                ),
              ),
              child: const Text('push full page'),
            ),
            TextButton(
              onPressed: () => context.push('/routed'),
              child: const Text('open routed page'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailPage extends StatelessWidget {
  final String label;

  const _DetailPage({required this.label});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            TextButton(
              onPressed: () => popPage(context),
              child: const Text('back'),
            ),
          ],
        ),
      ),
    );
  }
}

void main() {
  for (final mountNavigationShell in [true, false]) {
    final layout = mountNavigationShell
        ? 'with the navigation shell mounted'
        : 'without the navigation shell mounted';

    group('popPage $layout', () {
      testWidgets('pops a page pushed with Navigator.push', (tester) async {
        await tester.pumpWidget(
          _buildApp(mountNavigationShell: mountNavigationShell),
        );
        // GoRouter 在首帧之后才解析初始路由。
        await tester.pumpAndSettle();
        await tester.tap(find.text('push full page'));
        await tester.pumpAndSettle();
        expect(find.text('pushed page'), findsOneWidget);

        await tester.tap(find.text('back'));
        await tester.pumpAndSettle();

        expect(find.text('pushed page'), findsNothing);
        expect(find.text('push full page'), findsOneWidget);
      });

      testWidgets('pops a page opened through go_router', (tester) async {
        await tester.pumpWidget(
          _buildApp(mountNavigationShell: mountNavigationShell),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('open routed page'));
        await tester.pumpAndSettle();
        expect(find.text('routed page'), findsOneWidget);

        await tester.tap(find.text('back'));
        await tester.pumpAndSettle();

        expect(find.text('routed page'), findsNothing);
        expect(find.text('open routed page'), findsOneWidget);
      });
    });
  }

  testWidgets('leaves a page that has nothing to pop and returns home',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/stuck',
      routes: [
        GoRoute(
          path: '/home',
          builder: (context, state) => const Text('home again'),
        ),
        GoRoute(
          path: '/stuck',
          builder: (context, state) => Scaffold(
            body: TextButton(
              onPressed: () => popPage(context),
              child: const Text('leave stuck page'),
            ),
          ),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    await tester.tap(find.text('leave stuck page'));
    await tester.pumpAndSettle();

    expect(find.text('leave stuck page'), findsNothing);
    expect(find.text('home again'), findsOneWidget);
  });
}
