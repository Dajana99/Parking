import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../auth.dart';
import '../auto_refresh.dart';
import '../parking.dart';
import '../theme.dart';
import 'lots_screen.dart';
import 'reservation_screens.dart';

// Ekrani za OPERATERA i ADMINA
// admin: true  -> upravlja lokacijama, mestima i cenovnicimaa
// admin: false -> operater - stavlja mesta van upotrebe i vraca ih u upotrebu

// PREGLED ZA OPERATERA - brojevi za sve parkinge, popunjenost i sta ceka operatera

class OperatorDashboardScreen extends StatefulWidget {
  const OperatorDashboardScreen({super.key});

  @override
  State<OperatorDashboardScreen> createState() => _OperatorDashboardScreenState();
}

class _OperatorDashboardScreenState extends State<OperatorDashboardScreen>
    with AutoRefresh<OperatorDashboardScreen> {
  (List<Lot>, int, int)? _data; // parkinzi, neuspela placanja, neplacene kazne
  Object? _error;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final lots = await _api.lots();
      final failed = await _api.searchSessions(SessionStatus.placanjeNeuspesno);
      final penalties = await _api.searchPenalties(PenaltyStatus.neplacena);
      if (!mounted) return;
      setState(() {
        _data = (lots, failed.length, penalties.length);
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        if (e is ApiException && e.statusCode == 401) _data = null; // prijava je istekla
      });
    }
  }

  @override
  Future<void> autoRefresh() => _fetch();

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _fetch();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pregled parkinga'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: StatusPill('Operater', color: AppColors.primaryDark, background: AppColors.primaryLight),
          ),
        ],
      ),
      body: Builder(builder: (context) {
        if (_data == null && _error == null) return const Center(child: CircularProgressIndicator());
        if (_data == null) {
          return ErrorView(_error!, onRetry: () {
            setState(() => _error = null);
            _fetch();
          });
        }
        final (lots, failed, unpaid) = _data!;
        int sum(int Function(Lot) f) => lots.fold(0, (s, l) => s + f(l));
        final total = sum((l) => l.totalSpots);

        return RefreshIndicator(
          onRefresh: _fetch,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 2.1,
                children: [
                  _StatCard('Ukupno mesta', '$total', AppColors.primary, filled: true),
                  _StatCard('Slobodno', '${sum((l) => l.freeSpots)}', AppColors.freeText),
                  _StatCard('Zauzeto', '${sum((l) => l.occupiedSpots)}', AppColors.occupiedText),
                  _StatCard('Rezervisano', '${sum((l) => l.reservedSpots)}', AppColors.reserved),
                ],
              ),
              const SizedBox(height: 16),

              // sta ceka operatera
              if (failed > 0)
                _AlertCard(
                  icon: Icons.credit_card_off,
                  title: failed == 1 ? '1 neuspešno plaćanje' : '$failed neuspešnih plaćanja',
                  subtitle: 'Čekaju razrešenje operatera',
                  color: AppColors.occupiedText,
                  background: AppColors.occupiedBg,
                  onTap: () => _open(const FailedPaymentsScreen()),
                ),
              if (unpaid > 0)
                _AlertCard(
                  icon: Icons.warning_amber,
                  title: unpaid == 1 ? '1 neplaćena kazna' : '$unpaid neplaćenih kazni',
                  subtitle: 'Pregled i poništavanje neosnovanih',
                  color: AppColors.reserved,
                  background: AppColors.reservedBg,
                  onTap: () => _open(const PenaltiesScreen()),
                ),
              if (failed > 0 || unpaid > 0) const SizedBox(height: 10),

              const Text('Popunjenost po parkingu', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (lots.isEmpty) const Text('Još nema nijedne lokacije.'),
              Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < lots.length; i++) ...[
                      if (i > 0) const Divider(indent: 16, endIndent: 16),
                      _OccupancyRow(lots[i],
                          onTap: () => _open(ManageLotScreen(lot: lots[i], admin: false))),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.label, this.value, this.color, {this.filled = false});
  final String label;
  final String value;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: filled ? color : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: filled ? null : Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label,
                style: TextStyle(fontSize: 13, color: filled ? const Color(0xFFDBEAFE) : AppColors.textMuted)),
            Text(value,
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: filled ? Colors.white : color)),
          ],
        ),
      );
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.background,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: color.withValues(alpha: 0.35), width: 1.5),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: IconTile(icon, color: color, background: background),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(subtitle),
          trailing: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: color, minimumSize: const Size(0, 38)),
            onPressed: onTap,
            child: const Text('Pogledaj'),
          ),
        ),
      );
}

// jedan parking: naziv, zauzeto/ukupno, procenat i traka
class _OccupancyRow extends StatelessWidget {
  const _OccupancyRow(this.lot, {required this.onTap});
  final Lot lot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final total = lot.totalSpots;
    final used = total - lot.freeSpots;
    final share = total == 0 ? 0.0 : used / total;
    final full = total > 0 && lot.freeSpots == 0;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: Text(lot.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                Text(full ? '$used / $total · Puno' : '$used / $total · ${(share * 100).round()}%',
                    style: TextStyle(
                        fontSize: 13,
                        color: full ? AppColors.occupiedText : AppColors.textMuted,
                        fontWeight: full ? FontWeight.w600 : FontWeight.w400)),
                const Icon(Icons.chevron_right, size: 18, color: Color(0xFF94A3B8)),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: share,
                minHeight: 8,
                backgroundColor: AppColors.border,
                color: full ? AppColors.occupied : AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// jedno mesto u mrezi za operatera/admina 
class StaffSpotCell extends StatelessWidget {
  const StaffSpotCell(this.spot, {super.key, required this.onTap});
  final Spot spot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, Color border, String label, IconData? icon) = switch (spot.status) {
      SpotStatus.slobodno => (Colors.white, AppColors.freeText, AppColors.free, 'Slobodno', null),
      SpotStatus.rezervisano => (AppColors.reservedBg, AppColors.reserved, AppColors.reservedBg, 'Rezerv.', null),
      SpotStatus.zauzeto =>
        (AppColors.occupiedBg, AppColors.occupiedText, AppColors.occupiedBg, 'Zauzeto', Icons.directions_car_filled),
      SpotStatus.vanUpotrebe =>
        (AppColors.inactiveBg, AppColors.inactive, const Color(0xFFCBD5E1), 'Van upotr.', Icons.block),
    };
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: border, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(spot.spotNumber, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 13)),
            if (icon != null) Icon(icon, size: 18, color: fg),
            Text(label, style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

// LISTA LOKACIJA

class StaffLotsScreen extends StatefulWidget {
  const StaffLotsScreen({super.key, required this.admin});
  final bool admin;

  @override
  State<StaffLotsScreen> createState() => _StaffLotsScreenState();
}

class _StaffLotsScreenState extends State<StaffLotsScreen> with AutoRefresh<StaffLotsScreen> {
  late Future<List<Lot>> _lots;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _lots = _load();
  }

  @override
  Future<void> autoRefresh() => silentRefresh(() => _lots, _load, (f) {
        _lots = f;
      });

  Future<List<Lot>> _load() => _api.lots(includeInactive: widget.admin);

  Future<void> _refresh() async {
    setState(() {
      _lots = _load();
    });
    await _lots;
  }

  // nova lokacija ili izmena postojece - poseban ekran sa mapom
  Future<void> _editLot([Lot? lot]) async {
    final saved = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => LotFormScreen(lot: lot)));
    if (saved == true) _refresh();
  }

  // aktiviranje / deaktiviranje lokacije
  Future<void> _toggleActive(Lot lot) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.setLotActive(lot.id, !lot.active);
      messenger.showSnackBar(SnackBar(
          content: Text(lot.active ? 'Lokacija je deaktivirana.' : 'Lokacija je aktivirana.')));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.admin ? 'Parkinzi' : 'Stanje mesta')),
      floatingActionButton: widget.admin
          ? FloatingActionButton.extended(
              onPressed: () => _editLot(),
              icon: const Icon(Icons.add),
              label: const Text('Novi parking'),
            )
          : null,
      body: FutureBuilder(
        future: _lots,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _refresh);
          final lots = snapshot.data!;
          if (lots.isEmpty) return const Center(child: Text('Još nema nijedne lokacije.'));
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                for (final lot in lots)
                  Card(
                    color: lot.active ? null : AppColors.inactiveBg,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () async {
                        await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => ManageLotScreen(lot: lot, admin: widget.admin)));
                        _refresh(); // broj mesta se mozda promenio
                      },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                IconTile(Icons.local_parking,
                                    color: lot.active ? AppColors.primary : AppColors.inactive,
                                    background: lot.active ? AppColors.primaryLight : Colors.white),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(lot.name,
                                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                      Text(lot.address,
                                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                                    ],
                                  ),
                                ),
                                if (!lot.active)
                                  const StatusPill('Neaktivna',
                                      color: AppColors.inactive, background: Colors.white),
                                if (widget.admin)
                                  PopupMenuButton<String>(
                                    onSelected: (v) => v == 'edit' ? _editLot(lot) : _toggleActive(lot),
                                    itemBuilder: (_) => [
                                      const PopupMenuItem(value: 'edit', child: Text('Izmeni')),
                                      PopupMenuItem(
                                          value: 'toggle',
                                          child: Text(lot.active ? 'Deaktiviraj' : 'Aktiviraj')),
                                    ],
                                  )
                                else
                                  const Icon(Icons.chevron_right, color: Color(0xFF94A3B8)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Row(
                                children: [
                                  _CountChip('${lot.freeSpots}', 'slobodno', AppColors.freeText, AppColors.freeBg),
                                  const SizedBox(width: 6),
                                  _CountChip('${lot.reservedSpots}', 'rezerv.', AppColors.reserved, AppColors.reservedBg),
                                  const SizedBox(width: 6),
                                  _CountChip('${lot.occupiedSpots}', 'zauzeto', AppColors.occupiedText, AppColors.occupiedBg),
                                  const SizedBox(width: 6),
                                  _CountChip('${lot.outOfServiceSpots}', 'van upotr.', AppColors.inactive, AppColors.inactiveBg),
                                ],
                              ),
                            ),
                            if (widget.admin && lot.totalSpots != lot.capacity)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text('Napravljeno ${lot.totalSpots} od ${lot.capacity} mesta',
                                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                              ),
                          ],
                        ),
                      ),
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

class _CountChip extends StatelessWidget {
  const _CountChip(this.value, this.label, this.color, this.background);
  final String value;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(10)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
              Text(label, style: TextStyle(fontSize: 11, color: color)),
            ],
          ),
        ),
      );
}

// NOVI PARKING / IZMENA PARKINGA - naziv, adresa, kapacitet i lokacija na mapi

class LotFormScreen extends StatefulWidget {
  const LotFormScreen({super.key, this.lot});
  final Lot? lot; // null = novi parking

  @override
  State<LotFormScreen> createState() => _LotFormScreenState();
}

class _LotFormScreenState extends State<LotFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.lot?.name);
  late final _address = TextEditingController(text: widget.lot?.address);
  late final _capacity = TextEditingController(text: widget.lot?.capacity.toString());
  // lokacija: postojeca (ako je backend vraca) ili nista dok admin ne klikne na mapu
  late LatLng? _point = widget.lot?.latitude != null && widget.lot?.longitude != null
      ? LatLng(widget.lot!.latitude!, widget.lot!.longitude!)
      : null;
  bool _saving = false;
  String? _error;
  bool _findingAddress = false;
  int _lookup = 0; // redni broj trazenja - vazi samo odgovor na poslednji klik

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _capacity.dispose();
    super.dispose();
  }

  // klik na mapu: postavi pin i popuni adresu preko OpenStreetMap servisa
  void _pick(LatLng point) {
    setState(() {
      _point = point;
      _error = null;
    });
    _findAddress(point);
  }

  Future<void> _findAddress(LatLng p) async {
    final id = ++_lookup;
    setState(() => _findingAddress = true);
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': p.latitude.toStringAsFixed(6),
        'lon': p.longitude.toStringAsFixed(6),
        'zoom': '18',
        'accept-language': 'sr-Latn', // latinica
      });
      final res = await http.get(uri,
          headers: kIsWeb ? const {} : const {'User-Agent': 'SmartPark/1.0 (studentski projekat)'});
      if (id != _lookup || !mounted || res.statusCode != 200) return;
      final a = (jsonDecode(utf8.decode(res.bodyBytes))['address'] ?? const <String, dynamic>{}) as Map<String, dynamic>;
      final street = a['road'] ?? a['pedestrian'] ?? a['footway'] ?? a['square'] ?? a['neighbourhood'] ?? a['suburb'];
      if (street != null) {
        final number = a['house_number'];
        _address.text = number == null ? '$street' : '$street $number';
      }
    } catch (_) {
      // bez interneta ili servis ne odgovara - adresa se upisuje rucno
    } finally {
      if (id == _lookup && mounted) setState(() => _findingAddress = false);
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    if (_point == null) {
      setState(() => _error = 'Kliknite na mapu da označite gde se parking nalazi.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final api = ParkingApi(context.read<ApiClient>());
    final cap = int.parse(_capacity.text.trim());
    try {
      if (widget.lot == null) {
        await api.createLot(_name.text, _address.text, cap,
            latitude: _point!.latitude, longitude: _point!.longitude);
      } else {
        await api.updateLot(widget.lot!.id, _name.text, _address.text, cap,
            latitude: _point!.latitude, longitude: _point!.longitude);
      }
      if (mounted) Navigator.pop(context, true);
      return;
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = _point;
    return Scaffold(
      appBar: AppBar(title: Text(widget.lot == null ? 'Novi parking' : 'Izmena parkinga')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    TextFormField(
                      controller: _name,
                      decoration: const InputDecoration(labelText: 'Naziv', prefixIcon: Icon(Icons.local_parking)),
                      validator: (v) => _required(v, 'Naziv', max: 100),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _address,
                      decoration: InputDecoration(
                        labelText: 'Adresa',
                        helperText: 'Popunjava se sama posle klika na mapu; može se i izmeniti.',
                        prefixIcon: const Icon(Icons.place_outlined),
                        suffixIcon: _findingAddress
                            ? const Padding(
                                padding: EdgeInsets.all(14),
                                child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                              )
                            : null,
                      ),
                      validator: (v) => _required(v, 'Adresa', max: 255),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _capacity,
                      decoration: const InputDecoration(
                          labelText: 'Kapacitet (broj mesta)', prefixIcon: Icon(Icons.grid_view)),
                      keyboardType: TextInputType.number,
                      validator: (v) => _intInRange(v, 1, 5000),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  SizedBox(
                    height: 260,
                    child: Stack(
                      children: [
                        FlutterMap(
                          options: MapOptions(
                            initialCenter: p ?? (widget.lot != null ? lotPosition(widget.lot!) : kragujevac),
                            initialZoom: 15,
                            onTap: (_, point) => _pick(point),
                          ),
                          children: [
                            TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.smartpark.smartpark_app',
                            ),
                            if (p != null)
                              MarkerLayer(markers: [
                                Marker(
                                  point: p,
                                  width: 48,
                                  height: 48,
                                  alignment: Alignment.topCenter,
                                  child: const Icon(Icons.location_on, color: AppColors.primaryDark, size: 48),
                                ),
                              ]),
                          ],
                        ),
                        Positioned(
                          left: 10,
                          top: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text('Kliknite na mapu – adresa se popunjava sama',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.my_location),
                    title: const Text('Koordinate'),
                    trailing: Text(
                      p == null ? 'nisu izabrane' : '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}',
                      style: TextStyle(
                          fontWeight: FontWeight.w600, color: p == null ? AppColors.textMuted : AppColors.text),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.occupiedBg, borderRadius: BorderRadius.circular(12)),
                child: Text(_error!, style: const TextStyle(color: AppColors.occupiedText)),
              ),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(widget.lot == null ? 'Sačuvaj parking' : 'Sačuvaj izmene'),
            ),
          ],
        ),
      ),
    );
  }
}

// UPRAVLJANJE LOKACIJOM

class ManageLotScreen extends StatefulWidget {
  const ManageLotScreen({super.key, required this.lot, required this.admin});
  final Lot lot;
  final bool admin;

  @override
  State<ManageLotScreen> createState() => _ManageLotScreenState();
}

class _ManageLotScreenState extends State<ManageLotScreen> with AutoRefresh<ManageLotScreen> {
  late Future<(List<Spot>, List<PriceList>)> _data;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  @override
  Future<void> autoRefresh() => silentRefresh(() => _data, _load, (f) {
        _data = f;
      });

  // mesta i za admina sve verzije cenvnika
  Future<(List<Spot>, List<PriceList>)> _load() async {
    final spots = await _api.spots(widget.lot.id);
    final prices = widget.admin ? await _api.priceHistory(widget.lot.id) : <PriceList>[];
    return (spots, prices);
  }

  Future<void> _refresh() async {
    setState(() {
      _data = _load();
    });
    await _data;
  }

  //  MESTA

  Future<void> _addSpot() async {
    final number = TextEditingController();
    final saved = await showFormDialog(
      context,
      title: 'Novo mesto',
      fields: [
        TextFormField(
          controller: number,
          decoration: const InputDecoration(labelText: 'Oznaka mesta', hintText: 'npr. A11'),
          validator: _spotNumber,
        ),
      ],
      onSave: () => _api.createSpot(widget.lot.id, number.text),
    );
    if (saved) _refresh();
  }

  Future<void> _addSpots() async {
    final prefix = TextEditingController(text: 'A');
    final count = TextEditingController(text: '10');
    final saved = await showFormDialog(
      context,
      title: 'Više mesta odjednom',
      fields: [
        const Text('Npr. prefiks „A” i broj 10 pravi A1 … A10. Oznake koje već postoje se preskaču.'),
        TextFormField(
          controller: prefix,
          decoration: const InputDecoration(labelText: 'Prefiks (do 5 slova, može i prazno)'),
          validator: (v) => RegExp(r'^[A-Za-z]{0,5}$').hasMatch((v ?? '').trim())
              ? null
              : 'Prefiks sme da ima do 5 slova.',
        ),
        TextFormField(
          controller: count,
          decoration: const InputDecoration(labelText: 'Broj mesta'),
          keyboardType: TextInputType.number,
          validator: (v) => _intInRange(v, 1, 500),
        ),
      ],
      onSave: () => _api.createSpots(widget.lot.id, prefix.text, int.parse(count.text)),
    );
    if (saved) _refresh();
  }

  Future<void> _renameSpot(Spot spot) async {
    final number = TextEditingController(text: spot.spotNumber);
    final saved = await showFormDialog(
      context,
      title: 'Nova oznaka za ${spot.spotNumber}',
      fields: [
        TextFormField(
          controller: number,
          decoration: const InputDecoration(labelText: 'Oznaka mesta'),
          validator: _spotNumber,
        ),
      ],
      onSave: () => _api.renameSpot(spot.id, number.text),
    );
    if (saved) _refresh();
  }

  // mesto van upotrebe (uz razlog) ili vracanje u upotrebu
  Future<void> _toggleOutOfService(Spot spot) async {
    if (spot.status == SpotStatus.vanUpotrebe) {
      final saved = await showFormDialog(
        context,
        title: 'Vratiti ${spot.spotNumber} u upotrebu?',
        fields: [Text('Razlog bio: ${spot.outOfServiceReason ?? '-'}')],
        saveLabel: 'Vrati u upotrebu',
        onSave: () => _api.setSpotOutOfService(spot.id, false),
      );
      if (saved) _refresh();
      return;
    }
    final reason = TextEditingController();
    final saved = await showFormDialog(
      context,
      title: 'Mesto ${spot.spotNumber} van upotrebe',
      fields: [
        TextFormField(
          controller: reason,
          decoration: const InputDecoration(labelText: 'Razlog', hintText: 'npr. oštećen senzor'),
          validator: (v) => _required(v, 'Razlog', max: 255),
        ),
      ],
      saveLabel: 'Stavi van upotrebe',
      onSave: () => _api.setSpotOutOfService(spot.id, true, reason: reason.text),
    );
    if (saved) _refresh();
  }

  // klik na mesto - popup sa stanjem i akcijama
  void _spotActions(Spot spot) {
    final out = spot.status == SpotStatus.vanUpotrebe;
    showCenteredPopup(
      context,
      (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Mesto ${spot.spotNumber}',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  ),
                  StatusPill(spot.status.label,
                      color: spotColor(spot.status), background: spotColor(spot.status).withValues(alpha: 0.12)),
                ],
              ),
              if (spot.outOfServiceReason != null) ...[
                const SizedBox(height: 6),
                Text('Razlog: ${spot.outOfServiceReason}', style: const TextStyle(color: AppColors.textMuted)),
              ],
              const SizedBox(height: 16),
              OutlinedButton.icon(
                icon: const Icon(Icons.sensors),
                label: const Text('Istorija senzora'),
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.push(context,
                      MaterialPageRoute(builder: (_) => SpotHistoryScreen(lot: widget.lot, spot: spot)));
                },
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: out ? null : FilledButton.styleFrom(backgroundColor: AppColors.inactive),
                icon: Icon(out ? Icons.check_circle_outline : Icons.block),
                label: Text(out ? 'Vrati u upotrebu' : 'Stavi van upotrebe'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _toggleOutOfService(spot);
                },
              ),
              if (widget.admin) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Promeni oznaku'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _renameSpot(spot);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // CENOVNIK

  Future<void> _newPriceList(PriceList? current) async {
    String text(double? v) => v == null ? '' : v.toString();
    final perHour = TextEditingController(text: text(current?.pricePerHour));
    final minCharge = TextEditingController(text: text(current?.minCharge));
    final overstay = TextEditingController(text: text(current?.overstayFine));
    final noShow = TextEditingController(text: text(current?.noShowFine));
    DateTime? validFrom; // null = vazi odmah

    final saved = await showFormDialog(
      context,
      title: 'Novi cenovnik',
      fields: [
        _moneyField(perHour, 'Cena po satu (din)'),
        _moneyField(minCharge, 'Minimalna naplata (din)'),
        _moneyField(overstay, 'Kazna za prekoračenje (din)'),
        _moneyField(noShow, 'Kazna za neiskorišćenu rezervaciju (din)'),
        _ValidFromPicker(onChanged: (t) => validFrom = t),
      ],
      onSave: () => _api.createPriceList(
        widget.lot.id,
        pricePerHour: _money(perHour.text),
        minCharge: _money(minCharge.text),
        overstayFine: _money(overstay.text),
        noShowFine: _money(noShow.text),
        validFrom: validFrom,
      ),
    );
    if (saved) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.lot.name)),
      body: FutureBuilder(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _refresh);
          final (spots, prices) = snapshot.data!;
          // vazeci cenovnik = najnoviji koji je vec poceo da vazi
          final now = DateTime.now();
          final current = prices.where((p) => !p.validFrom.isAfter(now)).firstOrNull;

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('${widget.lot.address} · kapacitet ${widget.lot.capacity}',
                    style: const TextStyle(color: AppColors.textMuted)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final st in SpotStatus.values) ...[
                      _CountChip('${spots.where((x) => x.status == st).length}', st.label.toLowerCase(),
                          spotColor(st), spotColor(st).withValues(alpha: 0.1)),
                      if (st != SpotStatus.values.last) const SizedBox(width: 6),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text('Mesta (${spots.length})',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    const Spacer(),
                    const Text('Kliknite na mesto', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  ],
                ),
                const SizedBox(height: 10),
                if (spots.isEmpty)
                  const Text('Na ovoj lokaciji još nema mesta.')
                else
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: GridView.count(
                        crossAxisCount: MediaQuery.sizeOf(context).width > 700 ? 8 : 4,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.05,
                        children: [for (final sp in spots) StaffSpotCell(sp, onTap: () => _spotActions(sp))],
                      ),
                    ),
                  ),
                if (widget.admin) ...[
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, children: [
                    OutlinedButton.icon(
                        onPressed: _addSpot, icon: const Icon(Icons.add), label: const Text('Dodaj mesto')),
                    OutlinedButton.icon(
                        onPressed: _addSpots,
                        icon: const Icon(Icons.playlist_add),
                        label: const Text('Dodaj više mesta')),
                  ]),
                  const SizedBox(height: 24),
                  Row(children: [
                    const Expanded(
                        child: Text('Cenovnik', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                      onPressed: () => _newPriceList(current),
                      icon: const Icon(Icons.price_change_outlined, size: 18),
                      label: const Text('Nova verzija'),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  if (prices.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration:
                          BoxDecoration(color: AppColors.reservedBg, borderRadius: BorderRadius.circular(12)),
                      child: const Text('Lokacija još nema cenovnik – vozači ne mogu da rezervišu dok se ne doda.',
                          style: TextStyle(color: Color(0xFF9A3412))),
                    ),
                  if (current != null) _PriceCard(current, label: 'Važeći cenovnik', highlight: true),
                  for (final p in prices)
                    if (!identical(p, current))
                      _PriceCard(p, label: p.validFrom.isAfter(now) ? 'Budući' : 'Stari'),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

// ISTORIJA SENZORA - kad je senzor na mestu javio zauzeto, a kad slobodno

class SpotHistoryScreen extends StatefulWidget {
  const SpotHistoryScreen({super.key, required this.lot, required this.spot});
  final Lot lot;
  final Spot spot;

  @override
  State<SpotHistoryScreen> createState() => _SpotHistoryScreenState();
}

class _SpotHistoryScreenState extends State<SpotHistoryScreen> with AutoRefresh<SpotHistoryScreen> {
  static const _limit = 50;

  late Future<List<SensorReading>> _readings;

  @override
  void initState() {
    super.initState();
    _readings = _load();
  }

  @override
  Future<void> autoRefresh() => silentRefresh(() => _readings, _load, (f) {
        _readings = f;
      });

  Future<List<SensorReading>> _load() =>
      ParkingApi(context.read<ApiClient>()).readings(widget.spot.id, limit: _limit);

  Future<void> _refresh() async {
    setState(() {
      _readings = _load();
    });
    await _readings;
  }

  static String _day(DateTime t) => formatDate(t) == formatDate(DateTime.now()) ? 'Danas' : formatDate(t);

  static String _duration(Duration d) {
    if (d.inMinutes < 1) return '${d.inSeconds} s';
    if (d.inHours < 1) return '${d.inMinutes} min';
    return '${d.inHours} h ${d.inMinutes % 60} min';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Senzor na mestu ${widget.spot.spotNumber}')),
      body: FutureBuilder(
        future: _readings,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _refresh);
          final list = snapshot.data!;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Text(widget.lot.name, style: const TextStyle(color: AppColors.textMuted)),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: Text('Senzor na ovom mestu još nije javio nijednu promenu.', textAlign: TextAlign.center),
                  ),
                for (var i = 0; i < list.length; i++) ...[
                  // naslov kad pocinje novi dan
                  if (i == 0 || _day(list[i].receivedAt) != _day(list[i - 1].receivedAt))
                    Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 6),
                      child: Text(_day(list[i].receivedAt),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                  // lista ide od najnovijeg, pa je stanje trajalo do prethodnog u listi
                  _ReadingRow(list[i],
                      note: i == 0
                          ? 'Poslednje očitavanje'
                          : 'Trajalo ${_duration(list[i - 1].receivedAt.difference(list[i].receivedAt))}'),
                ],
                if (list.length == _limit)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text('Prikazano je poslednjih $_limit očitavanja.',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// jedno ocitavanje: vreme, zauzeto/slobodno i koliko je trajalo
class _ReadingRow extends StatelessWidget {
  const _ReadingRow(this.reading, {required this.note});
  final SensorReading reading;
  final String note;

  @override
  Widget build(BuildContext context) {
    final occupied = reading.occupied;
    final color = occupied ? AppColors.occupiedText : AppColors.freeText;
    final background = occupied ? AppColors.occupiedBg : AppColors.freeBg;
    final t = reading.receivedAt;
    return Card(
      child: ListTile(
        leading: IconTile(occupied ? Icons.directions_car_filled : Icons.check,
            color: color, background: background, size: 40),
        title: Text(occupied ? 'Zauzeto' : 'Slobodno', style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        subtitle: Text(note),
        // i sekunde, da se vidi kad senzor treperi
        trailing: Text('${formatTime(t)}:${t.second.toString().padLeft(2, '0')}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

// jedna verzija cenovnika
class _PriceCard extends StatelessWidget {
  const _PriceCard(this.p, {required this.label, this.highlight = false});
  final PriceList p;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    Widget row(String l, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l, style: const TextStyle(color: AppColors.textMuted)),
              Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
        );
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: highlight ? AppColors.primary : AppColors.border, width: highlight ? 1.5 : 1),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: highlight
            ? Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
                      StatusPill('od ${formatDate(p.validFrom)}',
                          color: AppColors.primaryDark, background: AppColors.primaryLight),
                    ],
                  ),
                  const SizedBox(height: 6),
                  row('Cena po satu', formatDin(p.pricePerHour)),
                  row('Minimalna naplata', formatDin(p.minCharge)),
                  row('Kazna za prekoračenje', formatDin(p.overstayFine)),
                  row('Kazna za nedolazak', formatDin(p.noShowFine)),
                ],
              )
            : Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${formatDin(p.pricePerHour)}/h · min. ${formatDin(p.minCharge)}',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text('Od ${formatDate(p.validFrom)} ${formatTime(p.validFrom)}',
                            style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                  StatusPill(label, color: AppColors.inactive, background: AppColors.inactiveBg),
                ],
              ),
      ),
    );
  }
}

// izbor od kada vazi novi cenovnik - "odmah" ili izabrani datum i vreme
class _ValidFromPicker extends StatefulWidget {
  const _ValidFromPicker({required this.onChanged});
  final void Function(DateTime?) onChanged;

  @override
  State<_ValidFromPicker> createState() => _ValidFromPickerState();
}

class _ValidFromPickerState extends State<_ValidFromPicker> {
  DateTime? _value;

  Future<void> _pick() async {
    final now = DateTime.now();
    final date = await showDatePicker(
        context: context, initialDate: now, firstDate: now, lastDate: DateTime(now.year + 2));
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now));
    if (time == null) return;
    setState(() => _value = DateTime(date.year, date.month, date.day, time.hour, time.minute));
    widget.onChanged(_value);
  }

  @override
  Widget build(BuildContext context) {
    final v = _value;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event),
      title: const Text('Važi od'),
      subtitle: Text(v == null ? 'odmah' : '${formatDate(v)} ${formatTime(v)}'),
      trailing: v == null
          ? null
          : IconButton(
              tooltip: 'Odmah',
              icon: const Icon(Icons.close),
              onPressed: () {
                setState(() => _value = null);
                widget.onChanged(null);
              },
            ),
      onTap: _pick,
    );
  }
}

// PRETRAGA REZERVACIJA

class ReservationsSearchScreen extends StatefulWidget {
  const ReservationsSearchScreen({super.key});

  @override
  State<ReservationsSearchScreen> createState() => _ReservationsSearchScreenState();
}

class _ReservationsSearchScreenState extends State<ReservationsSearchScreen> with AutoRefresh<ReservationsSearchScreen> {
  List<Lot> _lots = [];
  int? _lotId; // null = sve lokacije
  ReservationStatus? _status; // null = svi statusi
  DateTime? _day; // null = svi dani
  late Future<List<Reservation>> _results;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _results = _search();
    _api.lots().then((lots) {
      if (mounted) setState(() => _lots = lots);
    }).catchError((_) {}); // bez liste lokacija filter samo ostaje "Sve lokacije"
  }

  @override
  Future<void> autoRefresh() => silentRefresh(() => _results, _search, (f) {
        _results = f;
      });

  // izabrani dan - od 00:00 do 00:00 sledeceg dana (po pocetku rezervacije)
  Future<List<Reservation>> _search() {
    final day = _day;
    return _api.searchReservations(
      lotId: _lotId,
      status: _status,
      from: day,
      to: day?.add(const Duration(days: 1)),
    );
  }

  void _reload() {
    setState(() {
      _results = _search();
    });
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1),
    );
    if (d == null) return;
    _day = DateTime(d.year, d.month, d.day);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rezervacije')),
      body: Column(
        children: [
          // FILTERI
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<int?>(
                  value: _lotId,
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Sve lokacije')),
                    for (final l in _lots) DropdownMenuItem(value: l.id, child: Text(l.name)),
                  ],
                  onChanged: (v) {
                    _lotId = v;
                    _reload();
                  },
                ),
                DropdownButton<ReservationStatus?>(
                  value: _status,
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Svi statusi')),
                    for (final s in ReservationStatus.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (v) {
                    _status = v;
                    _reload();
                  },
                ),
                ActionChip(
                  avatar: const Icon(Icons.calendar_today, size: 18),
                  label: Text(_day == null ? 'Svi dani' : formatDate(_day!)),
                  onPressed: _pickDay,
                ),
                if (_day != null)
                  IconButton(
                    tooltip: 'Svi dani',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _day = null;
                      _reload();
                    },
                  ),
              ],
            ),
          ),
          const Divider(),
          // REZULTATI
          Expanded(
            child: FutureBuilder(
              future: _results,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _reload);
                final list = snapshot.data!;
                if (list.isEmpty) return const Center(child: Text('Nema rezervacija za izabrane filtere.'));
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('Pronađeno: ${list.length}', style: const TextStyle(color: AppColors.textMuted)),
                      ),
                      for (final r in list)
                        Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            leading: const IconTile(Icons.confirmation_number_outlined, size: 40),
                            title: Text('${r.lotName} · ${r.spotNumber}',
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text(
                                '${formatDate(r.startAt)} ${formatTime(r.startAt)} – '
                                '${formatDate(r.startAt) == formatDate(r.endAt) ? '' : '${formatDate(r.endAt)} '}'
                                '${formatTime(r.endAt)}\n'
                                '${r.plateNumber} · korisnik #${r.userId}'),
                            isThreeLine: true,
                            trailing: StatusPill(r.status.label,
                                color: reservationStatusColor(r.status),
                                background: reservationStatusColor(r.status).withValues(alpha: 0.12)),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// NEUSPELA PLACANJA - operater zatvara uz napomenu

class FailedPaymentsScreen extends StatefulWidget {
  const FailedPaymentsScreen({super.key});

  @override
  State<FailedPaymentsScreen> createState() => _FailedPaymentsScreenState();
}

class _FailedPaymentsScreenState extends State<FailedPaymentsScreen> with AutoRefresh<FailedPaymentsScreen> {
  late Future<List<Session>> _sessions;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _sessions = _api.searchSessions(SessionStatus.placanjeNeuspesno);
  }

  @override
  Future<void> autoRefresh() => silentRefresh(() => _sessions, () => _api.searchSessions(SessionStatus.placanjeNeuspesno), (f) {
        _sessions = f;
      });

  Future<void> _refresh() async {
    setState(() {
      _sessions = _api.searchSessions(SessionStatus.placanjeNeuspesno);
    });
    await _sessions;
  }

  Future<void> _resolve(Session s) async {
    final note = TextEditingController();
    final saved = await showFormDialog(
      context,
      title: 'Zatvaranje slučaja – mesto ${s.spotNumber}',
      fields: [
        Text('Tablice ${s.plateNumber}, iznos ${formatDin(s.amount ?? 0)}.'),
        TextFormField(
          controller: note,
          decoration: const InputDecoration(
              labelText: 'Napomena', hintText: 'npr. plaćeno gotovinom na kasi'),
          validator: (v) => _required(v, 'Napomena', max: 500),
        ),
      ],
      saveLabel: 'Zatvori slučaj',
      onSave: () => _api.resolveSession(s.id, note.text),
    );
    if (saved) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Neuspešna plaćanja')),
      body: FutureBuilder(
        future: _sessions,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _refresh);
          final list = snapshot.data!;
          if (list.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle_outline, size: 48, color: AppColors.free),
                  SizedBox(height: 12),
                  Text('Nema neuspešnih plaćanja.', style: TextStyle(color: AppColors.textMuted)),
                ],
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Text(list.length == 1 ? '1 plaćanje čeka razrešenje' : '${list.length} plaćanja čeka razrešenje',
                    style: const TextStyle(color: AppColors.textMuted)),
                const SizedBox(height: 8),
                for (final s in list)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const IconTile(Icons.credit_card_off,
                                  color: AppColors.occupiedText, background: AppColors.occupiedBg, size: 40),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(s.plateNumber,
                                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                    Text('${s.lotName} · ${s.spotNumber}',
                                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                                  ],
                                ),
                              ),
                              Text(formatDin(s.amount ?? 0),
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                              'Parkirano ${formatDate(s.startedAt)} ${formatTime(s.startedAt)}'
                              '${s.endedAt != null ? ' – ${formatTime(s.endedAt!)}' : ''}',
                              style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                              icon: const Icon(Icons.task_alt, size: 20),
                              label: const Text('Označi kao razrešeno'),
                              onPressed: () => _resolve(s),
                            ),
                          ),
                        ],
                      ),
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

// KAZNE - operater pregleda kazne i ponistava neosnovane uz obrazlozenje

class PenaltiesScreen extends StatefulWidget {
  const PenaltiesScreen({super.key});

  @override
  State<PenaltiesScreen> createState() => _PenaltiesScreenState();
}

class _PenaltiesScreenState extends State<PenaltiesScreen> with AutoRefresh<PenaltiesScreen> {
  PenaltyStatus _status = PenaltyStatus.neplacena;
  late Future<List<Penalty>> _penalties;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _penalties = _api.searchPenalties(_status);
  }

  @override
  Future<void> autoRefresh() => silentRefresh(() => _penalties, () => _api.searchPenalties(_status), (f) {
        _penalties = f;
      });

  Future<void> _refresh() async {
    setState(() {
      _penalties = _api.searchPenalties(_status);
    });
    await _penalties;
  }

  Future<void> _void(Penalty p) async {
    final reason = TextEditingController();
    final saved = await showFormDialog(
      context,
      title: 'Poništavanje kazne',
      fields: [
        Text('${p.typeLabel}, ${formatDin(p.amount)}\n'
            '${p.lotName} – mesto ${p.spotNumber}, tablice ${p.plateNumber}'),
        TextFormField(
          controller: reason,
          decoration: const InputDecoration(
              labelText: 'Obrazloženje', hintText: 'npr. kvar senzora, vozač je bio na mestu'),
          validator: (v) => _required(v, 'Obrazloženje', max: 500),
        ),
      ],
      saveLabel: 'Poništi kaznu',
      onSave: () => _api.voidPenalty(p.id, reason.text),
    );
    if (saved) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kazne')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                for (final st in PenaltyStatus.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(switch (st) {
                        PenaltyStatus.neplacena => 'Neplaćene',
                        PenaltyStatus.placena => 'Plaćene',
                        PenaltyStatus.ponistena => 'Poništene',
                      }),
                      selected: st == _status,
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        color: st == _status ? Colors.white : AppColors.text,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) {
                        _status = st;
                        _refresh();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder(
              future: _penalties,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _refresh);
                final list = snapshot.data!;
                if (list.isEmpty) {
                  return const Center(
                      child: Text('Nema kazni sa ovim statusom.', style: TextStyle(color: AppColors.textMuted)));
                }
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final p in list) _PenaltyCard(p, onVoid: () => _void(p)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PenaltyCard extends StatelessWidget {
  const _PenaltyCard(this.p, {required this.onVoid});
  final Penalty p;
  final VoidCallback onVoid;

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color bg) = switch (p.status) {
      PenaltyStatus.neplacena => (AppColors.reserved, AppColors.reservedBg),
      PenaltyStatus.placena => (AppColors.freeText, AppColors.freeBg),
      PenaltyStatus.ponistena => (AppColors.inactive, AppColors.inactiveBg),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconTile(Icons.warning_amber, color: AppColors.reserved, background: AppColors.reservedBg, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.plateNumber, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      Text(p.typeLabel, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ],
                  ),
                ),
                Text(formatDin(p.amount), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                      '${p.lotName} · ${p.spotNumber} · ${formatDate(p.createdAt)}'
                      '${p.reason != null ? '\nObrazloženje: ${p.reason}' : ''}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                ),
                StatusPill(p.status.label, color: fg, background: bg),
                if (p.status == PenaltyStatus.neplacena) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.occupiedText,
                      side: const BorderSide(color: Color(0xFFFCA5A5), width: 1.5),
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: onVoid,
                    child: const Text('Poništi'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// TIPOVI PRETPLATA - admin dodaje, menja i povlaci iz ponude

class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> with AutoRefresh<PlansScreen> {
  late Future<(List<SubscriptionPlan>, List<Lot>)> _data;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  @override
  Future<void> autoRefresh() => silentRefresh(() => _data, _load, (f) {
        _data = f;
      });

  Future<(List<SubscriptionPlan>, List<Lot>)> _load() async =>
      (await _api.plans(includeInactive: true), await _api.lots());

  Future<void> _refresh() async {
    setState(() {
      _data = _load();
    });
    await _data;
  }

  // novi tip ili izmena postojeceg
  Future<void> _edit(List<Lot> lots, [SubscriptionPlan? plan]) async {
    if (lots.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Prvo napravite bar jednu lokaciju.')));
      return;
    }
    var lotId = plan?.lotId ?? lots.first.id;
    final name = TextEditingController(text: plan?.name);
    final days = TextEditingController(text: (plan?.durationDays ?? 30).toString());
    final price = TextEditingController(text: plan?.price.toString());
    final saved = await showFormDialog(
      context,
      title: plan == null ? 'Novi tip pretplate' : 'Izmena tipa pretplate',
      fields: [
        DropdownButtonFormField<int>(
          value: lots.any((l) => l.id == lotId) ? lotId : null,
          decoration: const InputDecoration(labelText: 'Lokacija'),
          items: [for (final l in lots) DropdownMenuItem(value: l.id, child: Text(l.name))],
          onChanged: (v) => lotId = v!,
          validator: (v) => v == null ? 'Izaberite lokaciju.' : null,
        ),
        TextFormField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Naziv', hintText: 'npr. Mesečna – Centar'),
          validator: (v) => _required(v, 'Naziv', max: 100),
        ),
        TextFormField(
          controller: days,
          decoration: const InputDecoration(labelText: 'Trajanje (dana)'),
          keyboardType: TextInputType.number,
          validator: (v) => _intInRange(v, 1, 366),
        ),
        _moneyField(price, 'Cena (din)'),
      ],
      onSave: () => _api.savePlan(
        id: plan?.id,
        lotId: lotId,
        name: name.text,
        durationDays: int.parse(days.text.trim()),
        price: _money(price.text),
        active: plan?.active ?? true,
      ),
    );
    if (saved) _refresh();
  }

  // povlacenje iz ponude / vracanje u ponudu (vec kupljene pretplate i dalje vaze)
  Future<void> _toggleActive(SubscriptionPlan p) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.savePlan(
          id: p.id,
          lotId: p.lotId,
          name: p.name,
          durationDays: p.durationDays,
          price: p.price,
          active: !p.active);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _data,
      builder: (context, snapshot) {
        final ready = snapshot.hasData;
        return Scaffold(
          appBar: AppBar(title: const Text('Pretplate')),
          floatingActionButton: ready
              ? FloatingActionButton.extended(
                  onPressed: () => _edit(snapshot.data!.$2),
                  icon: const Icon(Icons.add),
                  label: const Text('Novi tip pretplate'),
                )
              : null,
          body: () {
            if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _refresh);
            final (plans, lots) = snapshot.data!;
            if (plans.isEmpty) return const Center(child: Text('Još nema nijednog tipa pretplate.'));
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  const Text('Tipovi pretplate u ponudi vozačima',
                      style: TextStyle(color: AppColors.textMuted)),
                  const SizedBox(height: 8),
                  for (final p in plans)
                    Card(
                      color: p.active ? null : AppColors.inactiveBg,
                      child: ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                        leading: IconTile(Icons.card_membership,
                            color: p.active ? AppColors.primary : AppColors.inactive,
                            background: p.active ? AppColors.primaryLight : Colors.white),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            if (!p.active) ...[
                              const SizedBox(width: 8),
                              const StatusPill('Nije u ponudi', color: AppColors.inactive, background: Colors.white),
                            ],
                          ],
                        ),
                        subtitle: Text('${p.lotName} · ${p.durationDays} dana'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(formatDin(p.price), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            PopupMenuButton<String>(
                          onSelected: (v) => v == 'edit' ? _edit(lots, p) : _toggleActive(p),
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: 'edit', child: Text('Izmeni')),
                            PopupMenuItem(
                                value: 'toggle',
                                child: Text(p.active ? 'Povuci iz ponude' : 'Vrati u ponudu')),
                          ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          }(),
        );
      },
    );
  }
}

// NALOZI I ULOGE - admin menja ulogu korisnika

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> with AutoRefresh<UsersScreen> {
  late Future<List<User>> _users;
  String _query = '';
  UserRole? _role; // null = svi

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _users = _api.users();
  }

  @override
  Future<void> autoRefresh() => silentRefresh(() => _users, _api.users, (f) {
        _users = f;
      });

  Future<void> _refresh() async {
    setState(() {
      _users = _api.users();
    });
    await _users;
  }

  Future<void> _changeRole(User u, UserRole role) async {
    if (role == u.role) return;
    final ok = await confirm(
        context, 'Promena uloge', '${u.name} (${u.email}): ${u.role.label} → ${role.label}?',
        yes: 'Promeni');
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.changeRole(u.id, role);
      messenger.showSnackBar(SnackBar(content: Text('${u.name} je sada ${role.label.toLowerCase()}.')));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    _refresh();
  }

  // popup za izbor nove uloge
  void _roleSheet(User u) {
    var selected = u.role;
    showCenteredPopup(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: _Avatar(u),
                  title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(u.email),
                ),
                const SizedBox(height: 8),
                const Text('Uloga', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                const SizedBox(height: 6),
                SegmentedButton<UserRole>(
                  showSelectedIcon: false,
                  segments: [for (final r in UserRole.values) ButtonSegment(value: r, label: Text(r.label))],
                  selected: {selected},
                  onSelectionChanged: (v) => setSheet(() => selected = v.first),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: selected == u.role
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _changeRole(u, selected);
                        },
                  child: const Text('Sačuvaj promenu'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = context.read<AuthProvider>().user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Korisnici i uloge')),
      body: FutureBuilder(
        future: _users,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _refresh);
          final all = snapshot.data!;
          final q = _query.trim().toLowerCase();
          final list = all
              .where((u) => _role == null || u.role == _role)
              .where((u) => q.isEmpty || u.name.toLowerCase().contains(q) || u.email.toLowerCase().contains(q))
              .toList();
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Text('Ukupno naloga: ${all.length}. Novi korisnici se registruju kao vozači.',
                    style: const TextStyle(color: AppColors.textMuted)),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    hintText: 'Pretraži po imenu ili e-mailu',
                    prefixIcon: Icon(Icons.search),
                    fillColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final r in <UserRole?>[null, ...UserRole.values])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(switch (r) {
                              null => 'Svi',
                              UserRole.vozac => 'Vozači',
                              UserRole.operater => 'Operateri',
                              UserRole.administrator => 'Admini',
                            }),
                            selected: r == _role,
                            showCheckmark: false,
                            labelStyle: TextStyle(
                              color: r == _role ? Colors.white : AppColors.text,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) => setState(() => _role = r),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Nema korisnika za ovu pretragu.',
                        textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted)),
                  ),
                if (list.isNotEmpty)
                  Card(
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < list.length; i++) ...[
                          if (i > 0) const Divider(indent: 16, endIndent: 16),
                          ListTile(
                            leading: _Avatar(list[i]),
                            title: Text(list[i].name + (list[i].id == me.id ? ' (vi)' : ''),
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(list[i].email),
                            trailing: _RolePill(list[i].role),
                            // admin ne moze sam sebi da promeni ulogu
                            onTap: list[i].id == me.id ? null : () => _roleSheet(list[i]),
                          ),
                        ],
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

// boje uloga
(Color, Color) _roleColors(UserRole r) => switch (r) {
      UserRole.vozac => (AppColors.primaryDark, AppColors.primaryLight),
      UserRole.operater => (AppColors.freeText, AppColors.freeBg),
      UserRole.administrator => (const Color(0xFF7E22CE), const Color(0xFFF3E8FF)),
    };

class _RolePill extends StatelessWidget {
  const _RolePill(this.role);
  final UserRole role;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = _roleColors(role);
    return StatusPill(role.label, color: fg, background: bg);
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.user);
  final User user;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = _roleColors(user.role);
    final initials = user.name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2)
        .map((p) => p[0].toUpperCase()).join();
    return CircleAvatar(
      backgroundColor: bg,
      child: Text(initials.isEmpty ? '?' : initials,
          style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 14)),
    );
  }
}

// ZAJEDNICKO - dijalog sa formom

Future<bool> showFormDialog(
  BuildContext context, {
  required String title,
  required List<Widget> fields,
  required Future<void> Function() onSave,
  String saveLabel = 'Sačuvaj',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _FormDialog(title: title, fields: fields, onSave: onSave, saveLabel: saveLabel),
  );
  return result == true;
}

class _FormDialog extends StatefulWidget {
  const _FormDialog(
      {required this.title, required this.fields, required this.onSave, required this.saveLabel});
  final String title;
  final List<Widget> fields;
  final Future<void> Function() onSave;
  final String saveLabel;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave();
      if (mounted) Navigator.pop(context, true);
      return;
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final f in widget.fields)
                  Padding(padding: const EdgeInsets.only(bottom: 12), child: f),
                if (_error != null)
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context, false),
            child: const Text('Otkaži')),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(widget.saveLabel),
        ),
      ],
    );
  }
}

// ZAJEDNICKO - provere polja

String? _required(String? v, String label, {required int max}) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return '$label je obavezan.';
  if (t.length > max) return '$label može imati najviše $max znakova.';
  return null;
}

String? _intInRange(String? v, int min, int max) {
  final n = int.tryParse((v ?? '').trim());
  if (n == null || n < min || n > max) return 'Unesite ceo broj od $min do $max.';
  return null;
}

String? _spotNumber(String? v) => RegExp(r'^[A-Za-z0-9-]{1,20}$').hasMatch((v ?? '').trim())
    ? null
    : 'Oznaka sme da sadrži slova, brojeve i crticu (do 20).';

// iznos u dinarima: prihvata i zarez i tacku, najvise 2 decimale
double _money(String v) => double.parse(v.trim().replaceAll(',', '.'));

Widget _moneyField(TextEditingController c, String label) => TextFormField(
      controller: c,
      decoration: InputDecoration(labelText: label),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: (v) {
        final t = (v ?? '').trim().replaceAll(',', '.');
        if (!RegExp(r'^\d{1,8}(\.\d{1,2})?$').hasMatch(t)) {
          return 'Unesite iznos, npr. 100 ili 99,50.';
        }
        return null;
      },
    );

