import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../widgets/community_widgets.dart';
import '../widgets/ui_labels.dart';
import 'events_screen.dart';
import 'home_screen.dart';
import 'lost_cards_screen.dart';
import 'requests_screen.dart';

/// Alt menü ve sayfaları. Harita, başka sayfadayken de olduğu gibi kalır.
class MainScreen extends ConsumerWidget {
  const MainScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isStaff = ref.watch(userRoleProvider).valueOrNull == UserRole.staff;
    // Görevlide etkinlik sayfası yoktur; 1 açık kaldıysa haritaya dönülür.
    final selected = ref.watch(homeTabProvider);
    final tab = isStaff && selected == 1 ? 0 : selected;
    final tabs = [0, if (!isStaff) 1, 3, 2];
    // Kullanıcının kartı bulunmuş olabilir: menüde işaret.
    final hasCard = (ref.watch(lostCardsProvider).valueOrNull ?? const []).any(
      (card) => card.isMatch || card.mayBeMine,
    );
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
            if (tab == 3) const LostCardsScreen() else const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: navigating
            ? null
            : NavigationBar(
                selectedIndex: tabs.indexOf(tab),
                onDestinationSelected: (index) {
                  FocusManager.instance.primaryFocus?.unfocus();
                  ref.read(homeTabProvider.notifier).state = tabs[index];
                },
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.map_rounded),
                    label: 'Harita',
                  ),
                  if (!isStaff)
                    const NavigationDestination(
                      icon: Icon(Icons.event_rounded),
                      label: 'Etkinlikler',
                    ),
                  NavigationDestination(
                    icon: Badge(
                      isLabelVisible: hasCard,
                      child: const Icon(Icons.badge_rounded),
                    ),
                    label: 'Kayıp Kart',
                    tooltip: hasCard
                        ? 'Kayıp Kart: kartın bulunmuş olabilir'
                        : null,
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
