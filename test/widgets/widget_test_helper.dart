import 'package:coldroom_erp_pro/core/theme/app_theme.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/database/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/test_db.dart';

Future<AppDatabase> pumpErpScreen(
  WidgetTester tester,
  Widget screen,
) async {
  final db = createTestDb();
  final router = GoRouter(
    initialLocation: '/',
    routes: [GoRoute(path: '/', builder: (_, __) => screen)],
  );

  await tester.binding.setSurfaceSize(const Size(1280, 1000));
  addTearDown(() async {
    router.dispose();
    await db.close();
    await tester.binding.setSurfaceSize(null);
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp.router(theme: AppTheme.light, darkTheme: AppTheme.dark, themeMode: ThemeMode.light, routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return db;
}
