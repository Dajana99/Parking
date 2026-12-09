import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../parking.dart';
import '../theme.dart';
import 'lots_screen.dart';

// NOVA REZERVACIJA

class NewReservationScreen extends StatefulWidget {
  const NewReservationScreen({super.key, required this.lot});
  final Lot lot;

  @override
  State<NewReservationScreen> createState() => _NewReservationScreenState();
}

class _NewReservationScreenState extends State<NewReservationScreen> {
  static const _durations = [30, 60, 90, 120, 180, 240, 480, 720, 1440];

  final _formKey = GlobalKey<FormState>();
  final _plate = TextEditingController();

  late DateTime _start = _now();
  int _minutes = 60;
  DateTime get _end => _start.add(Duration(minutes: _minutes));

  List<Spot>? _spots; // mesta sa availableInInterval za izabrani termin
  bool _loadingSpots = true;
  int? _selectedSpotId;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchSpots();
  }

  // podrazumevani pocetak
  static DateTime _now() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, now.hour, now.minute);
  }

  // dugme "Odmah" - pocetak je trenutno vreme
  void _startNow() {
    _start = _now();
    _loadSpots();
  }

  // poziva se kada se promeni tremin
  void _loadSpots() {
    setState(() {
      _loadingSpots = true;
      _selectedSpotId = null;
      _error = null;
    });
    _fetchSpots();
  }

  // proveravamo koja su mesta slobonda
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

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 30)), // najvise 30 dana unapred
    );
    if (date == null) return;
    _start = DateTime(date.year, date.month, date.day, _start.hour, _start.minute);
    _loadSpots();
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start),
    );
    if (time == null) return;
    _start = DateTime(_start.year, _start.month, _start.day, time.hour, time.minute);
    _loadSpots();
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;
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
      await ParkingApi(context.read<ApiClient>()).createReservation(
        spotId: _selectedSpotId!,
        plateNumber: _plate.text,
        startAt: _start,
        endAt: _end,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rezervacija je potvrđena.')));
      Navigator.pop(context, true);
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
    final freeCount = _spots?.where((s) => s.availableInInterval == true).length ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text('Rezervacija – ${widget.lot.name}')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // TERMIN
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.calendar_today),
                    title: const Text('Datum'),
                    trailing: Text(formatDate(_start)),
                    onTap: _pickDate,
                  ),
                  ListTile(
                    leading: const Icon(Icons.schedule),
                    title: const Text('Početak'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(onPressed: _startNow, child: const Text('Odmah')),
                        Text(formatTime(_start)),
                      ],
                    ),
                    onTap: _pickTime,
                  ),
                  ListTile(
                    leading: const Icon(Icons.timelapse),
                    title: const Text('Trajanje'),
                    trailing: DropdownButton<int>(
                      value: _minutes,
                      underline: const SizedBox(),
                      items: [
                        for (final m in _durations)
                          DropdownMenuItem(value: m, child: Text(_durationLabel(m))),
                      ],
                      onChanged: (m) {
                        _minutes = m!;
                        _loadSpots();
                      },
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: const Text('Kraj'),
                    trailing: Text('${formatDate(_end)} ${formatTime(_end)}'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // TABLICE
            TextFormField(
              controller: _plate,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Registarska oznaka',
                hintText: 'npr. NS-123-AB',
                prefixIcon: Icon(Icons.directions_car),
              ),
              validator: (v) {
                final plate = (v ?? '').trim();
                if (plate.isEmpty) return 'Registarska oznaka je obavezna.';
                if (!RegExp(r'^[A-Za-z0-9ČĆŠĐŽčćšđž -]{2,15}$').hasMatch(plate)) {
                  return 'Dozvoljena su slova, brojevi, razmak i crtica (2–15 znakova).';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),

            // IZBOR MESTA
            Text('Izaberite mesto', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            if (_loadingSpots)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_spots != null) ...[
              Text('Slobodno u ovom terminu: $freeCount od ${_spots!.length}'),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in _spots!)
                    _SelectableSpot(
                      spot: s,
                      selected: s.id == _selectedSpotId,
                      onTap: () => setState(() => _selectedSpotId = s.id),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 24),

            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(_error!),
              ),

            FilledButton(
              onPressed: _selectedSpotId == null || _saving ? null : _submit,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              child: _saving
                  ? const SizedBox(
                      width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Potvrdi rezervaciju'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Ako ne stignete u roku od 15 minuta od početka, rezervacija ističe '
              'i naplaćuje se kazna za neiskorišćenu rezervaciju.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

// boja mesta
class _SelectableSpot extends StatelessWidget {
  const _SelectableSpot({required this.spot, required this.selected, required this.onTap});
  final Spot spot;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final available = spot.availableInInterval == true;
    return InkWell(
      onTap: available ? onTap : null,
      child: Container(
        width: 64,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: available ? Colors.green : Colors.grey.shade400,
          borderRadius: BorderRadius.circular(8),
          border: selected ? Border.all(color: Colors.black, width: 3) : null,
        ),
        child: selected
            ? const Icon(Icons.check, color: Colors.white)
            : Text(spot.spotNumber,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }
}

// MOJE REZERVACIJE
// i pocetka i kraj parkiranja i placanje

// parkiranje moze da pocne najranije 15 min pre pocetka rezervacije
const _earlyStart = Duration(minutes: 15);

class MyReservationsScreen extends StatefulWidget {
  const MyReservationsScreen({super.key});

  @override
  State<MyReservationsScreen> createState() => _MyReservationsScreenState();
}

class _MyReservationsScreenState extends State<MyReservationsScreen> {
  // rezervacije i parkiranja (sesije) - sesija se uparuje sa rezervacijom po reservationId
  late Future<(List<Reservation>, Map<int, Session>)> _data;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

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

  // kraj parkiranja i prozor za placanje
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
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorView(snapshot.error!, onRetry: _refresh);
          }
          final (list, sessions) = snapshot.data!;
          if (list.isEmpty) {
            return const Center(child: Text('Nemate nijednu rezervaciju.'));
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final r in list)
                  _ReservationCard(
                    r,
                    session: sessions[r.id],
                    onCancel: () => _cancel(r),
                    onStart: () => _start(r),
                    onEnd: () => _end(sessions[r.id]!),
                    onPay: () => _pay(sessions[r.id]!),
                  ),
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

class _ReservationCard extends StatelessWidget {
  const _ReservationCard(this.r,
      {required this.session,
      required this.onCancel,
      required this.onStart,
      required this.onEnd,
      required this.onPay});
  final Reservation r;
  final Session? session; // null dok parkiranje nije zapoceto
  final VoidCallback onCancel, onStart, onEnd, onPay;

  @override
  Widget build(BuildContext context) {
    final sameDay = formatDate(r.startAt) == formatDate(r.endAt);
    final end = sameDay ? formatTime(r.endAt) : '${formatDate(r.endAt)} ${formatTime(r.endAt)}';
    final s = session;
    // ako je vozilo izaslo, a nije placeno, status rezervacije je i dalje "u toku"
    final waiting = s != null && s.awaitingPayment;
    final label = s != null && s.awaitingPayment && s.status == SessionStatus.aktivna
        ? 'Čeka plaćanje'
        : r.status.label;
    final color = waiting ? Colors.orange : reservationStatusColor(r.status);

    final now = DateTime.now();
    final canStart = r.status == ReservationStatus.potvrdjena &&
        !now.isBefore(r.startAt.subtract(_earlyStart)) &&
        now.isBefore(r.endAt);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('${r.lotName} – mesto ${r.spotNumber}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(label, style: TextStyle(color: color)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('${formatDate(r.startAt)} ${formatTime(r.startAt)} – $end'),
            Text('Tablice: ${r.plateNumber}'),
            if (s != null) ...[
              Text('Parkirano od ${formatTime(s.startedAt)}'
                  '${s.endedAt != null ? ' do ${formatTime(s.endedAt!)}' : ''}'
                  '${s.startedByDevice ? ' (senzor)' : ''}'),
              if (s.coveredBySubscription)
                const Text('Pokriveno pretplatom – bez naplate',
                    style: TextStyle(fontWeight: FontWeight.bold))
              else if (s.amount != null)
                Text('${s.status == SessionStatus.zavrsena ? 'Plaćeno' : 'Za plaćanje'}: '
                    '${formatDin(s.amount!)}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              if (s.resolutionNote != null) Text('Napomena operatera: ${s.resolutionNote}'),
            ],
            if (r.status == ReservationStatus.potvrdjena && !canStart && now.isBefore(r.startAt))
              Text('Parkiranje možete započeti od '
                  '${formatTime(r.startAt.subtract(_earlyStart))}.',
                  style: const TextStyle(color: Colors.grey)),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
              spacing: 8,
              children: [
                if (r.status.canCancel)
                  TextButton.icon(
                      icon: const Icon(Icons.close), label: const Text('Otkaži'), onPressed: onCancel),
                if (canStart)
                  FilledButton.icon(
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Započni parkiranje'),
                      onPressed: onStart),
                if (s != null && s.status == SessionStatus.aktivna && s.endedAt == null)
                  FilledButton.icon(
                      icon: const Icon(Icons.stop),
                      label: const Text('Završi parkiranje'),
                      onPressed: onEnd),
                if (waiting)
                  FilledButton.icon(
                      icon: const Icon(Icons.payment), label: const Text('Plati'), onPressed: onPay),
              ],
            ),
            ),
          ],
        ),
      ),
    );
  }
}

// PLACANJE

// prozor za simulirano placanje - isti za parkiranje, kaznu i pretplatu
Future<bool> payDialog(
  BuildContext context, {
  required String title,
  required String subtitle,
  required double amount,
  required Future<(bool, String)> Function(bool decline) pay,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  var decline = false;
  var paying = false;

  final result = await showDialog<(bool, String)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle),
            const SizedBox(height: 8),
            Text('Iznos: ${formatDin(amount)}', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text('Plaćanje je simulirano, podaci o kartici se ne unose.'),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: decline,
              onChanged: paying ? null : (v) => setState(() => decline = v!),
              title: const Text('Simuliraj odbijenu karticu'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: paying ? null : () => Navigator.pop(ctx), child: const Text('Kasnije')),
          FilledButton(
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
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Plati'),
          ),
        ],
      ),
    ),
  );

  if (result == null) return false;
  final (success, message) = result;
  messenger.showSnackBar(SnackBar(
    backgroundColor: success ? Colors.green : Colors.red,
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

// placanje parkiranja
Future<bool> payParking(BuildContext context, Session s) {
  final api = ParkingApi(context.read<ApiClient>());
  return payDialog(context,
      title: 'Plaćanje parkiranja',
      subtitle: '${s.lotName} – mesto ${s.spotNumber}',
      amount: s.amount ?? 0,
      pay: (decline) async => _paymentResult(await api.pay(s.id, decline: decline)));
}

// placanje kazne
Future<bool> payPenalty(BuildContext context, Penalty p) {
  final api = ParkingApi(context.read<ApiClient>());
  return payDialog(context,
      title: 'Plaćanje kazne',
      subtitle: '${p.typeLabel}\n${p.lotName} – mesto ${p.spotNumber}',
      amount: p.amount,
      pay: (decline) async => _paymentResult(await api.payPenalty(p.id, decline: decline)));
}

// ISTORIJA PARKIRANJA, KAZNI, PLACANJA I PRETPLATA

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<History> _data;

  @override
  void initState() {
    super.initState();
    _data = ParkingApi(context.read<ApiClient>()).history();
  }

  Future<void> _refresh() async {
    setState(() {
      _data = ParkingApi(context.read<ApiClient>()).history();
    });
    await _data;
  }

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('Istorija i kazne')),
      body: FutureBuilder(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _refresh);
          final h = snapshot.data!;
          // ukupno uspesno placeno
          final total = h.payments.where((p) => p.success).fold(0.0, (sum, p) => sum + p.amount);
          final unpaid = h.penalties.where((p) => p.status == PenaltyStatus.neplacena).length;

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // KAZNE - prve, jer neplacenu kaznu treba platiti
                Text('Kazne${unpaid > 0 ? ' · neplaćenih: $unpaid' : ''}', style: title),
                if (h.penalties.isEmpty) const Text('Nemate kazni.'),
                for (final p in h.penalties)
                  Card(
                    child: ListTile(
                      leading: Icon(Icons.gavel,
                          color: p.status == PenaltyStatus.neplacena ? Colors.red : Colors.grey),
                      title: Text(p.typeLabel),
                      subtitle: Text('${p.lotName} – mesto ${p.spotNumber} · '
                          '${formatDate(p.createdAt)}\n'
                          '${p.status.label}'
                          '${p.reason != null ? ' – ${p.reason}' : ''}'),
                      isThreeLine: true,
                      trailing: p.status == PenaltyStatus.neplacena
                          ? FilledButton(
                              onPressed: () async {
                                await payPenalty(context, p);
                                _refresh();
                              },
                              child: Text('Plati ${formatDin(p.amount)}'))
                          : Text(formatDin(p.amount),
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                const Divider(height: 32),
                Text('Parkiranja (${h.sessions.length})', style: title),
                if (h.sessions.isEmpty) const Text('Još niste parkirali.'),
                for (final s in h.sessions)
                  Card(
                    child: ListTile(
                      title: Text('${s.lotName} – mesto ${s.spotNumber}'),
                      subtitle: Text('${formatDate(s.startedAt)} ${formatTime(s.startedAt)}'
                          '${s.endedAt != null ? ' – ${formatTime(s.endedAt!)}' : ' – u toku'}'
                          ' · ${s.plateNumber}\n'
                          '${s.awaitingPayment ? 'Čeka plaćanje' : s.status.label}'
                          '${s.coveredBySubscription ? ' · pokriveno pretplatom' : ''}'),
                      isThreeLine: true,
                      trailing: s.awaitingPayment
                          ? FilledButton(
                              onPressed: () async {
                                await payParking(context, s);
                                _refresh();
                              },
                              child: Text('Plati ${formatDin(s.amount ?? 0)}'))
                          : Text(s.amount == null ? '' : formatDin(s.amount!),
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                const Divider(height: 32),
                Text('Plaćanja · ukupno plaćeno ${formatDin(total)}', style: title),
                if (h.payments.isEmpty) const Text('Nema plaćanja.'),
                for (final p in h.payments)
                  ListTile(
                    leading: Icon(p.success ? Icons.check_circle : Icons.cancel,
                        color: p.success ? Colors.green : Colors.red),
                    title: Text('${p.purpose} · ${formatDin(p.amount)}'),
                    subtitle: Text('${formatDate(p.createdAt)} ${formatTime(p.createdAt)}'
                        '${p.success ? '' : ' · ${p.failureReason ?? 'odbijeno'}'}'),
                  ),
                const Divider(height: 32),
                Text('Pretplate', style: title),
                if (h.subscriptions.isEmpty) const Text('Nemate pretplata.'),
                for (final s in h.subscriptions)
                  ListTile(
                    leading: const Icon(Icons.card_membership),
                    title: Text('${s.planName} · ${s.lotName}'),
                    subtitle: Text('${formatDate(s.startDate)} – ${formatDate(s.endDate)} · '
                        '${s.status.label}'),
                    trailing: Text(formatDin(s.price)),
                  ),
              ],
            ),
          );
        },
      ),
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
