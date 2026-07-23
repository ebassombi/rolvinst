import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.ac_unit, size: 72, color: AppTheme.primary),
      SizedBox(height: 16),
      Text('ColdRoom ERP Pro'),
      SizedBox(height: 16),
      CircularProgressIndicator(),
    ])),
  );
}
