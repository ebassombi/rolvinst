import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/router/app_router.dart';
import 'core/services/notification_service.dart';
import 'core/services/enterprise_lifecycle_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: ColdRoomApp()));
  unawaited(NotificationService.init());
}

class ColdRoomApp extends ConsumerWidget {
  const ColdRoomApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(enterpriseLifecycleProvider);
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: 'ColdRoom ERP Pro',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
