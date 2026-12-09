import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../auth.dart';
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

class _OperatorDashboardScreenState extends State<OperatorDashboardScreen> {
  (List<Lot>, int, int)? _data; // parkinzi, neuspela placanja, neplacene kazne
  Object? _error;
  DateTime? _updatedAt;
  Timer? _timer;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _fetch();
    // stanje mesta se menja (rezervacije, kasnije senzori) - osvezi na 30 s
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _fetch());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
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
        _updatedAt = DateTime.now();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _fetch();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pregled parkinga'),
            Text(
              _updatedAt == null ? 'Danas, ${now.day}.${now.month}.' : 'Ažurirano u ${formatTime(_updatedAt!)}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.textMuted),
            ),
          ],
        ),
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

class _StaffLotsScreenState extends State<StaffLotsScreen> {
  late Future<List<Lot>> _lots;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _lots = _load();
  }

  Future<List<Lot>> _load() => _api.lots(includeInactive: widget.admin);

  Future<void> _refresh() async {
    setState(() {
      _lots = _load();
    });
    await _lots;
  }

  // nova lokacija ili izmena postojece
  Future<void> _editLot([Lot? lot]) async {
    final name = TextEditingController(text: lot?.name);
    final address = TextEditingController(text: lot?.address);
    final capacity = TextEditingController(text: lot?.capacity.toString());
    final saved = await showFormDialog(
      context,
      title: lot == null ? 'Nova lokacija' : 'Izmena lokacije',
      fields: [
        TextFormField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Naziv'),
          validator: (v) => _required(v, 'Naziv', max: 100),
        ),
        TextFormField(
          controller: address,
          decoration: const InputDecoration(labelText: 'Adresa'),
          validator: (v) => _required(v, 'Adresa', max: 255),
        ),
        TextFormField(
          controller: capacity,
          decoration: const InputDecoration(labelText: 'Kapacitet (broj mesta)'),
          keyboardType: TextInputType.number,
          validator: (v) => _intInRange(v, 1, 5000),
        ),
      ],
      onSave: () => lot == null
          ? _api.createLot(name.text, address.text, int.parse(capacity.text))
          : _api.updateLot(lot.id, name.text, address.text, int.parse(capacity.text)),
    );
    if (saved) _refresh();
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
              label: const Text('Nova lokacija'),
            )
          : null,
      body: FutureBuilder(
        future: _lots,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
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

// UPRAVLJANJE LOKACIJOM

class ManageLotScreen extends StatefulWidget {
  const ManageLotScreen({super.key, required this.lot, required this.admin});
  final Lot lot;
  final bool admin;

  @override
  State<ManageLotScreen> createState() => _ManageLotScreenState();
}

class _ManageLotScreenState extends State<ManageLotScreen> {
  late Future<(List<Spot>, List<PriceList>)> _data;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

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

  // klik na mesto - panel odozdo sa stanjem i akcijama
  void _spotActions(Spot spot) {
    final out = spot.status == SpotStatus.vanUpotrebe;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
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
          if (snapshot.connectionState != ConnectionState.done) {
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
                  const Divider(height: 40),
                  Row(children: [
                    Expanded(
                        child: Text('Cenovnik', style: Theme.of(context).textTheme.titleMedium)),
                    FilledButton.icon(
                      onPressed: () => _newPriceList(current),
                      icon: const Icon(Icons.price_change_outlined),
                      label: const Text('Novi cenovnik'),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  if (prices.isEmpty)
                    const Text('Lokacija još nema cenovnik – vozači ne mogu da rezervišu dok se ne doda.'),
                  for (final p in prices)
                    Card(
                      child: ListTile(
                        title: Text('${formatDin(p.pricePerHour)}/h, minimum ${formatDin(p.minCharge)}'),
                        subtitle: Text('Kazne: prekoračenje ${formatDin(p.overstayFine)}, '
                            'neiskorišćena rezervacija ${formatDin(p.noShowFine)}\n'
                            'Važi od ${formatDate(p.validFrom)} ${formatTime(p.validFrom)}'),
                        isThreeLine: true,
                        trailing: Text(
                          identical(p, current) ? 'važi' : (p.validFrom.isAfter(now) ? 'budući' : 'stari'),
                          style: TextStyle(
                              color: identical(p, current) ? AppColors.free : AppColors.inactive,
                              fontWeight: FontWeight.bold),
                        ),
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

class _ReservationsSearchScreenState extends State<ReservationsSearchScreen> {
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
                if (snapshot.connectionState != ConnectionState.done) {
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
                      Text('Pronađeno: ${list.length}'),
                      for (final r in list)
                        Card(
                          child: ListTile(
                            title: Text('${r.lotName} – mesto ${r.spotNumber}',
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(
                                '${formatDate(r.startAt)} ${formatTime(r.startAt)} – '
                                '${formatDate(r.endAt)} ${formatTime(r.endAt)}\n'
                                'Tablice: ${r.plateNumber} · korisnik #${r.userId}'),
                            isThreeLine: true,
                            trailing: Text(r.status.label,
                                style: TextStyle(color: reservationStatusColor(r.status))),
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

class _FailedPaymentsScreenState extends State<FailedPaymentsScreen> {
  late Future<List<Session>> _sessions;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _sessions = _api.searchSessions(SessionStatus.placanjeNeuspesno);
  }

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
          if (snapshot.connectionState != ConnectionState.done) {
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

class _PenaltiesScreenState extends State<PenaltiesScreen> {
  PenaltyStatus _status = PenaltyStatus.neplacena;
  late Future<List<Penalty>> _penalties;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _penalties = _api.searchPenalties(_status);
  }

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
                if (snapshot.connectionState != ConnectionState.done) {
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

class _PlansScreenState extends State<PlansScreen> {
  late Future<(List<SubscriptionPlan>, List<Lot>)> _data;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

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
        final ready = snapshot.connectionState == ConnectionState.done && !snapshot.hasError;
        return Scaffold(
          appBar: AppBar(title: const Text('Tipovi pretplata')),
          floatingActionButton: ready
              ? FloatingActionButton.extended(
                  onPressed: () => _edit(snapshot.data!.$2),
                  icon: const Icon(Icons.add),
                  label: const Text('Novi tip'),
                )
              : null,
          body: () {
            if (snapshot.connectionState != ConnectionState.done) {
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
                  for (final p in plans)
                    Card(
                      color: p.active ? null : Colors.grey.shade200,
                      child: ListTile(
                        title: Text(p.name + (p.active ? '' : ' (nije u ponudi)'),
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${p.lotName} · ${p.durationDays} dana · ${formatDin(p.price)}'),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) => v == 'edit' ? _edit(lots, p) : _toggleActive(p),
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: 'edit', child: Text('Izmeni')),
                            PopupMenuItem(
                                value: 'toggle',
                                child: Text(p.active ? 'Povuci iz ponude' : 'Vrati u ponudu')),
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

class _UsersScreenState extends State<UsersScreen> {
  late Future<List<User>> _users;

  ParkingApi get _api => ParkingApi(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    _users = _api.users();
  }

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

  @override
  Widget build(BuildContext context) {
    final me = context.read<AuthProvider>().user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Nalozi i uloge')),
      body: FutureBuilder(
        future: _users,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _refresh);
          final list = snapshot.data!;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('Ukupno naloga: ${list.length}. Novi korisnici se registruju kao vozači.'),
                const SizedBox(height: 8),
                for (final u in list)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(u.name + (u.id == me.id ? ' (vi)' : '')),
                      subtitle: Text(u.email),
                      // admin ne moze sam sebi da promeni ulogu
                      trailing: u.id == me.id
                          ? Text(u.role.label)
                          : DropdownButton<UserRole>(
                              value: u.role,
                              items: [
                                for (final r in UserRole.values)
                                  DropdownMenuItem(value: r, child: Text(r.label)),
                              ],
                              onChanged: (r) => _changeRole(u, r!),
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

