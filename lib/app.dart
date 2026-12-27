import 'package:flutter/material.dart';

import 'ui/screens/home_screen.dart';
import 'ui/theme/winter_theme.dart';

class KampusYasamApp extends StatelessWidget {
  const KampusYasamApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Kampüs Yaşam',
    debugShowCheckedModeBanner: false,
    theme: winterTheme(),
    home: const HomeScreen(),
  );
}
