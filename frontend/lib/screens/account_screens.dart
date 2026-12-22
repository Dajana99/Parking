import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../auth.dart';
import '../auto_refresh.dart';
import '../parking.dart';
import '../theme.dart';
import 'auth_screens.dart';
import 'lots_screen.dart';
import 'reservation_screens.dart';
import 'staff_screens.dart';

// VOZAC: pretplate i profil

// PRETPLATE - ponuda, kupovina i moje pretplate

class SubscriptionsScreen extends StatefulWidget {
  const SubscriptionsScreen({super.key});

  @override
  State<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends State<SubscriptionsScreen> with AutoRefresh<SubscriptionsScreen> {
  late Future<(List<SubscriptionPlan>, List<Subscription>)> _data;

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

  Future<(List<SubscriptionPlan>, List<Subscription>)> _load() async =>
      (await _api.plans(), await _api.mySubscriptions());

  Future<void> _refresh() async {
    setState(() {
      _data = _load();
    });
    await _data;
  }

  // kupovina uz simulirano placanje
  Future<void> _buy(SubscriptionPlan plan) async {
    final api = _api;
    await payDialog(
      context,
      title: 'Kupovina pretplate',
      subtitle: '${plan.name}\n${plan.lotName} · ${plan.durationDays} dana',
      amount: plan.price,
      pay: (decline) async {
        try {
          final sub = await api.buySubscription(plan.id, decline: decline);
          return (true, 'Pretplata je aktivna do ${formatDate(sub.endDate)}.');
        } on ApiException catch (e) {
          if (e.statusCode == 402) return (false, '${e.message}. Možete pokušati ponovo.');
          rethrow;
        }
      },
    );
    _refresh();
  }

  Future<void> _cancel(Subscription s) async {
    final ok = await confirm(context, 'Otkazivanje pretplate',
        'Otkazati pretplatu „${s.planName}” za ${s.lotName}? Novac se ne vraća.',
        yes: 'Otkaži pretplatu');
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.cancelSubscription(s.id);
      messenger.showSnackBar(const SnackBar(content: Text('Pretplata je otkazana.')));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('Pretplate')),
      body: FutureBuilder(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return ErrorView(snapshot.error!, onRetry: _refresh);
          final (plans, mine) = snapshot.data!;
          // lokacije na kojima vozac vec ima aktivnu pretplatu - tu ne moze da kupi novu
          final activeLots = {
            for (final s in mine)
              if (s.status == SubscriptionStatus.aktivna) s.lotId
          };

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('Dok pretplata važi, parkiranje na toj lokaciji se ne naplaćuje.'),
                const SizedBox(height: 16),
                Text('Moje pretplate', style: title),
                if (mine.isEmpty) const Text('Nemate pretplata.'),
                for (final s in mine)
                  Card(
                    child: ListTile(
                      leading: Icon(Icons.card_membership,
                          color: s.status == SubscriptionStatus.aktivna ? AppColors.free : AppColors.inactive),
                      title: Text('${s.planName} · ${s.lotName}'),
                      subtitle: Text('${formatDate(s.startDate)} – ${formatDate(s.endDate)}'
                          ' · ${s.status.label}'),
                      trailing: s.status == SubscriptionStatus.aktivna
                          ? TextButton(onPressed: () => _cancel(s), child: const Text('Otkaži'))
                          : null,
                    ),
                  ),
                const Divider(height: 32),
                Text('Ponuda', style: title),
                if (plans.isEmpty) const Text('Trenutno nema pretplata u ponudi.'),
                for (final p in plans)
                  Card(
                    child: ListTile(
                      title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${p.lotName} · ${p.durationDays} dana'),
                      trailing: activeLots.contains(p.lotId)
                          ? const Text('već imate', style: TextStyle(color: AppColors.inactive))
                          : FilledButton(
                              onPressed: () => _buy(p), child: Text('Kupi ${formatDin(p.price)}')),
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

// PROFIL - izmena imena i lozinke, brisanje naloga

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: context.read<AuthProvider>().user!.name);
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _repeat = TextEditingController();
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<AuthProvider>().updateProfile(_name.text,
          currentPassword: _current.text, newPassword: _new.text);
      messenger.showSnackBar(SnackBar(
          content: Text(_new.text.isEmpty ? 'Ime je sačuvano.' : 'Ime i lozinka su sačuvani.')));
      _current.clear();
      _new.clear();
      _repeat.clear();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _saving = false);
  }

  // brisanje naloga trazi lozinku
  // odbija se ako je parkiranje u toku ili ima neplacenih kazni
  Future<void> _delete() async {
    final auth = context.read<AuthProvider>();
    final password = TextEditingController();
    final deleted = await showFormDialog(
      context,
      title: 'Brisanje naloga',
      fields: [
        const Text('Lični podaci se brišu, a istorija plaćanja ostaje bez vašeg imena. '
            'Ovo se ne može poništiti.'),
        PasswordField(password, 'Lozinka za potvrdu',
            validator: (v) => (v ?? '').isEmpty ? 'Unesite lozinku.' : null),
      ],
      saveLabel: 'Obriši nalog',
      onSave: () => auth.deleteAccount(password.text),
    );
    if (!deleted || !mounted) return;
    Navigator.popUntil(context, (route) => route.isFirst);
    await auth.forgetUser();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    if (user == null) return const SizedBox(); // nalog je upravo obrisan
    final title = Theme.of(context).textTheme.titleMedium;

    return Scaffold(
      appBar: AppBar(title: const Text('Lični podaci')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const IconTile(Icons.mail_outline, size: 40),
                title: Text(user.email, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(user.role.label),
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Ime i prezime'),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty) return 'Ime je obavezno.';
                if (t.length > 100) return 'Ime može imati najviše 100 karaktera.';
                return null;
              },
            ),
            const SizedBox(height: 24),
            Text('Promena lozinke (nije obavezno)', style: title),
            PasswordField(_current, 'Trenutna lozinka',
                validator: (v) =>
                    _new.text.isNotEmpty && (v ?? '').isEmpty ? 'Unesite trenutnu lozinku.' : null),
            PasswordField(_new, 'Nova lozinka', validator: (v) {
              final p = v ?? '';
              if (p.isNotEmpty && (p.length < 8 || p.length > 72)) {
                return 'Lozinka mora imati između 8 i 72 karaktera.';
              }
              return null;
            }),
            PasswordField(_repeat, 'Ponovi novu lozinku',
                validator: (v) => v != _new.text ? 'Lozinke se ne poklapaju.' : null),
            const SizedBox(height: 16),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Sačuvaj'),
            ),
            const Divider(height: 48),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.occupiedText,
                side: const BorderSide(color: Color(0xFFFCA5A5), width: 1.5),
              ),
              icon: const Icon(Icons.delete_forever),
              label: const Text('Obriši nalog'),
              onPressed: _delete,
            ),
          ],
        ),
      ),
    );
  }
}
