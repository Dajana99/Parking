import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../auth.dart';
import '../theme.dart';
import 'account_screens.dart';
import 'lots_screen.dart';
import 'reservation_screens.dart';
import 'staff_screens.dart';

// jedna stavka donje navigacije
class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon, this.screen);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget screen;
}

// Pocetni ekran - donja navigacija, stavke zavise od uloge
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  static List<_Tab> _tabsFor(UserRole role) => switch (role) {
        UserRole.vozac => const [
            _Tab('Mapa', Icons.map_outlined, Icons.map, LotsScreen()),
            _Tab('Rezervacije', Icons.confirmation_number_outlined, Icons.confirmation_number,
                MyReservationsScreen()),
            _Tab('Istorija', Icons.history, Icons.history, HistoryScreen()),
            _Tab('Profil', Icons.person_outline, Icons.person, ProfileHubScreen()),
          ],
        UserRole.operater => const [
            _Tab('Pregled', Icons.dashboard_outlined, Icons.dashboard, LotsScreen()),
            _Tab('Mesta', Icons.local_parking_outlined, Icons.local_parking,
                StaffLotsScreen(admin: false)),
            _Tab('Plaćanja', Icons.credit_card_outlined, Icons.credit_card, FailedPaymentsScreen()),
            _Tab('Kazne', Icons.warning_amber_outlined, Icons.warning_amber, PenaltiesScreen()),
            _Tab('Profil', Icons.person_outline, Icons.person, ProfileHubScreen()),
          ],
        UserRole.administrator => const [
            _Tab('Parkinzi', Icons.local_parking_outlined, Icons.local_parking,
                StaffLotsScreen(admin: true)),
            _Tab('Pretplate', Icons.card_membership_outlined, Icons.card_membership, PlansScreen()),
            _Tab('Korisnici', Icons.group_outlined, Icons.group, UsersScreen()),
            _Tab('Rezervacije', Icons.event_note_outlined, Icons.event_note,
                ReservationsSearchScreen()),
            _Tab('Profil', Icons.person_outline, Icons.person, ProfileHubScreen()),
          ],
      };

  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthProvider>().user!.role;
    final tabs = _tabsFor(role);
    if (_index >= tabs.length) _index = 0;

    return Scaffold(
      // ekran se ucitava pri svakom prelasku
      body: KeyedSubtree(key: ValueKey(_index), child: tabs[_index].screen),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final t in tabs)
            NavigationDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: t.label),
        ],
      ),
    );
  }
}

// Profil - podaci o korisniku i linkovi ka ostalim stranicama
class ProfileHubScreen extends StatelessWidget {
  const ProfileHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user!;
    final initials = user.name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2)
        .map((p) => p[0].toUpperCase()).join();

    void open(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.primary,
                    child: Text(initials.isEmpty ? '?' : initials,
                        style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(user.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(user.email, style: const TextStyle(color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                  StatusPill(user.role.label, color: AppColors.primaryDark, background: AppColors.primaryLight),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                _MenuTile(Icons.person_outline, 'Lični podaci i lozinka', () => open(const ProfileScreen())),
                if (user.role == UserRole.vozac)
                  _MenuTile(Icons.card_membership_outlined, 'Moje pretplate',
                      () => open(const SubscriptionsScreen())),
                if (user.role == UserRole.operater)
                  _MenuTile(Icons.event_note_outlined, 'Pretraga rezervacija',
                      () => open(const ReservationsSearchScreen())),
                _MenuTile(Icons.logout, 'Odjavi se', auth.logout, color: AppColors.textMuted, last: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile(this.icon, this.title, this.onTap, {this.color = AppColors.primary, this.last = false});

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color color;
  final bool last;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          ListTile(
            leading: IconTile(icon, color: color,
                background: color == AppColors.primary ? AppColors.primaryLight : AppColors.inactiveBg, size: 36),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
            trailing: const Icon(Icons.chevron_right, color: Color(0xFF94A3B8)),
            onTap: onTap,
          ),
          if (!last) const Divider(indent: 16, endIndent: 16),
        ],
      );
}
