import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../auth.dart';
import '../parking.dart';
import '../theme.dart';
import 'reservation_screens.dart';

// MAPA - pocetni ekran vozaca

// centar Kragujevca
const kragujevac = LatLng(44.0128, 20.9114);

// pozicija parkinga na mapi
// PRIVREMENO: dok backend ne vraca latitude/longitude, parking se crta
// pored centra grada (pomeraj zavisi od id-ja, da se pinovi ne preklapaju)
LatLng lotPosition(Lot lot) {
  if (lot.latitude != null && lot.longitude != null) {
    return LatLng(lot.latitude!, lot.longitude!);
  }
  const offsets = [
    (0.0, 0.0), (0.004, -0.007), (-0.004, 0.006), (0.006, 0.006),
    (-0.005, -0.005), (0.001, 0.011), (-0.008, 0.001), (0.008, -0.001),
  ];
  final (dLat, dLng) = offsets[lot.id % offsets.length];
  return LatLng(kragujevac.latitude + dLat, kragujevac.longitude + dLng);
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  List<Lot>? _all; // svi parkinzi
  Object? _error;
  Lot? _selected;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  // ucitava parkinge
  Future<void> _fetch() async {
    try {
      final lots = await ParkingApi(context.read<ApiClient>()).lots();
      if (!mounted) return;
      setState(() {
        _all = lots;
        _error = null;
        final id = _selected?.id;
        _selected = id == null ? null : lots.where((l) => l.id == id).firstOrNull;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _select(Lot lot) {
    setState(() => _selected = lot);
    _map.move(lotPosition(lot), 15.5);
  }

  bool _matches(Lot lot) {
    final q = _query.trim().toLowerCase();
    return q.isEmpty || lot.name.toLowerCase().contains(q) || lot.address.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Builder(
        builder: (context) {
          if (_all == null && _error == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_all == null) {
            return SafeArea(
              child: ErrorView(_error!, onRetry: () {
                setState(() => _error = null);
                _fetch();
              }),
            );
          }
          final lots = _all!.where(_matches).toList();

          return Stack(
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: kragujevac,
                  initialZoom: 14.5,
                  onTap: (_, __) => setState(() => _selected = null),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.smartpark.smartpark_app',
                  ),
                  MarkerLayer(
                    markers: [
                      for (final lot in lots)
                        Marker(
                          point: lotPosition(lot),
                          width: 96,
                          height: 54,
                          alignment: Alignment.topCenter, // vrh pina je iznad tacke
                          child: GestureDetector(
                            onTap: () => _select(lot),
                            child: _LotPin(lot, selected: _selected?.id == lot.id),
                          ),
                        ),
                    ],
                  ),
                  SimpleAttributionWidget(
                    source: const Text('OpenStreetMap'),
                    alignment: Alignment.bottomLeft,
                  ),
                ],
              ),

              // naslov i pretraga
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Pronađi parking',
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.text)),
                      const SizedBox(height: 10),
                      Material(
                        elevation: 6,
                        shadowColor: Colors.black26,
                        borderRadius: BorderRadius.circular(16),
                        child: TextField(
                          onChanged: (v) => setState(() {
                            _query = v;
                            _selected = null;
                          }),
                          decoration: InputDecoration(
                            hintText: 'Pretraži parking ili adresu',
                            prefixIcon: const Icon(Icons.search, color: AppColors.primary),
                            fillColor: Colors.white,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                            enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // dugme: vrati mapu na centar grada
              Positioned(
                right: 16,
                bottom: _selected == null ? 24 : 330,
                child: FloatingActionButton.small(
                  heroTag: 'centar',
                  tooltip: 'Centar grada',
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.text,
                  onPressed: () => _map.move(kragujevac, 14.5),
                  child: const Icon(Icons.my_location),
                ),
              ),

              if (lots.isEmpty)
                const Positioned(
                  left: 16,
                  right: 16,
                  bottom: 24,
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Nema parkinga za ovu pretragu.', textAlign: TextAlign.center),
                    ),
                  ),
                ),

              // kartica izabranog parkinga
              if (_selected != null)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: _LotSheet(
                    lot: _selected!,
                    onChanged: _fetch,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// pin na mapi "P" + broj slobodnih mesta
class _LotPin extends StatelessWidget {
  const _LotPin(this.lot, {required this.selected});
  final Lot lot;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final full = lot.freeSpots == 0;
    final color = full
        ? AppColors.inactive
        : selected
            ? AppColors.primaryDark
            : AppColors.primary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(5, 5, 11, 5),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              if (selected) BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), spreadRadius: 5),
              const BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 3)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Text('P', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13)),
              ),
              const SizedBox(width: 6),
              Text(full ? 'Puno' : '${lot.freeSpots}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
            ],
          ),
        ),
        Transform.translate(
          offset: const Offset(0, -5),
          child: Transform.rotate(
            angle: 0.785398, // 45 stepeni - "repic" pina
            child: Container(width: 10, height: 10, color: color),
          ),
        ),
      ],
    );
  }
}

// kartica odozdo - naziv, cena, popunjenost, dugme za rezervaciju
class _LotSheet extends StatefulWidget {
  const _LotSheet({required this.lot, required this.onChanged});
  final Lot lot;
  final VoidCallback onChanged; // poziva se posle povratka sa detalja ili rezervacije

  @override
  State<_LotSheet> createState() => _LotSheetState();
}

class _LotSheetState extends State<_LotSheet> {
  late Future<PriceList?> _price;

  @override
  void initState() {
    super.initState();
    _price = ParkingApi(context.read<ApiClient>()).priceList(widget.lot.id);
  }

  @override
  void didUpdateWidget(covariant _LotSheet old) {
    super.didUpdateWidget(old);
    if (old.lot.id != widget.lot.id) {
      _price = ParkingApi(context.read<ApiClient>()).priceList(widget.lot.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lot = widget.lot;
    final total = lot.totalSpots == 0 ? 1 : lot.totalSpots;
    final freeShare = lot.freeSpots / total;

    return Card(
      elevation: 8,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: FutureBuilder(
          future: _price,
          builder: (context, snapshot) {
            final loading = snapshot.connectionState != ConnectionState.done;
            final price = snapshot.data;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: AppColors.primaryLight, borderRadius: BorderRadius.circular(16)),
                      child: const Text('P',
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.primary)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(lot.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(lot.address, style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          loading ? '…' : price == null ? '—' : formatDin(price.pricePerHour),
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.primaryDark),
                        ),
                        const Text('po satu', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${lot.freeSpots} slobodnih od ${lot.totalSpots}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${(freeShare * 100).round()}% slobodno',
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: freeShare,
                    minHeight: 8,
                    backgroundColor: AppColors.border,
                    color: AppColors.free,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _StatBox('${lot.freeSpots}', 'Slobodno', AppColors.freeText, AppColors.freeBg),
                    const SizedBox(width: 8),
                    _StatBox('${lot.reservedSpots}', 'Rezervisano', AppColors.reserved, AppColors.reservedBg),
                    const SizedBox(width: 8),
                    _StatBox('${lot.occupiedSpots}', 'Zauzeto', AppColors.occupiedText, AppColors.occupiedBg),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: () async {
                        await Navigator.push(
                            context, MaterialPageRoute(builder: (_) => LotDetailScreen(lot: lot)));
                        widget.onChanged();
                      },
                      child: const Text('Detalji'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        // rezervacija je moguca samo ako ima slobodnih mesta i cenovnik
                        onPressed: loading || price == null || lot.freeSpots == 0
                            ? null
                            : () async {
                                await Navigator.push(context,
                                    MaterialPageRoute(builder: (_) => NewReservationScreen(lot: lot)));
                                widget.onChanged(); // uvek osvezi (rezervacija, otkazivanje...)
                              },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(price == null && !loading ? 'Nema cenovnika' : 'Izaberi mesto'),
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox(this.value, this.label, this.color, this.background);
  final String value;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color)),
              Text(label, style: TextStyle(fontSize: 12, color: color)),
            ],
          ),
        ),
      );
}

// LISTA LOKACIJA

class LotsScreen extends StatefulWidget {
  const LotsScreen({super.key});

  @override
  State<LotsScreen> createState() => _LotsScreenState();
}

class _LotsScreenState extends State<LotsScreen> {
  late Future<List<Lot>> _lots;

  @override
  void initState() {
    super.initState();
    _lots = _load();
  }

  Future<List<Lot>> _load() => ParkingApi(context.read<ApiClient>()).lots();

  Future<void> _refresh() async {
    setState(() {
      _lots = _load();
    });
    await _lots;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lokacije')),
      body: FutureBuilder(
        future: _lots,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorView(snapshot.error!, onRetry: _refresh);
          }
          final lots = snapshot.data!;
          if (lots.isEmpty) {
            return const Center(child: Text('Još nema nijedne lokacije.'));
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [for (final lot in lots) _LotCard(lot)],
            ),
          );
        },
      ),
    );
  }
}

class _LotCard extends StatelessWidget {
  const _LotCard(this.lot);
  final Lot lot;

  @override
  Widget build(BuildContext context) {
    final hasFree = lot.freeSpots > 0;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: const Icon(Icons.local_parking, size: 36),
        title: Text(lot.name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('${lot.address}\n'
            'Slobodnih mesta: ${lot.freeSpots} od ${lot.totalSpots}'),
        isThreeLine: true,
        trailing: Text('${lot.freeSpots}',
            style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: hasFree ? Colors.green : Colors.red)),
        onTap: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => LotDetailScreen(lot: lot))),
      ),
    );
  }
}

// DETALJI LOKACIJE
// mesta sa statusom + cenovnik

class LotDetailScreen extends StatefulWidget {
  const LotDetailScreen({super.key, required this.lot});
  final Lot lot;

  @override
  State<LotDetailScreen> createState() => _LotDetailScreenState();
}

class _LotDetailScreenState extends State<LotDetailScreen> {
  late Future<(List<Spot>, PriceList?)> _data;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  // ucitava mesta i cenovnik lokacije
  Future<(List<Spot>, PriceList?)> _load() async {
    final api = ParkingApi(context.read<ApiClient>());
    final spots = await api.spots(widget.lot.id);
    final priceList = await api.priceList(widget.lot.id);
    return (spots, priceList);
  }

  Future<void> _refresh() async {
    setState(() {
      _data = _load();
    });
    await _data;
  }

  @override
  Widget build(BuildContext context) {
    final isDriver = context.watch<AuthProvider>().user?.role == UserRole.vozac;
    return Scaffold(
      appBar: AppBar(title: Text(widget.lot.name)),
      body: FutureBuilder(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorView(snapshot.error!, onRetry: _refresh);
          }
          final (spots, priceList) = snapshot.data!;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(widget.lot.address),
                const SizedBox(height: 16),
                _PriceCard(priceList),
                // rezervise samo vozac i samo ako lokacija ima cenovnik
                if (isDriver && priceList != null) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    icon: const Icon(Icons.event_available),
                    label: const Text('Rezerviši mesto'),
                    onPressed: () async {
                      final done = await Navigator.push<bool>(context,
                          MaterialPageRoute(
                              builder: (_) => NewReservationScreen(lot: widget.lot)));
                      if (done == true) _refresh(); // osvezi statuse mesta
                    },
                  ),
                ],
                const SizedBox(height: 24),
                Text('Mesta (${spots.length})',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                const SpotLegend(),
                const SizedBox(height: 12),
                if (spots.isEmpty)
                  const Text('Na ovoj lokaciji još nema mesta.')
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final s in spots) _SpotTile(s)],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard(this.priceList);
  final PriceList? priceList;

  @override
  Widget build(BuildContext context) {
    final p = priceList;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: p == null
            ? const Text('Cenovnik za ovu lokaciju još nije definisan.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Cenovnik', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text('Cena po satu: ${formatDin(p.pricePerHour)}'),
                  Text('Minimalna naplata: ${formatDin(p.minCharge)}'),
                  Text('Kazna za prekoračenje: ${formatDin(p.overstayFine)}'),
                  Text('Kazna za neiskorišćenu rezervaciju: ${formatDin(p.noShowFine)}'),
                ],
              ),
      ),
    );
  }
}

// boja mesta na osnovu statusa
Color spotColor(SpotStatus s) => switch (s) {
      SpotStatus.slobodno => AppColors.free,
      SpotStatus.rezervisano => AppColors.reserved,
      SpotStatus.zauzeto => AppColors.occupied,
      SpotStatus.vanUpotrebe => AppColors.inactive,
    };

class _SpotTile extends StatelessWidget {
  const _SpotTile(this.spot);
  final Spot spot;

  @override
  Widget build(BuildContext context) {
    final reason = spot.outOfServiceReason;
    return InkWell(
      // klik prikazuje status mesta
      onTap: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Mesto ${spot.spotNumber}: ${spot.status.label}'
            '${reason != null ? ' – $reason' : ''}'),
      )),
      child: Container(
        width: 64,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: spotColor(spot.status),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(spot.spotNumber,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }
}

class SpotLegend extends StatelessWidget {
  const SpotLegend();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      children: [
        for (final s in SpotStatus.values)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 12, height: 12, color: spotColor(s)),
            const SizedBox(width: 4),
            Text(s.label),
          ]),
      ],
    );
  }
}

// GRESKA

// prikazuje poruku greske i dugme "Pokušaj ponovo"
// aako je sesija istekla nudi ponovnu prijavu
class ErrorView extends StatelessWidget {
  const ErrorView(this.error, {super.key, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final expired = error is ApiException && (error as ApiException).statusCode == 401;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 12),
            Text(error is ApiException ? error.toString() : 'Neočekivana greška.',
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (expired)
              FilledButton(
                onPressed: () {
                  final auth = context.read<AuthProvider>();
                  Navigator.popUntil(context, (route) => route.isFirst);
                  auth.logout();
                },
                child: const Text('Prijavi se ponovo'),
              )
            else
              FilledButton(onPressed: onRetry, child: const Text('Pokušaj ponovo')),
          ],
        ),
      ),
    );
  }
}
