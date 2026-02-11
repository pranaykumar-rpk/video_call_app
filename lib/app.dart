import 'package:flutter/material.dart';
import 'package:video_call_app/screens/splash_screen.dart';
import 'package:video_call_app/theme/app_theme.dart';

class SafeCallApp extends StatelessWidget {
  const SafeCallApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SafeCall',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const SplashScreen(),
    );
  }
}
