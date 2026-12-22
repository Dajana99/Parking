import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../auto_refresh.dart';
import '../parking.dart';
import '../theme.dart';
import 'lots_screen.dart';

// NOVA REZERVACIJA - izbor termina i mesta

class NewReservationScreen extends StatefulWidget {
  const NewReservationScreen({super.key, required this.lot});
  final Lot lot;

  @override
  State<NewReservationScreen> createState() => _NewReservationScreenState();
}

class _NewReservationScreenState extends State<NewReservationScreen> with AutoRefresh<NewReservationScreen> {
  static const _durations = [30, 60, 90, 120, 180, 240, 480, 720, 1440];

  final _formKey = GlobalKey<FormState>();
  final _plate = TextEditingController();

  late DateTime _start = _now();
  // pocetak se uzima u trenutku klika na Rezervisi
  bool _asap = true;
  int _minutes = 60;
  DateTime get _end => _start.add(Duration(minutes: _minutes));

  List<Spot>? _spots; // mesta sa availableInInterval za izabrani termin
  bool _loadingSpots = true;
  int? _selectedSpotId;
  PriceList? _price; // za procenu cene
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchSpots();
    ParkingApi(context.read<ApiClient>()).priceList(widget.lot.id).then((p) {
      if (mounted) setState(() => _price = p);
    }).catchError((_) => null); // bez cenovnika nema procene, ostalo radi
  }

  @override
  void dispose() {
    _plate.dispose();
    super.dispose();
  }

  // podrazumevani pocetak
  static DateTime _now() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, now.hour, now.minute);
  }

  // dugme "Odmah" - pocetak je trenutno vreme
  void _startNow() {
    _asap = true;
    _start = _now();
    _loadSpots();
  }

  // poziva se kada se promeni termin
  void _loadSpots() {
    setState(() {
      _loadingSpots = true;
      _selectedSpotId = null;
      _error = null;
    });
    _fetchSpots();
  }

  // proveravamo koja su mesta slobodna u terminu
  Future<void> _fetchSpots() async {
    List<Spot>? spots;
    String? error;
    try {
      spots = await ParkingApi(context.read<ApiClient>())
          .spots(widget.lot.id, from: _start, to: _end);
    } on ApiException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setState(() {
      _spots = spots;
      _error = error;
      _loadingSpots = false;
    });
  }

  // slobodno u terminu, a ako termin pocinje uskoro, na mestu ne sme da stoji ni vozilo (javlja senzor)
  bool _isFree(Spot s) =>
      s.availableInInterval == true &&
      !(s.status == SpotStatus.zauzeto && _start.isBefore(DateTime.now().add(const Duration(minutes: 15))));

  // zauzece mesta se osvezava dok vozac bira
  @override
  Future<void> autoRefresh() async {
    if (_saving || _loadingSpots) return;
    final asap = _asap, minutes = _minutes;
    final start = asap ? _now() : _start;
    final spots = await ParkingApi(context.read<ApiClient>())
        .spots(widget.lot.id, from: start, to: start.add(Duration(minutes: minutes)));
    // termin je u medjuvremenu promenjen ili je rezervacija vec poslata
    if (!mounted || _saving || _loadingSpots || asap != _asap || minutes != _minutes) return;
    if (!asap && start != _start) return;
    setState(() {
      if (_spots == null) _error = null; // prvo ucitavanje nije uspelo, sada jeste
      _start = start;
      _spots = spots;
      final selected = _selectedSpot;
      if (selected != null && !_isFree(selected)) {
        _selectedSpotId = null;
        _error = 'Mesto ${selected.spotNumber} više nije slobodno. Izaberite drugo.';
      }
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 30)), // najvise 30 dana unapred
    );
    if (date == null) return;
    _asap = false;
    _start = DateTime(date.year, date.month, date.day, _start.hour, _start.minute);
    _loadSpots();
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start),
    );
    if (time == null) return;
    _asap = false;
    _start = DateTime(_start.year, _start.month, _start.day, time.hour, time.minute);
    _loadSpots();
  }

  // procena: cena po satu * trajanje, ali ne manje od minimalne naplate
  double? get _estimate {
    final p = _price;
    if (p == null) return null;
    final byTime = p.pricePerHour * _minutes / 60;
    return byTime < p.minCharge ? p.minCharge : byTime;
  }

  Spot? get _selectedSpot =>
      _spots?.where((s) => s.id == _selectedSpotId).firstOrNull;

  static String? _validatePlate(String? v) {
    final plate = (v ?? '').trim();
    if (plate.isEmpty) return 'Registarska oznaka je obavezna.';
    if (!RegExp(r'^[A-Za-z0-9ČĆŠĐŽčćšđž -]{2,15}$').hasMatch(plate)) {
      return 'Dozvoljena su slova, brojevi, razmak i crtica (2–15 znakova).';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_saving) return;
    // polje za tablice je mozda van ekrana, pa se greska prikazuje i iznad dugmeta
    final plateError = _validatePlate(_plate.text);
    if (plateError != null) {
      _formKey.currentState!.validate();
      setState(() => _error = plateError);
      return;
    }
    if (_asap) _start = _now(); // "Odmah" = sada, u trenutku rezervacije
    if (_start.isBefore(DateTime.now().subtract(const Duration(minutes: 1)))) {
      setState(() => _error =
          'Početak rezervacije je u prošlosti. Kliknite „Odmah” ili izaberite novo vreme.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final reservation = await ParkingApi(context.read<ApiClient>()).createReservation(
        spotId: _selectedSpotId!,
        plateNumber: _plate.text,
        startAt: _start,
        endAt: _end,
      );
      if (!mounted) return;
      // prvo ekran potvrde
      // mapa ucitava stanje POSLE eventualnog otkazivanja
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReservationConfirmedScreen(
              reservation: reservation, lot: widget.lot, estimate: _estimate),
        ),
      );
      if (mounted) Navigator.pop(context, true);
      return;
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _saving = false);
  }

  String _durationLabel(int m) =>
      m < 60 ? '$m min' : (m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60} min');

  @override
  Widget build(BuildContext context) {
    final freeCount = _spots?.where(_isFree).length ?? 0;
    final selected = _selectedSpot;
    final estimate = _estimate;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Izbor mesta'),
            Text(
              _price == null
                  ? widget.lot.name
                  : '${widget.lot.name} · ${formatDin(_price!.pricePerHour)}/h',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            // TERMIN
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: _PickBox('Datum', formatDate(_start), Icons.calendar_today, _pickDate)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: _PickBox(
                                'Početak', _asap ? 'Odmah' : formatTime(_start), Icons.schedule, _pickTime)),
                      ],
                    ),
                    // dugme se vidi samo kad je izabrano konkretno vreme
                    if (!_asap)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: _startNow,
                          icon: const Icon(Icons.bolt, size: 18),
                          label: const Text('Vrati na „Odmah”'),
                        ),
                      )
                    else
                      const SizedBox(height: 12),
                    const Text('Trajanje',
                        style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final m in _durations)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(_durationLabel(m)),
                                selected: m == _minutes,
                                showCheckmark: false,
                                labelStyle: TextStyle(
                                  color: m == _minutes ? Colors.white : AppColors.text,
                                  fontWeight: FontWeight.w600,
                                ),
                                onSelected: (_) {
                                  _minutes = m;
                                  _loadSpots();
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                        _asap
                            ? 'Počinje kad kliknete „Rezerviši”, traje ${_durationLabel(_minutes)}.'
                            : 'Kraj: ${formatDate(_end)} u ${formatTime(_end)}',
                        style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // TABLICE
            TextFormField(
              controller: _plate,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Registarska oznaka',
                hintText: 'npr. KG-123-AB',
                prefixIcon: Icon(Icons.directions_car),
              ),
              validator: _validatePlate,
            ),
            const SizedBox(height: 20),

            // IZBOR MESTA
            Row(
              children: [
                const Text('Izaberite mesto', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const Spacer(),
                if (_spots != null && !_loadingSpots)
                  Text('Slobodno: $freeCount od ${_spots!.length}',
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _LegendDot('Slobodno', Colors.white, AppColors.free),
                _LegendDot('Zauzeto', AppColors.inactiveBg, AppColors.inactiveBg),
                _LegendDot('Rezervisano', AppColors.reservedBg, AppColors.reservedBg),
                _LegendDot('Izabrano', AppColors.primary, AppColors.primary),
              ],
            ),
            const SizedBox(height: 10),
            if (_loadingSpots)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_spots != null)
              _spots!.isEmpty
                  ? const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Na ovoj lokaciji još nema mesta.'),
                      ),
                    )
                  : Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: GridView.count(
                          crossAxisCount: 4,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 0.8,
                          children: [
                            for (final s in _spots!)
                              _SpotCell(
                                spot: s,
                                available: _isFree(s),
                                selected: s.id == _selectedSpotId,
                                onTap: () => setState(() {
                                  _selectedSpotId = s.id;
                                  _error = null;
                                }),
                              ),
                          ],
                        ),
                      ),
                    ),
            const SizedBox(height: 12),

            const Text(
              'Ako ne stignete u roku od 15 minuta od početka, rezervacija ističe '
              'i naplaćuje se kazna za neiskorišćenu rezervaciju.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
      ),

      // donja traka: izabrano mesto, procena i dugme
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [BoxShadow(color: Color(0x1A0F172A), blurRadius: 24, offset: Offset(0, -4))],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // greska stoji uz dugme, da se vidi bez skrolovanja
                if (_error != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.occupiedBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(_error!, style: const TextStyle(color: AppColors.occupiedText)),
                  ),
                Row(
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selected == null
                              ? 'Mesto nije izabrano'
                              : 'Mesto ${selected.spotNumber} · ${_durationLabel(_minutes)}',
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                        ),
                        Text(
                          estimate == null ? '—' : formatDin(estimate),
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.primaryDark),
                        ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: FilledButton(
                        onPressed: selected == null || _saving ? null : _submit,
                        child: _saving
                            ? const SizedBox(
                                width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(selected == null ? 'Izaberite mesto' : 'Rezerviši ${selected.spotNumber}'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// polje za izbor datuma / vremena
class _PickBox extends StatelessWidget {
  const _PickBox(this.label, this.value, this.icon, this.onTap);
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
        ),
      );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot(this.label, this.fill, this.border);
  final String label;
  final Color fill;
  final Color border;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: border, width: 2),
            ),
          ),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ],
      );
}

// jedno mesto u mrezi
class _SpotCell extends StatelessWidget {
  const _SpotCell({required this.spot, required this.available, required this.selected, required this.onTap});
  final Spot spot;
  final bool available; // moze da se rezervise u izabranom terminu
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // izgled zavisi od toga da li je mesto slobodno u izabranom terminu
    final (Color bg, Color fg, Color border, String? text, bool car) = selected
        ? (AppColors.primary, Colors.white, AppColors.primary, 'Izabrano', false)
        : available
            ? (Colors.white, AppColors.freeText, AppColors.free, 'Slobodno', false)
            : spot.status == SpotStatus.vanUpotrebe
                ? (const Color(0xFFF8FAFC), AppColors.inactive, const Color(0xFFCBD5E1), 'Van upotrebe', false)
                : spot.status == SpotStatus.zauzeto
                    ? (AppColors.inactiveBg, AppColors.textMuted, AppColors.inactiveBg, null, true)
                    : (AppColors.reservedBg, AppColors.reserved, AppColors.reservedBg, 'Rezervisano', false);

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: border, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: available ? onTap : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(spot.spotNumber, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 4),
            if (car)
              const Icon(Icons.directions_car_filled, color: Color(0xFF94A3B8), size: 30)
            else if (selected)
              const Icon(Icons.check_circle, color: Colors.white, size: 22),
            if (text != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(text,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w600)),
              ),
          ],
        ),
      ),
    );
  }
}

// POTVRDA REZERVACIJE - prikazuje se odmah posle uspesne rezervacije

class ReservationConfirmedScreen extends StatefulWidget {
  const ReservationConfirmedScreen(
      {super.key, required this.reservation, required this.lot, this.estimate});
  final Reservation reservation;
  final Lot lot;
  final double? estimate;

  @override
  State<ReservationConfirmedScreen> createState() => _ReservationConfirmedScreenState();
}

class _ReservationConfirmedScreenState extends State<ReservationConfirmedScreen>
    with AutoRefresh<ReservationConfirmedScreen> {
  bool _cancelling = false;
  Session? _session; // parkiranje, cim ga senzor zapocne

  @override
  Future<void> autoRefresh() async {
    final sessions = await ParkingApi(context.read<ApiClient>()).mySessions();
    final session = sessions.where((s) => s.reservationId == widget.reservation.id).firstOrNull;
    if (mounted && session != null) setState(() => _session = session);
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Otkazati rezervaciju?'),
        content: Text('Mesto ${widget.reservation.spotNumber} će ponovo biti slobodno za druge.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Ne')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Otkaži')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _cancelling = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ParkingApi(context.read<ApiClient>()).cancelReservation(widget.reservation.id);
      messenger.showSnackBar(const SnackBar(content: Text('Rezervacija je otkazana.')));
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reservation;
    final lot = widget.lot;
    final deadline = r.startAt.add(const Duration(minutes: 15));
    final session = _session;
    final parked = session != null && session.endedAt == null;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: AppColors.free,
              child: Icon(Icons.check, color: Colors.white, size: 18),
            ),
            SizedBox(width: 10),
            Text('Rezervacija potvrđena'),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          // karta sa mestom i terminom
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: const BorderSide(color: AppColors.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Vaše mesto', style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                            Text(r.spotNumber,
                                style: const TextStyle(
                                    fontSize: 48, height: 1.1, fontWeight: FontWeight.w800, color: AppColors.primary)),
                            Text(r.lotName, style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
                          ],
                        ),
                      ),
                      StatusPill(session == null ? r.status.label : (parked ? 'Parkiranje u toku' : 'Parkiranje završeno'),
                          color: AppColors.primaryDark, background: AppColors.primaryLight),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: _InfoPair('Datum', formatDate(r.startAt))),
                      Expanded(child: _InfoPair('Vreme', '${formatTime(r.startAt)} – ${formatTime(r.endAt)}')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _InfoPair('Registracija', r.plateNumber)),
                      Expanded(
                          child: _InfoPair(
                              'Procena cene', widget.estimate == null ? '—' : formatDin(widget.estimate!))),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),

          // mala mapa sa lokacijom
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SizedBox(
                  height: 140,
                  child: FlutterMap(
                    options: MapOptions(
                      initialCenter: lotPosition(lot),
                      initialZoom: 15.5,
                      interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.smartpark.smartpark_app',
                      ),
                      MarkerLayer(markers: [
                        Marker(
                          point: lotPosition(lot),
                          width: 44,
                          height: 44,
                          alignment: Alignment.topCenter,
                          child: const Icon(Icons.location_on, color: AppColors.primaryDark, size: 44),
                        ),
                      ]),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.place_outlined),
                  title: Text(lot.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(lot.address),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // sta sledi
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _StepRow(
                    icon: Icons.check,
                    color: Colors.white,
                    background: AppColors.free,
                    title: 'Mesto je rezervisano',
                    text: 'Dođite najkasnije do ${formatTime(deadline)}, inače rezervacija ističe.',
                  ),
                  const SizedBox(height: 14),
                  _StepRow(
                    icon: session == null ? Icons.sensors : Icons.check,
                    color: session == null ? AppColors.primary : Colors.white,
                    background: session == null ? AppColors.primaryLight : AppColors.free,
                    title: 'Parkiranje',
                    text: session == null
                        ? 'Kad stanete na mesto ${r.spotNumber}, senzor sam započinje parkiranje. '
                            'Možete ga započeti i u kartici Rezervacije.'
                        : parked
                            ? 'Parkiranje je počelo u ${formatTime(session.startedAt)}. Pratite ga u kartici Rezervacije.'
                            : 'Parkiranje je završeno u ${formatTime(session.endedAt!)}. Detalji su u kartici Rezervacije.',
                  ),
                  const SizedBox(height: 14),
                  const _StepRow(
                    icon: Icons.credit_card,
                    color: AppColors.inactive,
                    background: AppColors.inactiveBg,
                    title: 'Plaćanje',
                    text: 'Kad završite parkiranje, aplikacija obračunava iznos za plaćanje.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              if (r.status.canCancel && session == null) ...[
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.occupiedText,
                      side: const BorderSide(color: Color(0xFFFCA5A5), width: 1.5),
                      minimumSize: const Size(0, 52),
                    ),
                    onPressed: _cancelling ? null : _cancel,
                    child: const Text('Otkaži'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Gotovo'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoPair extends StatelessWidget {
  const _InfoPair(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ],
      );
}

class _StepRow extends StatelessWidget {
  const _StepRow(
      {required this.icon, required this.color, required this.background, required this.title, required this.text});
  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(radius: 15, backgroundColor: background, child: Icon(icon, size: 16, color: color)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(text, style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
              ],
            ),
          ),
        ],
      );
}

// MOJE REZERVACIJE
// aktivno parkiranje, predstojece i prosle rezervacije, pocetak/kraj parkiranja i placanje

// parkiranje moze da pocne najranije 15 min pre pocetka rezervacije
const _earlyStart = Duration(minutes: 15);

const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAJ', 'JUN', 'JUL', 'AVG', 'SEP', 'OKT', 'NOV', 'DEC'];

class MyReservationsScreen extends StatefulWidget {
  const MyReservationsScreen({super.key});

  @override
  State<MyReservationsScreen> createState() => _MyReservationsScreenState();
}

class _MyReservationsScreenState extends State<MyReservationsScreen> with AutoRefresh<MyReservationsScreen> {
  // rezervacije i parkiranja (sesije) - sesija se uparuje sa rezervacijom po reservationId
  late Future<(List<Reservation>, Map<int, Session>)> _data;
  bool _showPast = false; // kartica "Aktivne" ili "Prošle"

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

  Future<(List<Reservation>, Map<int, Session>)> _load() async {
    final reservations = await _api.myReservations();
    final sessions = await _api.mySessions();
    return (reservations, {for (final s in sessions) s.reservationId: s});
  }

  Future<void> _refresh() async {
    setState(() {
      _data = _load();
    });
    await _data;
  }

  // pokrene akciju, prikaze poruku o uspehu ili gresku sa backenda, pa osvezi listu
  Future<void> _run(Future<void> Function() action, String success) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(success)));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    _refresh();
  }

  Future<void> _cancel(Reservation r) async {
    final ok = await confirm(context, 'Otkazivanje',
        'Otkazati rezervaciju mesta ${r.spotNumber} (${formatDate(r.startAt)} u ${formatTime(r.startAt)})?',
        yes: 'Otkaži');
    if (ok) _run(() => _api.cancelReservation(r.id), 'Rezervacija je otkazana.');
  }

  Future<void> _start(Reservation r) =>
      _run(() => _api.startParking(r.id), 'Parkiranje je započeto na mestu ${r.spotNumber}.');

  // kraj parkiranja i placanje
  Future<void> _end(Session session) async {
    final ok = await confirm(context, 'Kraj parkiranja',
        'Završiti parkiranje na mestu ${session.spotNumber}? Cena se obračunava do ovog trenutka.',
        yes: 'Završi');
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ended = await _api.endParking(session.id);
      if (!mounted) return;
      if (ended.awaitingPayment) {
        await payParking(context, ended);
      } else {
        messenger.showSnackBar(SnackBar(
            content: Text(ended.coveredBySubscription
                ? 'Parkiranje je završeno i pokriveno pretplatom.'
                : 'Parkiranje je završeno, nema naplate.')));
      }
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    _refresh();
  }

  Future<void> _pay(Session session) async {
    await payParking(context, session);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Moje rezervacije')),
      body: FutureBuilder(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorView(snapshot.error!, onRetry: _refresh);
          }
          final (list, sessions) = snapshot.data!;

          // parkiranje u toku, ceka placanje, predstojece, prosle
          final parking = <Reservation>[];
          final unpaid = <Reservation>[];
          final upcoming = <Reservation>[];
          final past = <Reservation>[];
          for (final r in list) {
            final s = sessions[r.id];
            if (s != null && s.awaitingPayment) {
              unpaid.add(r);
            } else if (s != null && s.status == SessionStatus.aktivna && s.endedAt == null) {
              parking.add(r);
            } else if (r.status.canCancel) {
              upcoming.add(r);
            } else {
              past.add(r);
            }
          }
          upcoming.sort((a, b) => a.startAt.compareTo(b.startAt));
          past.sort((a, b) => b.startAt.compareTo(a.startAt));
          final activeCount = parking.length + unpaid.length + upcoming.length;

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, label: Text('Aktivne ($activeCount)')),
                    ButtonSegment(value: true, label: Text('Prošle (${past.length})')),
                  ],
                  selected: {_showPast},
                  onSelectionChanged: (v) => setState(() => _showPast = v.first),
                ),
                const SizedBox(height: 14),
                if (!_showPast) ...[
                  for (final r in parking)
                    _ActiveParkingCard(r, sessions[r.id]!,
                        key: ValueKey(r.id), onEnd: () => _end(sessions[r.id]!), onExtended: _refresh),
                  for (final r in unpaid)
                    _UnpaidCard(sessions[r.id]!, onPay: () => _pay(sessions[r.id]!)),
                  if (upcoming.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.only(top: 6, bottom: 4),
                      child: Text('Predstojeće', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                    for (final r in upcoming)
                      _UpcomingCard(r, onCancel: () => _cancel(r), onStart: () => _start(r)),
                  ],
                  if (activeCount == 0)
                    const _EmptyBox(Icons.event_available,
                        'Nemate aktivnih rezervacija.\nIzaberite parking na mapi i rezervišite mesto.'),
                ] else ...[
                  for (final r in past) _PastCard(r, session: sessions[r.id]),
                  if (past.isEmpty) const _EmptyBox(Icons.history, 'Još nemate prošlih rezervacija.'),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

// boja statusa rezervacije (koristi se i na ekranu za operatera)
Color reservationStatusColor(ReservationStatus s) => switch (s) {
      ReservationStatus.kreirana || ReservationStatus.potvrdjena => AppColors.primary,
      ReservationStatus.aktivna => AppColors.free,
      ReservationStatus.placanjeNeuspesno => AppColors.reserved,
      ReservationStatus.otkazana || ReservationStatus.istekla => AppColors.occupied,
      ReservationStatus.zavrsena => AppColors.inactive,
    };

class _EmptyBox extends StatelessWidget {
  const _EmptyBox(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Column(
          children: [
            Icon(icon, size: 48, color: const Color(0xFF94A3B8)),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textMuted)),
          ],
        ),
      );
}

// parkiranje u toku, tece vreme
class _ActiveParkingCard extends StatefulWidget {
  const _ActiveParkingCard(this.r, this.session,
      {super.key, required this.onEnd, required this.onExtended});
  final Reservation r;
  final Session session;
  final VoidCallback onEnd;
  final VoidCallback onExtended; // posle produzenja - osvezi listu

  @override
  State<_ActiveParkingCard> createState() => _ActiveParkingCardState();
}

class _ActiveParkingCardState extends State<_ActiveParkingCard> {
  Timer? _timer;
  PriceList? _price;

  // najduze trajanje rezervacije
  static const _maxDuration = Duration(hours: 24);

  // produzenje - bira koliko jos
  Future<void> _extend() async {
    final r = widget.r;
    final price = _price;
    int? minutes = 60;
    bool allowed(int m) => !r.endAt.add(Duration(minutes: m)).difference(r.startAt).isNegative &&
        r.endAt.add(Duration(minutes: m)).difference(r.startAt) <= _maxDuration;

    final chosen = await showCenteredPopup<int>(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, setPopup) {
          final m = minutes;
          final newEnd = m == null ? null : r.endAt.add(Duration(minutes: m));
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Produženje parkiranja', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('${r.lotName} · ${r.spotNumber} · sada do ${formatTime(r.endAt)}',
                    style: const TextStyle(color: AppColors.textMuted)),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final opt in const [30, 60, 120, 180])
                      ChoiceChip(
                        label: Text(opt < 60 ? '+$opt min' : '+${opt ~/ 60} h'),
                        selected: m == opt,
                        showCheckmark: false,
                        labelStyle: TextStyle(
                          color: m == opt ? Colors.white : AppColors.text,
                          fontWeight: FontWeight.w600,
                        ),
                        // ne moze preko 24 h od pocetka rezervacije
                        onSelected: allowed(opt) ? (_) => setPopup(() => minutes = opt) : null,
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                if (newEnd != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Novi kraj', style: TextStyle(color: AppColors.textMuted)),
                            Text(formatTime(newEnd), style: const TextStyle(fontWeight: FontWeight.w700)),
                          ],
                        ),
                        if (price != null) ...[
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Okvirno još', style: TextStyle(color: AppColors.textMuted)),
                              Text('+${formatDin(price.pricePerHour * m! / 60)}',
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                const Text('Plaća se stvarno vreme parkiranja, kada završite.',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: m == null || !allowed(m) ? null : () => Navigator.pop(ctx, m),
                  child: Text(newEnd == null ? 'Produži' : 'Produži do ${formatTime(newEnd)}'),
                ),
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Odustani')),
              ],
            ),
          );
        },
      ),
    );
    if (chosen == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final updated = await ParkingApi(context.read<ApiClient>())
          .extendReservation(r.id, r.endAt.add(Duration(minutes: chosen)));
      messenger.showSnackBar(SnackBar(content: Text('Parkiranje je produženo do ${formatTime(updated.endAt)}.')));
      widget.onExtended();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    ParkingApi(context.read<ApiClient>()).priceList(widget.r.lotId).then((p) {
      if (mounted) setState(() => _price = p);
    }).catchError((_) => null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final elapsed = DateTime.now().difference(s.startedAt);
    final left = widget.r.endAt.difference(DateTime.now()); // koliko je ostalo do kraja rezervacije
    String two(int v) => v.toString().padLeft(2, '0');
    final clock = '${two(elapsed.inHours)}:${two(elapsed.inMinutes % 60)}:${two(elapsed.inSeconds % 60)}';

    // okvirni iznos do sada
    String soFar = '—';
    final p = _price;
    if (p != null) {
      final byTime = p.pricePerHour * elapsed.inMinutes / 60;
      soFar = formatDin(byTime < p.minCharge ? p.minCharge : byTime);
    }

    const light = TextStyle(color: Color(0xFFDBEAFE), fontSize: 12);
    const bold = TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(radius: 4, backgroundColor: Color(0xFF4ADE80)),
              const SizedBox(width: 8),
              Text(s.startedByDevice ? 'Parkiranje u toku (senzor)' : 'Parkiranje u toku',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
              const Spacer(),
              Flexible(
                child: Text('${widget.r.lotName} · ${widget.r.spotNumber}',
                    overflow: TextOverflow.ellipsis, style: light.copyWith(fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(clock,
              style: const TextStyle(
                  color: Colors.white, fontSize: 42, fontWeight: FontWeight.w800, height: 1,
                  fontFeatures: [FontFeature.tabularFigures()])),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Do sada (okvirno)', style: light),
                  Text(soFar, style: bold),
                ]),
              ),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Rezervisano do', style: light),
                  Text(formatTime(widget.r.endAt), style: bold),
                ]),
              ),
            ],
          ),
          // upozorenje kad se kraj rezervacije priblizi (ili je prosao)
          if (left <= const Duration(minutes: 15)) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: AppColors.reservedBg, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  const Icon(Icons.timer_outlined, size: 18, color: AppColors.reserved),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      left.isNegative
                          ? 'Rezervacija je istekla pre ${-left.inMinutes} min. Produžite odmah da biste izbegli kaznu.'
                          : 'Rezervacija ističe za ${left.inMinutes + 1} min. Produžite ako vam treba još vremena.',
                      style: const TextStyle(color: Color(0xFF9A3412), fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white, width: 1.5),
                    minimumSize: const Size(0, 52),
                  ),
                  icon: const Icon(Icons.more_time, size: 20),
                  label: const Text('Produži'),
                  onPressed: _extend,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primaryDark),
                  onPressed: widget.onEnd,
                  child: const Text('Završi i plati'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// parkiranje je zavrseno, ali placanje nije uspelo
class _UnpaidCard extends StatelessWidget {
  const _UnpaidCard(this.s, {required this.onPay});
  final Session s;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) => Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFFDBA74), width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const IconTile(Icons.credit_card, color: AppColors.reserved, background: AppColors.reservedBg, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Čeka plaćanje', style: TextStyle(fontWeight: FontWeight.w700)),
                      Text('${s.lotName} · mesto ${s.spotNumber}',
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ]),
                  ),
                  Text(formatDin(s.amount ?? 0), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ],
              ),
              if (s.resolutionNote != null) ...[
                const SizedBox(height: 8),
                Text('Napomena operatera: ${s.resolutionNote}',
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: const Text('Plati sada'),
                  onPressed: onPay,
                ),
              ),
            ],
          ),
        ),
      );
}

// kvadratic sa datumom
class _DateTile extends StatelessWidget {
  const _DateTile(this.date, {this.muted = false});
  final DateTime date;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final fg = muted ? AppColors.inactive : AppColors.primaryDark;
    return Container(
      width: 52,
      height: 56,
      decoration: BoxDecoration(
        color: muted ? AppColors.inactiveBg : AppColors.primaryLight,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('${date.day}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1, color: fg)),
          Text(_months[date.month - 1], style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
        ],
      ),
    );
  }
}

String _period(Reservation r) {
  final sameDay = formatDate(r.startAt) == formatDate(r.endAt);
  final end = sameDay ? formatTime(r.endAt) : '${formatDate(r.endAt)} ${formatTime(r.endAt)}';
  return '${formatTime(r.startAt)} – $end';
}

// predstojeca rezervacija: otkazivanje i pocetak parkiranja
class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard(this.r, {required this.onCancel, required this.onStart});
  final Reservation r;
  final VoidCallback onCancel, onStart;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final canStart = r.status == ReservationStatus.potvrdjena &&
        !now.isBefore(r.startAt.subtract(_earlyStart)) &&
        now.isBefore(r.endAt);
    final confirmed = r.status == ReservationStatus.potvrdjena;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _DateTile(r.startAt),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${r.lotName} · ${r.spotNumber}',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 3),
                      Text('${_period(r)} · ${r.plateNumber}',
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ],
                  ),
                ),
                StatusPill(r.status.label,
                    color: confirmed ? AppColors.freeText : AppColors.reserved,
                    background: confirmed ? AppColors.freeBg : AppColors.reservedBg),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppColors.occupiedText),
                  onPressed: onCancel,
                  child: const Text('Otkaži'),
                ),
                const Spacer(),
                if (canStart)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Započni parkiranje'),
                    onPressed: onStart,
                  )
                else if (confirmed && now.isBefore(r.startAt))
                  Text('Parkiranje od ${formatTime(r.startAt.subtract(_earlyStart))}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// prosla rezervacija: status i iznos
class _PastCard extends StatelessWidget {
  const _PastCard(this.r, {this.session});
  final Reservation r;
  final Session? session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final color = reservationStatusColor(r.status);
    String? amount;
    if (s != null && s.coveredBySubscription) {
      amount = 'Pretplata';
    } else if (s?.amount != null) {
      amount = formatDin(s!.amount!);
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            _DateTile(r.startAt, muted: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${r.lotName} · ${r.spotNumber}',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(
                      s == null
                          ? '${_period(r)} · ${r.plateNumber}'
                          : 'Parkirano ${formatTime(s.startedAt)}'
                              '${s.endedAt != null ? ' – ${formatTime(s.endedAt!)}' : ''} · ${r.plateNumber}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  if (s?.resolutionNote != null)
                    Text('Napomena: ${s!.resolutionNote}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                StatusPill(r.status.label, color: color, background: color.withValues(alpha: 0.12)),
                if (amount != null) ...[
                  const SizedBox(height: 6),
                  Text(amount, style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// PLACANJE

// ekran za simulirano placanje - isti za parkiranje, kaznu i pretplatu
Future<bool> payDialog(
  BuildContext context, {
  required String title,
  required String subtitle,
  required double amount,
  List<(String, String)> details = const [],
  required Future<(bool, String)> Function(bool decline) pay,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  var decline = false;
  var paying = false;

  // prozor za placanje je uvek na sredini ekrana

  Widget content(BuildContext ctx, StateSetter setState) => SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),

              // pregled
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const IconTile(Icons.local_parking, size: 44),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Text(subtitle,
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                        ],
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Divider(),
                        for (final (label, value) in details)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(label, style: const TextStyle(color: AppColors.textMuted)),
                                Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                      ],
                      const SizedBox(height: 12),
                      const Divider(),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Ukupno', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          Text(formatDin(amount),
                              style: const TextStyle(
                                  fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // nacin placanja (simulacija)
              Card(
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: AppColors.primary, width: 2),
                ),
                child: const ListTile(
                  leading: IconTile(Icons.credit_card, size: 40),
                  title: Text('Platna kartica', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('Simulirano plaćanje, podaci se ne unose'),
                  trailing: Icon(Icons.radio_button_checked, color: AppColors.primary),
                ),
              ),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: SwitchListTile(
                  value: decline,
                  onChanged: paying ? null : (v) => setState(() => decline = v),
                  title: const Text('Simuliraj odbijenu karticu', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Za prikaz neuspešnog plaćanja'),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: paying
                    ? null
                    : () async {
                        setState(() => paying = true);
                        try {
                          final r = await pay(decline);
                          if (ctx.mounted) Navigator.pop(ctx, r);
                        } on ApiException catch (e) {
                          messenger.showSnackBar(SnackBar(content: Text(e.message)));
                          if (ctx.mounted) Navigator.pop(ctx);
                        }
                      },
                child: paying
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.lock_outline, size: 18),
                          const SizedBox(width: 8),
                          Text('Plati ${formatDin(amount)}'),
                        ],
                      ),
              ),
              TextButton(
                onPressed: paying ? null : () => Navigator.pop(ctx),
                child: const Text('Kasnije'),
              ),
            ],
          ),
        ),
      );

  final result = await showDialog<(bool, String)>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: StatefulBuilder(builder: content),
      ),
    ),
  );

  if (result == null) return false;
  final (success, message) = result;
  if (success) paymentsChanged.value++; // ostali ekrani se osvezavaju
  messenger.showSnackBar(SnackBar(
    backgroundColor: success ? AppColors.free : AppColors.occupiedText,
    content: Text(message),
  ));
  return success;
}

// poruka posle placanja parkiranja ili kazne
(bool, String) _paymentResult(Payment p) => (
      p.success,
      p.success
          ? 'Plaćeno ${formatDin(p.amount)}. Hvala!'
          : 'Plaćanje nije uspelo: ${p.failureReason ?? 'odbijeno'}. Možete pokušati ponovo.',
    );

// trajanje
String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

// placanje parkiranja
Future<bool> payParking(BuildContext context, Session s) {
  final api = ParkingApi(context.read<ApiClient>());
  return payDialog(context,
      title: 'Plaćanje parkiranja',
      subtitle: '${s.lotName} · mesto ${s.spotNumber}\n${s.plateNumber}',
      amount: s.amount ?? 0,
      details: [
        ('Početak', '${formatDate(s.startedAt)} ${formatTime(s.startedAt)}'),
        if (s.endedAt != null) ...[
          ('Kraj', formatTime(s.endedAt!)),
          ('Trajanje', formatDuration(s.endedAt!.difference(s.startedAt))),
        ],
      ],
      pay: (decline) async => _paymentResult(await api.pay(s.id, decline: decline)));
}

// placanje kazne
Future<bool> payPenalty(BuildContext context, Penalty p) {
  final api = ParkingApi(context.read<ApiClient>());
  return payDialog(context,
      title: 'Plaćanje kazne',
      subtitle: '${p.typeLabel}\n${p.lotName} · mesto ${p.spotNumber}',
      amount: p.amount,
      pay: (decline) async => _paymentResult(await api.payPenalty(p.id, decline: decline)));
}

// ISTORIJA PARKIRANJA, KAZNI, PLACANJA I PRETPLATA

enum HistoryFilter {
  sve('Sve'),
  parkiranja('Parkiranja'),
  placanja('Plaćanja'),
  kazne('Kazne'),
  pretplate('Pretplate');

  const HistoryFilter(this.label);
  final String label;
}

const _monthNames = [
  'januar', 'februar', 'mart', 'april', 'maj', 'jun',
  'jul', 'avgust', 'septembar', 'oktobar', 'novembar', 'decembar'
];

String _dayLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Danas';
  if (diff == 1) return 'Juče';
  return '${d.day}. ${_monthNames[d.month - 1]}${d.year != now.year ? ' ${d.year}.' : ''}';
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.initialFilter = HistoryFilter.sve});
  final HistoryFilter initialFilter;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> with AutoRefresh<HistoryScreen> {
  late Future<History> _data;
  late HistoryFilter _filter = widget.initialFilter;

  @override
  void initState() {
    super.initState();
    _data = ParkingApi(context.read<ApiClient>()).history();
  }

  @override
  Future<void> autoRefresh() => silentRefresh(() => _data, () => ParkingApi(context.read<ApiClient>()).history(), (f) {
        _data = f;
      });

  Future<void> _refresh() async {
    setState(() {
      _data = ParkingApi(context.read<ApiClient>()).history();
    });
    await _data;
  }

  Future<void> _payPenalty(Penalty p) async {
    await payPenalty(context, p);
    _refresh();
  }

  Future<void> _paySession(Session s) async {
    await payParking(context, s);
    _refresh();
  }

  // sve stavke u jednu listu (datum + widget), po izabranom filteru
  List<(DateTime, Widget)> _items(History h) {
    final f = _filter;
    return [
      if (f == HistoryFilter.sve || f == HistoryFilter.parkiranja)
        for (final s in h.sessions) (s.startedAt, _SessionItem(s, onPay: () => _paySession(s))),
      if (f == HistoryFilter.sve || f == HistoryFilter.placanja)
        for (final p in h.payments) (p.createdAt, _PaymentItem(p)),
      if (f == HistoryFilter.sve || f == HistoryFilter.kazne)
        for (final p in h.penalties) (p.createdAt, _PenaltyItem(p, onPay: () => _payPenalty(p))),
      if (f == HistoryFilter.sve || f == HistoryFilter.pretplate)
        for (final s in h.subscriptions) (s.startDate, _SubscriptionItem(s)),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Istorija')),
      body: FutureBuilder(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _refresh);
          final h = snapshot.data!;

          // zbir za tekuci mesec
          final now = DateTime.now();
          bool thisMonth(DateTime d) => d.year == now.year && d.month == now.month;
          final spent = h.payments
              .where((p) => p.success && thisMonth(p.createdAt))
              .fold(0.0, (sum, p) => sum + p.amount);
          final monthSessions = h.sessions.where((s) => thisMonth(s.startedAt)).toList();
          final minutes = monthSessions
              .where((s) => s.endedAt != null)
              .fold(0, (sum, s) => sum + s.endedAt!.difference(s.startedAt).inMinutes);
          final unpaid = h.penalties.where((p) => p.status == PenaltyStatus.neplacena).length;

          // grupisanje po danima
          final items = _items(h);
          final groups = <String, List<Widget>>{};
          for (final (date, w) in items) {
            groups.putIfAbsent(_dayLabel(date), () => []).add(w);
          }

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                // mesecni pregled
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      '${_monthNames[now.month - 1][0].toUpperCase()}'
                                      '${_monthNames[now.month - 1].substring(1)} ${now.year}.',
                                      style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
                                  const Text('Potrošeno', style: TextStyle(fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                            Text(formatDin(spent),
                                style: const TextStyle(
                                    fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _MiniStat('${monthSessions.length}', 'parkiranja'),
                            const SizedBox(width: 8),
                            _MiniStat(formatDuration(Duration(minutes: minutes)), 'ukupno'),
                            const SizedBox(width: 8),
                            _MiniStat('$unpaid', unpaid == 1 ? 'neplaćena kazna' : 'neplaćenih kazni',
                                warn: unpaid > 0),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // filteri
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in HistoryFilter.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(f.label),
                            selected: f == _filter,
                            showCheckmark: false,
                            labelStyle: TextStyle(
                              color: f == _filter ? Colors.white : AppColors.text,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Column(
                      children: [
                        Icon(Icons.history, size: 48, color: Color(0xFF94A3B8)),
                        SizedBox(height: 12),
                        Text('Ovde još nema ničega.', style: TextStyle(color: AppColors.textMuted)),
                      ],
                    ),
                  ),

                for (final entry in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                    child: Text(entry.key.toUpperCase(),
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.inactive, letterSpacing: 0.6)),
                  ),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < entry.value.length; i++) ...[
                          if (i > 0) const Divider(indent: 16, endIndent: 16),
                          entry.value[i],
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.value, this.label, {this.warn = false});
  final String value;
  final String label;
  final bool warn;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: warn ? AppColors.reservedBg : AppColors.background,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value,
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: warn ? AppColors.reserved : AppColors.text)),
              Text(label,
                  style: TextStyle(fontSize: 12, color: warn ? AppColors.reserved : AppColors.textMuted)),
            ],
          ),
        ),
      );
}

// jedan red u istoriji
class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    this.amount,
    this.amountColor = AppColors.text,
    this.extra,
  });
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final String? amount;
  final Color amountColor;
  final Widget? extra; // oznaka statusa ili dugme "Plati"

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            IconTile(icon, color: iconColor, background: iconBg, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (amount != null)
                  Text(amount!, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: amountColor)),
                if (extra != null) ...[const SizedBox(height: 4), extra!],
              ],
            ),
          ],
        ),
      );
}

Widget _smallPayButton(String label, VoidCallback onPressed, {Color color = AppColors.primary}) => FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      onPressed: onPressed,
      child: Text(label),
    );

class _SessionItem extends StatelessWidget {
  const _SessionItem(this.s, {required this.onPay});
  final Session s;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) => _HistoryRow(
        icon: Icons.local_parking,
        iconColor: AppColors.primary,
        iconBg: AppColors.primaryLight,
        title: '${s.lotName} · ${s.spotNumber}',
        subtitle: '${formatTime(s.startedAt)}'
            '${s.endedAt != null ? ' – ${formatTime(s.endedAt!)}' : ' – u toku'} · ${s.plateNumber}'
            '${s.startedByDevice ? ' · senzor' : ''}',
        amount: s.coveredBySubscription
            ? 'Pretplata'
            : s.amount == null
                ? null
                : formatDin(s.amount!),
        extra: s.awaitingPayment
            ? _smallPayButton('Plati', onPay)
            : s.endedAt == null
                ? const StatusPill('U toku', color: AppColors.freeText, background: AppColors.freeBg)
                : null,
      );
}

class _PaymentItem extends StatelessWidget {
  const _PaymentItem(this.p);
  final Payment p;

  @override
  Widget build(BuildContext context) => _HistoryRow(
        icon: p.success ? Icons.credit_card : Icons.credit_card_off,
        iconColor: p.success ? AppColors.freeText : AppColors.occupiedText,
        iconBg: p.success ? AppColors.freeBg : AppColors.occupiedBg,
        title: 'Plaćanje: ${p.purpose.toLowerCase()}',
        subtitle: p.success
            ? '${formatTime(p.createdAt)} · kartica'
            : '${formatTime(p.createdAt)} · ${p.failureReason ?? 'odbijeno'}',
        amount: p.success ? '−${formatDin(p.amount)}' : formatDin(p.amount),
        amountColor: p.success ? AppColors.text : AppColors.occupiedText,
        extra: p.success
            ? null
            : const StatusPill('Neuspešno', color: AppColors.occupiedText, background: AppColors.occupiedBg),
      );
}

class _PenaltyItem extends StatelessWidget {
  const _PenaltyItem(this.p, {required this.onPay});
  final Penalty p;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color bg) = switch (p.status) {
      PenaltyStatus.neplacena => (AppColors.reserved, AppColors.reservedBg),
      PenaltyStatus.placena => (AppColors.freeText, AppColors.freeBg),
      PenaltyStatus.ponistena => (AppColors.inactive, AppColors.inactiveBg),
    };
    return _HistoryRow(
      icon: Icons.warning_amber,
      iconColor: AppColors.reserved,
      iconBg: AppColors.reservedBg,
      title: 'Kazna: ${p.typeLabel.toLowerCase()}',
      subtitle: '${p.lotName} · ${p.spotNumber}${p.reason != null ? '\n${p.reason}' : ''}',
      amount: formatDin(p.amount),
      extra: p.status == PenaltyStatus.neplacena
          ? _smallPayButton('Plati', onPay, color: AppColors.reserved)
          : StatusPill(p.status.label, color: fg, background: bg),
    );
  }
}

class _SubscriptionItem extends StatelessWidget {
  const _SubscriptionItem(this.s);
  final Subscription s;

  @override
  Widget build(BuildContext context) {
    final active = s.status == SubscriptionStatus.aktivna;
    return _HistoryRow(
      icon: Icons.card_membership,
      iconColor: AppColors.primary,
      iconBg: AppColors.primaryLight,
      title: 'Pretplata: ${s.planName}',
      subtitle: '${s.lotName} · ${formatDate(s.startDate)} – ${formatDate(s.endDate)}',
      amount: formatDin(s.price),
      extra: StatusPill(s.status.label,
          color: active ? AppColors.freeText : AppColors.inactive,
          background: active ? AppColors.freeBg : AppColors.inactiveBg),
    );
  }
}

// pitanje da/ne
Future<bool> confirm(BuildContext context, String title, String text, {required String yes}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ne')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
        ],
      ),
    ) ==
    true;
