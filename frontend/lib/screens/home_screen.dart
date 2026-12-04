import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../auth.dart';
import 'account_screens.dart';
import 'lots_screen.dart';
import 'reservation_screens.dart';
import 'staff_screens.dart';

// pocetni ekran - prikazuje funkcije u zavisnosti od uloge
// stavke koje jos nisu napravljene imaju oznaku "uskoro"
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const _menu = {
    UserRole.vozac: [
      (Icons.local_parking, 'Lokacije i mesta'),
      (Icons.event_available, 'Moje rezervacije'),
      (Icons.receipt_long, 'Istorija i kazne'),
      (Icons.card_membership, 'Pretplate'),
      (Icons.person_outline, 'Profil'),
    ],
    UserRole.operater: [
      (Icons.monitor_heart_outlined, 'Zauzetost'),
      (Icons.event_note, 'Rezervacije'),
      (Icons.build_outlined, 'Status mesta'),
      (Icons.warning_amber, 'Upozorenja'),
      (Icons.gavel, 'Kazne'),
    ],
    UserRole.administrator: [
      (Icons.location_city, 'Lokacije, mesta i cenovnici'),
      (Icons.event_note, 'Rezervacije'),
      (Icons.card_membership, 'Pretplate'),
      (Icons.manage_accounts_outlined, 'Nalozi i uloge'),
      (Icons.bar_chart, 'Izveštaji'),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user!;

    return Scaffold(
      appBar: AppBar(
        title: Text('SmartPark – ${user.role.label}'),
        actions: [
          IconButton(
            tooltip: 'Odjava',
            icon: const Icon(Icons.logout),
            onPressed: auth.logout,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Zdravo, ${user.name}!',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          for (final (icon, title) in _menu[user.role]!)
            Card(
              child: ListTile(
                leading: Icon(icon),
                title: Text(title),
                trailing: _screenFor(user.role, title) == null
                    ? const Text('uskoro')
                    : const Icon(Icons.chevron_right),
                onTap: _screenFor(user.role, title) == null
                    ? null
                    : () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => _screenFor(user.role, title)!)),
              ),
            ),
        ],
      ),
    );
  }

  // otvaranje drugih stranica
  static Widget? _screenFor(UserRole role, String title) => switch ((role, title)) {
        (UserRole.vozac, 'Lokacije i mesta') => const LotsScreen(),
        (UserRole.vozac, 'Moje rezervacije') => const MyReservationsScreen(),
        (UserRole.vozac, 'Istorija i kazne') => const HistoryScreen(),
        (UserRole.vozac, 'Pretplate') => const SubscriptionsScreen(),
        (UserRole.vozac, 'Profil') => const ProfileScreen(),
        (UserRole.operater, 'Kazne') => const PenaltiesScreen(),
        (UserRole.administrator, 'Pretplate') => const PlansScreen(),
        (UserRole.administrator, 'Nalozi i uloge') => const UsersScreen(),
        (UserRole.operater, 'Upozorenja') => const FailedPaymentsScreen(),
        (UserRole.operater, 'Zauzetost') => const LotsScreen(),
        (UserRole.operater, 'Status mesta') => const StaffLotsScreen(admin: false),
        (UserRole.administrator, 'Lokacije, mesta i cenovnici') =>
          const StaffLotsScreen(admin: true),
        (_, 'Rezervacije') => const ReservationsSearchScreen(),
        _ => null,
      };
}
