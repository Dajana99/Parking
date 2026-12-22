import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';

// na koliko se ekrani sami osvezavaju
const refreshInterval = Duration(seconds: 5);

// osvezavanje ekrana u pozadini
mixin AutoRefresh<T extends StatefulWidget> on State<T> {
  Timer? _refreshTimer;
  bool _refreshing = false;

  Future<void> autoRefresh();

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(refreshInterval, (_) => _tick());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _tick() async {
    // ne osvezava se dok je preko ekrana otvoren popup ili druga stranica
    if (_refreshing || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _refreshing = true;
    try {
      await autoRefresh();
    } catch (_) {
      // ostaje poslednje poznato stanje, sledeci pokusaj je za par sekundi
    } finally {
      _refreshing = false;
    }
  }

  // za ekrane sa FutureBuilder-om: stari podaci se vide dok ne stignu novi.\
  Future<void> silentRefresh<D>(
    Future<D> Function() current,
    Future<D> Function() load,
    void Function(Future<D>) apply,
  ) async {
    final before = current();
    Future<D> next;
    try {
      next = Future.value(await load());
    } on ApiException catch (e) {
      if (e.statusCode != 401) rethrow;
      // prijava je istekla - to korisnik mora da vidi
      next = Future<D>.error(e)..ignore();
    }
    // ako je u medjuvremenu krenulo drugo ucitavanje, ovaj odgovor je zastareo
    if (!mounted || !identical(before, current())) return;
    setState(() {
      apply(next);
    });
  }
}
