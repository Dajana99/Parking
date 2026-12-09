import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../auth.dart';
import '../theme.dart';

// PRIJAVA I REGISTRACIJA

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _register = false; // false = prijava, true = registracija
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {})); // pokazatelj jacine lozinke
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  void _switch(bool register) => setState(() {
        _register = register;
        _error = null;
        _formKey.currentState?.reset();
      });

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final auth = context.read<AuthProvider>();
      if (_register) {
        await auth.register(_name.text, _email.text, _password.text);
      } else {
        await auth.login(_email.text, _password.text);
      }
      // posle uspeha prikazuje se pocetni ekran
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SingleChildScrollView(
        child: Column(
          children: [
            // GORNJI DEO: logo i slika
            Container(
              width: double.infinity,
              color: AppColors.navy,
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(24, 24, 24, 0),
                          child: _Logo(),
                        ),
                        AspectRatio(
                          aspectRatio: 390 / (_register ? 170 : 250),
                          child: ClipRect(child: CustomPaint(painter: _ParkingScenePainter())),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // DONJI DEO: kartica sa formom
            Transform.translate(
              offset: const Offset(0, -36),
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 26, 24, 8),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _register ? 'Napravite nalog' : 'Dobro došli u SmartPark',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _register
                                  ? 'Za minut do prve rezervacije parkinga'
                                  : 'Prijavite se za brzu rezervaciju i navigaciju',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppColors.textMuted),
                            ),
                            const SizedBox(height: 18),
                            _ModeSwitch(register: _register, onChanged: _switch),
                            const SizedBox(height: 18),
                            if (_register) ...[
                              TextFormField(
                                controller: _name,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                    labelText: 'Ime i prezime', prefixIcon: Icon(Icons.person_outline)),
                                validator: (v) {
                                  final name = (v ?? '').trim();
                                  if (name.isEmpty) return 'Ime je obavezno.';
                                  if (name.length > 100) return 'Ime može imati najviše 100 karaktera.';
                                  if (!RegExp(r"^[\p{L} .'-]+$", unicode: true).hasMatch(name)) {
                                    return 'Ime sme da sadrži samo slova, razmak, tačku, apostrof i crticu.';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 12),
                            ],
                            _emailField(_email),
                            const SizedBox(height: 12),
                            if (_register) ...[
                              PasswordField(_password, 'Lozinka', validator: (v) {
                                final p = v ?? '';
                                if (p.length < 8 || p.length > 72) {
                                  return 'Lozinka mora imati između 8 i 72 karaktera.';
                                }
                                return null;
                              }),
                              const SizedBox(height: 8),
                              _PasswordStrength(_password.text),
                              const SizedBox(height: 12),
                              PasswordField(_confirm, 'Ponovi lozinku',
                                  validator: (v) => v != _password.text ? 'Lozinke se ne poklapaju.' : null),
                            ] else
                              PasswordField(_password, 'Lozinka',
                                  validator: (v) => (v ?? '').isEmpty ? 'Unesi lozinku.' : null),
                            const SizedBox(height: 20),
                            if (_error != null) _ErrorBox(_error!),
                            _submitButton(_register ? 'Napravi nalog' : 'Prijavi se', _loading, _submit),
                            const SizedBox(height: 6),
                            TextButton(
                              onPressed: () => _switch(!_register),
                              child: Text(_register
                                  ? 'Već imate nalog? Prijavite se'
                                  : 'Nemate nalog? Napravite nalog besplatno'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// logo
class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.5),
            ),
            child: const Text('P',
                style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('SmartPark', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
              Text('Sve za parkiranje na jednom mestu', style: TextStyle(color: Color(0xFFC7D2FE), fontSize: 13)),
            ],
          ),
        ],
      );
}

// Prijava | Registracija
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.register, required this.onChanged});
  final bool register;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool value) {
      final on = register == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: on ? const [BoxShadow(color: Color(0x1F0F172A), blurRadius: 4, offset: Offset(0, 1))] : null,
            ),
            child: Text(label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                  color: on ? AppColors.primaryDark : AppColors.textMuted,
                )),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0xFFEEF2F7), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [tab('Prijava', false), const SizedBox(width: 4), tab('Registracija', true)]),
    );
  }
}

// pokazatelj jacine lozinke
class _PasswordStrength extends StatelessWidget {
  const _PasswordStrength(this.password);
  final String password;

  @override
  Widget build(BuildContext context) {
    var score = 0;
    if (password.length >= 8) score++;
    if (RegExp(r'\d').hasMatch(password)) score++;
    if (RegExp(r'[A-ZČĆŠĐŽ]').hasMatch(password)) score++;
    if (password.length >= 12 || RegExp(r'[^A-Za-z0-9]').hasMatch(password)) score++;
    if (password.isEmpty) score = 0;
    final (String label, Color color) = switch (score) {
      0 => ('', AppColors.border),
      1 => ('Slaba lozinka', AppColors.occupied),
      2 => ('Srednja lozinka', AppColors.reserved),
      _ => ('Jaka lozinka', AppColors.free),
    };
    return Row(
      children: [
        for (var i = 0; i < 4; i++) ...[
          Expanded(
            child: Container(
              height: 5,
              decoration: BoxDecoration(
                color: i < score ? color : AppColors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
        SizedBox(
          width: 104,
          child: Text(label,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
        ),
      ],
    );
  }
}

// ilustracija
class _ParkingScenePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 390;
    canvas.save();
    canvas.scale(k);
    canvas.translate(0, -62);

    Offset p(double a, double b, [double h = 0]) => Offset(195 + 185 * (a - b), 95 + 95 * (a + b) - h);
    void poly(List<Offset> pts, Color color, {bool stroke = false, double width = 1.6}) {
      final path = Path()..addPolygon(pts, true);
      canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = stroke ? PaintingStyle.stroke : PaintingStyle.fill
            ..strokeWidth = width);
    }

    void line(Offset a, Offset b, Color color, double width) => canvas.drawLine(
        a,
        b,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round);

    // automobil
    void box(double a0, double a1, double b0, double b1, double h0, double h1, Color top, Color left, Color right) {
      poly([p(a0, b1, h0), p(a1, b1, h0), p(a1, b1, h1), p(a0, b1, h1)], left);
      poly([p(a1, b0, h0), p(a1, b1, h0), p(a1, b1, h1), p(a1, b0, h1)], right);
      poly([p(a0, b0, h1), p(a1, b0, h1), p(a1, b1, h1), p(a0, b1, h1)], top);
    }

    void car(double a, double b, Color top, Color left, Color right) {
      box(a, a + 0.11, b, b + 0.26, 3, 15, top, left, right);
      box(a + 0.015, a + 0.095, b + 0.07, b + 0.19, 15, 24, const Color(0xFFDBEAFE), const Color(0xFF1E3A8A),
          const Color(0xFF1E40AF));
    }

    void text(String t, Offset center, double size, Color color, {FontWeight weight = FontWeight.w800}) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontSize: size, fontWeight: weight, color: color)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
    }

    const lineColor = Color(0xB38FA8E8);
    // ivicnjak i asfalt
    poly([p(0, 0), p(1, 0), p(1, 1), p(0, 1)], const Color(0xFF2B4BA8));
    poly([p(.04, .04), p(.96, .04), p(.96, .96), p(.04, .96)], const Color(0xFF122A73));
    // linije parking mesta
    for (final a in [.12, .3, .48, .66, .84]) {
      line(p(a, .1), p(a, .46), lineColor, 1.6);
      line(p(a, .6), p(a, .92), lineColor, 1.6);
    }
    for (var i = 0; i < 6; i++) {
      final a = .08 + i * .15;
      line(p(a, .53), p(a + .07, .53), const Color(0x808FA8E8), 1.6);
    }
    // slobodno mesto (osvetljeno)
    final spot = [p(.485, .11), p(.655, .11), p(.655, .45), p(.485, .45)];
    poly(spot, const Color(0x3822D3EE));
    poly(spot, const Color(0xFF67E8F9), stroke: true);
    // automobili
    car(.335, .15, const Color(0xFFF1F5F9), const Color(0xFF94A3B8), const Color(0xFFCBD5E1));
    car(.695, .64, const Color(0xFFF1F5F9), const Color(0xFF94A3B8), const Color(0xFFCBD5E1));
    car(.155, .64, const Color(0xFF93C5FD), const Color(0xFF2563EB), const Color(0xFF3B82F6));
    // svetlo i pin iznad slobodnog mesta
    final c = p(.57, .28);
    poly([c + const Offset(-14, -58), c + const Offset(14, -58), c + const Offset(30, 0), c + const Offset(-30, 0)],
        const Color(0x2E67E8F9));
    final py = c.dy - 92;
    final pin = Path()
      ..moveTo(c.dx, py + 58)
      ..cubicTo(c.dx - 6, py + 46, c.dx - 24, py + 36, c.dx - 24, py + 18)
      ..arcToPoint(Offset(c.dx + 24, py + 18), radius: const Radius.circular(24), largeArc: true)
      ..cubicTo(c.dx + 24, py + 36, c.dx + 6, py + 46, c.dx, py + 58)
      ..close();
    canvas.drawPath(pin, Paint()..color = AppColors.primary);
    canvas.drawPath(
        pin,
        Paint()
          ..color = const Color(0xFF67E8F9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    canvas.drawCircle(Offset(c.dx, py + 18), 15, Paint()..color = Colors.white);
    text('P', Offset(c.dx, py + 18), 19, AppColors.primary);
    // tabla "PARKING P"
    final s = p(.97, .06);
    canvas.drawRect(Rect.fromLTWH(s.dx - 2, s.dy - 70, 4, 70), Paint()..color = const Color(0xFF94A3B8));
    final board = RRect.fromRectAndRadius(Rect.fromLTWH(s.dx - 30, s.dy - 104, 60, 40), const Radius.circular(6));
    canvas.drawRRect(board, Paint()..color = AppColors.navy);
    canvas.drawRRect(
        board,
        Paint()
          ..color = const Color(0xFF4ADE80)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
    text('PARKING', Offset(s.dx, s.dy - 92), 8, const Color(0xFF86EFAC), weight: FontWeight.w600);
    text('P', Offset(s.dx, s.dy - 76), 17, const Color(0xFF4ADE80));
    // drvece
    for (final (a, b) in [(0.0, .3), (0.0, .75), (1.0, .55)]) {
      final t = p(a, b);
      canvas.drawRect(Rect.fromLTWH(t.dx - 2, t.dy - 14, 4, 14), Paint()..color = const Color(0xFF7C5A3A));
      canvas.drawCircle(t + const Offset(0, -24), 13, Paint()..color = const Color(0xFF22A06B));
      canvas.drawCircle(t + const Offset(-4, -28), 6, Paint()..color = const Color(0x804ADE80));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// Zajednicki delovi za prijavu i registraciju

Widget _emailField(TextEditingController controller) => TextFormField(
      controller: controller,
      keyboardType: TextInputType.emailAddress,
      decoration: const InputDecoration(labelText: 'E-mail', prefixIcon: Icon(Icons.mail_outline)),
      validator: (v) {
        final email = (v ?? '').trim();
        if (email.isEmpty) return 'E-mail je obavezan.';
        if (email.length > 255) return 'E-mail može imati najviše 255 karaktera.';
        if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
          return 'E-mail nije ispravan.';
        }
        return null;
      },
    );

Widget _submitButton(String text, bool loading, VoidCallback onPressed) => FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        elevation: 4,
        shadowColor: AppColors.primary.withValues(alpha: 0.4),
      ),
      child: loading
          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [Text(text), const SizedBox(width: 8), const Icon(Icons.arrow_forward, size: 20)],
            ),
    );

// polje za lozinku
class PasswordField extends StatefulWidget {
  const PasswordField(this.controller, this.label, {this.validator});
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;

  @override
  State<PasswordField> createState() => PasswordFieldState();
}

class PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        obscureText: _hidden,
        validator: widget.validator,
        decoration: InputDecoration(
          labelText: widget.label,
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(
            icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
            onPressed: () => setState(() => _hidden = !_hidden),
          ),
        ),
      );
}

// poruka greske
class _ErrorBox extends StatelessWidget {
  const _ErrorBox(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.occupiedBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(message, style: const TextStyle(color: AppColors.occupiedText)),
      );
}
