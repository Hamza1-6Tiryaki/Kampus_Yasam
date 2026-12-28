import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../widgets/community_widgets.dart';
import '../widgets/ui_labels.dart';
import 'events_screen.dart';
import 'home_screen.dart';
import 'requests_screen.dart';

/// Alt menü ve üç sayfa. Harita, başka sayfadayken de olduğu gibi kalır.
class MainScreen extends ConsumerWidget {
  const MainScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(homeTabProvider);
    final isStaff = ref.watch(userRoleProvider).valueOrNull == UserRole.staff;
    // Yol tarifi sırasında yer rota paneline kalsın.
    final navigating = tab == 0 && ref.watch(destinationProvider) != null;
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && tab != 0) ref.read(homeTabProvider.notifier).state = 0;
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: IndexedStack(
          index: tab,
          sizing: StackFit.expand,
          children: [
            const HomeScreen(),
            if (tab == 1) const EventsScreen() else const SizedBox.shrink(),
            if (tab == 2) const RequestsScreen() else const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: navigating
            ? null
            : NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: (index) {
                  FocusManager.instance.primaryFocus?.unfocus();
                  ref.read(homeTabProvider.notifier).state = index;
                },
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.map_rounded),
                    label: 'Harita',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.event_rounded),
                    label: 'Etkinlikler',
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.forum_rounded),
                    label: isStaff ? 'Başvurular' : 'Şikâyet/Talep',
                  ),
                ],
              ),
      ),
    );
  }
}
