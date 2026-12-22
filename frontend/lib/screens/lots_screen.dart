import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../auth.dart';
import '../auto_refresh.dart';
import '../parking.dart';
import '../theme.dart';
import 'reservation_screens.dart';

// MAPA - pocetni ekran vozaca

// centar Kragujevca
const kragujevac = LatLng(44.0128, 20.9114);

// koliko parkinga se nudi u pretrazi
const _suggestionCount = 6;

// pozicija parkinga na mapi
// backend vraca latitude/longitude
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

class _MapScreenState extends State<MapScreen> with AutoRefresh<MapScreen> {
  final _map = MapController();
  List<Lot>? _all; // svi parkinzi
  Object? _error;
  Lot? _selected;
  String _query = '';
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode(); // dok je pretraga u fokusu, ispod nje su ponudjeni parkinzi

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() => setState(() {}));
    _fetch();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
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
      if (!mounted) return;
      setState(() {
        _error = e;
        if (e is ApiException && e.statusCode == 401) _all = null; // prijava je istekla
      });
    }
  }

  @override
  Future<void> autoRefresh() => _fetch();

  void _select(Lot lot) {
    _searchFocus.unfocus();
    setState(() => _selected = lot);
    _map.move(lotPosition(lot), 15.5);
  }

  // predlozi ispod pretrage
  // bez teksta - parkinzi najblizi centru grada
  // sa tekstom - parkinzi ciji naziv ili adresa odgovaraju pretrazi
  List<Lot> _suggestions(List<Lot> matching) {
    const distance = Distance();
    final sorted = [...matching]
      ..sort((a, b) => distance(kragujevac, lotPosition(a)).compareTo(distance(kragujevac, lotPosition(b))));
    return sorted.take(_suggestionCount).toList();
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
                  onTap: (_, __) {
                    _searchFocus.unfocus();
                    setState(() => _selected = null);
                  },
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
                          width: 64,
                          height: 72,
                          alignment: Alignment.topCenter, // donji kraj stapica je na samoj lokaciji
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
                          controller: _searchCtrl,
                          focusNode: _searchFocus,
                          textInputAction: TextInputAction.search,
                          onChanged: (v) => setState(() {
                            _query = v;
                            _selected = null;
                          }),
                          onSubmitted: (_) {
                            final found = _suggestions(lots);
                            if (found.isNotEmpty) _select(found.first);
                          },
                          decoration: InputDecoration(
                            hintText: 'Pretraži parking ili adresu',
                            prefixIcon: const Icon(Icons.search, color: AppColors.primary),
                            suffixIcon: _query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Obriši pretragu',
                                    icon: const Icon(Icons.close),
                                    onPressed: () => setState(() {
                                      _searchCtrl.clear();
                                      _query = '';
                                    }),
                                  ),
                            fillColor: Colors.white,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                            enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      // TextFieldTapRegion: klik na predlog se racuna kao klik u pretragu,
                      // pa se lista ne zatvori pre nego sto se parking izabere
                      if (_searchFocus.hasFocus)
                        TextFieldTapRegion(
                          child: _SuggestionList(
                            title: _query.trim().isEmpty ? 'Predloženi parkinzi' : 'Rezultati pretrage',
                            lots: _suggestions(lots),
                            onSelect: _select,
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

              if (lots.isEmpty && !_searchFocus.hasFocus)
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

// pin na mapi u obliku crvenog pina: krug sa slovom P na stapicu,
// znacka u uglu pokazuje broj slobodnih mesta (sivi pin = parking je pun)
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
            ? AppColors.occupiedText
            : AppColors.occupied;
    final size = selected ? 40.0 : 34.0;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: [
                  if (selected) BoxShadow(color: color.withValues(alpha: 0.35), spreadRadius: 6),
                  const BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 3)),
                ],
              ),
              child: Text('P',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: selected ? 18 : 15)),
            ),
            Positioned(
              right: -12,
              top: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: color, width: 1.5),
                ),
                child: Text(full ? 'Puno' : '${lot.freeSpots}',
                    style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
        // stapic pina
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(2)),
          ),
        ),
        // senka na zemlji, tacno na lokaciji parkinga
        Container(
          width: 12,
          height: 4,
          decoration: const BoxDecoration(
            color: Colors.black26,
            borderRadius: BorderRadius.all(Radius.elliptical(6, 2)),
          ),
        ),
      ],
    );
  }
}

// lista ponudjenih parkinga ispod pretrage
// klikom se bira parking i otvara karticu za rezervaciju
class _SuggestionList extends StatelessWidget {
  const _SuggestionList({required this.title, required this.lots, required this.onSelect});
  final String title;
  final List<Lot> lots;
  final ValueChanged<Lot> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        elevation: 6,
        shadowColor: Colors.black26,
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
          child: lots.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Nema parkinga za ovu pretragu.', textAlign: TextAlign.center),
                )
              : ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                      child: Text(title,
                          style: const TextStyle(
                              color: AppColors.textMuted, fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                    for (final lot in lots)
                      ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundColor: lot.freeSpots == 0 ? AppColors.inactive : AppColors.occupied,
                          child: const Text('P',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                        ),
                        title: Text(lot.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(lot.address),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(lot.freeSpots == 0 ? 'Puno' : '${lot.freeSpots} slobodno',
                                style: TextStyle(
                                    color: lot.freeSpots == 0 ? AppColors.inactive : AppColors.freeText,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12)),
                            if (lot.pricePerHour != null)
                              Text('${formatDin(lot.pricePerHour!)}/h',
                                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                          ],
                        ),
                        onTap: () => onSelect(lot),
                      ),
                  ],
                ),
        ),
      ),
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

class _LotsScreenState extends State<LotsScreen> with AutoRefresh<LotsScreen> {
  late Future<List<Lot>> _lots;

  @override
  void initState() {
    super.initState();
    _lots = _load();
  }

  @override
  Future<void> autoRefresh() => silentRefresh(() => _lots, _load, (f) {
        _lots = f;
      });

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
          if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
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

class _LotDetailScreenState extends State<LotDetailScreen> with AutoRefresh<LotDetailScreen> {
  late Future<(List<Spot>, PriceList?)> _data;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  @override
  Future<void> autoRefresh() => silentRefresh(() => _data, _load, (f) {
        _data = f;
      });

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
          if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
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
