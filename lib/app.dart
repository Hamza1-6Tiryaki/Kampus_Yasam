import 'package:flutter/material.dart';

import 'ui/screens/home_screen.dart';

class KampusYasamApp extends StatelessWidget {
  const KampusYasamApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Kampüs Yaşam',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xFF0B5C8A)),
    home: const HomeScreen(),
  );
}
