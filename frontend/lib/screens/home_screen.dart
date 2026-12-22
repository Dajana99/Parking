import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../auth.dart';
import '../auto_refresh.dart';
import '../parking.dart';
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
            _Tab('Mapa', Icons.map_outlined, Icons.map, MapScreen()),
            _Tab('Rezervacije', Icons.confirmation_number_outlined, Icons.confirmation_number,
                MyReservationsScreen()),
            _Tab('Istorija', Icons.history, Icons.history, HistoryScreen()),
            _Tab('Profil', Icons.person_outline, Icons.person, ProfileHubScreen()),
          ],
        UserRole.operater => const [
            _Tab('Pregled', Icons.dashboard_outlined, Icons.dashboard, OperatorDashboardScreen()),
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

// Profil - podaci o korisniku, pretplata, kazne i linkovi ka ostalim stranicama
class ProfileHubScreen extends StatefulWidget {
  const ProfileHubScreen({super.key});

  @override
  State<ProfileHubScreen> createState() => _ProfileHubScreenState();
}

class _ProfileHubScreenState extends State<ProfileHubScreen> with AutoRefresh<ProfileHubScreen> {
  // samo za vozaca: aktivna pretplata i neplacene kazne
  Future<(Subscription?, List<Penalty>)>? _driverInfo;

  @override
  void initState() {
    super.initState();
    _driverInfo = _fetch();
    paymentsChanged.addListener(_load); // posle svakog uspesnog placanja
  }

  @override
  void dispose() {
    paymentsChanged.removeListener(_load);
    super.dispose();
  }

  Future<(Subscription?, List<Penalty>)>? _fetch() {
    if (context.read<AuthProvider>().user?.role != UserRole.vozac) return null;
    final api = ParkingApi(context.read<ApiClient>());
    return () async {
      final subs = await api.mySubscriptions();
      final history = await api.history();
      final active = subs.where((s) => s.status == SubscriptionStatus.aktivna).firstOrNull;
      final unpaid = history.penalties.where((p) => p.status == PenaltyStatus.neplacena).toList();
      return (active, unpaid);
    }();
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _driverInfo = _fetch();
    });
  }

  @override
  Future<void> autoRefresh() async {
    if (_driverInfo == null) return; // operater i admin nemaju sta da osveze
    await silentRefresh(() => _driverInfo!, () => _fetch()!, (f) {
      _driverInfo = f;
    });
  }

  // otvori stranicu, a posle povratka osvezi podatke
  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    if (user == null) return const SizedBox();
    final initials = user.name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2)
        .map((p) => p[0].toUpperCase()).join();
    final driver = user.role == UserRole.vozac;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: FutureBuilder(
        future: _driverInfo,
        builder: (context, snapshot) {
          final info = snapshot.data;
          final unpaid = info?.$2 ?? const <Penalty>[];
          return RefreshIndicator(
            onRefresh: () async {
              _load();
              await _driverInfo;
            },
            child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              // ko je prijavljen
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

              if (driver && info != null) ...[
                const SizedBox(height: 6),
                // pretplata
                _SubscriptionBanner(info.$1, onOpen: () => _open(const SubscriptionsScreen())),
                // neplacene kazne
                if (unpaid.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.reservedBg,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        const IconTile(Icons.warning_amber,
                            color: AppColors.reserved, background: Colors.white, size: 38),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(unpaid.length == 1 ? '1 neplaćena kazna' : '${unpaid.length} neplaćene kazne',
                                  style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF9A3412))),
                              Text(formatDin(unpaid.fold(0.0, (sum, p) => sum + p.amount)),
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF9A3412))),
                            ],
                          ),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: AppColors.reserved, minimumSize: const Size(0, 38)),
                          onPressed: () => _open(const HistoryScreen(initialFilter: HistoryFilter.kazne)),
                          child: const Text('Plati'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 10),

              // meni
              Card(
                child: Column(
                  children: [
                    _MenuTile(Icons.person_outline, 'Lični podaci i lozinka', () => _open(const ProfileScreen())),
                    if (driver) ...[
                      _MenuTile(Icons.card_membership_outlined, 'Moje pretplate',
                          () => _open(const SubscriptionsScreen())),
                      _MenuTile(Icons.warning_amber_outlined, 'Moje kazne',
                          () => _open(const HistoryScreen(initialFilter: HistoryFilter.kazne)),
                          badge: unpaid.isEmpty ? null : '${unpaid.length}'),
                    ],
                    if (user.role == UserRole.operater)
                      _MenuTile(Icons.event_note_outlined, 'Pretraga rezervacija',
                          () => _open(const ReservationsSearchScreen())),
                    _MenuTile(Icons.logout, 'Odjavi se', auth.logout, color: AppColors.textMuted, last: true),
                  ],
                ),
              ),
            ],
            ),
          );
        },
      ),
    );
  }
}

// kartica sa aktivnom pretplatom (ili poziv da se kupi)
class _SubscriptionBanner extends StatelessWidget {
  const _SubscriptionBanner(this.sub, {required this.onOpen});
  final Subscription? sub;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final s = sub;
    final active = s != null;
    final light = TextStyle(fontSize: 12, color: active ? const Color(0xFFDBEAFE) : AppColors.textMuted);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: active ? AppColors.primary : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: active ? null : Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(active ? 'Aktivna pretplata' : 'Nemate pretplatu', style: light),
                const SizedBox(height: 2),
                Text(
                  active ? '${s.planName} · ${s.lotName}' : 'Parkirajte bez plaćanja po satu',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: active ? Colors.white : AppColors.text),
                ),
                if (active) Text('Važi do ${formatDate(s.endDate)}', style: light),
              ],
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: active ? Colors.white : AppColors.primary,
              foregroundColor: active ? AppColors.primaryDark : Colors.white,
              minimumSize: const Size(0, 40),
            ),
            onPressed: onOpen,
            child: Text(active ? 'Detalji' : 'Ponuda'),
          ),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile(this.icon, this.title, this.onTap,
      {this.color = AppColors.primary, this.last = false, this.badge});

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color color;
  final bool last;
  final String? badge; // npr. broj neplacenih kazni

  @override
  Widget build(BuildContext context) => Column(
        children: [
          ListTile(
            leading: IconTile(icon, color: color,
                background: color == AppColors.primary ? AppColors.primaryLight : AppColors.inactiveBg, size: 36),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (badge != null)
                  StatusPill(badge!, color: AppColors.reserved, background: AppColors.reservedBg),
                const Icon(Icons.chevron_right, color: Color(0xFF94A3B8)),
              ],
            ),
            onTap: onTap,
          ),
          if (!last) const Divider(indent: 16, endIndent: 16),
        ],
      );
}
