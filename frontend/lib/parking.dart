import 'package:flutter/foundation.dart';
import 'api.dart';
import 'auth.dart';

// MODELI

// Parking lokacija sa brojem mesta po statusu
// Javlja ekranima da je nesto placeno (parkiranje, kazna, pretplata)
final paymentsChanged = ValueNotifier<int>(0);

class Lot {
  final int id;
  final String name;
  final String address;
  final int capacity;
  final bool active;
  final int totalSpots;
  final int freeSpots;
  final int reservedSpots;
  final int occupiedSpots;
  final int outOfServiceSpots;
  // koordinate i cena po satu
  final double? latitude;
  final double? longitude;
  final double? pricePerHour;

  Lot.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        name = json['name'] as String,
        address = json['address'] as String,
        capacity = (json['capacity'] as num).toInt(),
        active = json['active'] as bool,
        totalSpots = (json['totalSpots'] as num).toInt(),
        freeSpots = (json['freeSpots'] as num).toInt(),
        reservedSpots = (json['reservedSpots'] as num).toInt(),
        occupiedSpots = (json['occupiedSpots'] as num).toInt(),
        outOfServiceSpots = (json['outOfServiceSpots'] as num).toInt(),
        latitude = (json['latitude'] as num?)?.toDouble(),
        longitude = (json['longitude'] as num?)?.toDouble(),
        pricePerHour = (json['pricePerHour'] as num?)?.toDouble();
}

// Status mesta
enum SpotStatus {
  slobodno('SLOBODNO', 'Slobodno'),
  rezervisano('REZERVISANO', 'Rezervisano'),
  zauzeto('ZAUZETO', 'Zauzeto'),
  vanUpotrebe('VAN_UPOTREBE', 'Van upotrebe');

  const SpotStatus(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static SpotStatus fromApi(String value) =>
      values.firstWhere((s) => s.apiValue == value, orElse: () => slobodno);
}

// Jedno parking mesto
class Spot {
  final int id;
  final int lotId;
  final String spotNumber;
  final SpotStatus status;
  final String? outOfServiceReason;

  // popunjeno samo kad se pita za termin
  final bool? availableInInterval;

  Spot.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        lotId = (json['lotId'] as num).toInt(),
        spotNumber = json['spotNumber'] as String,
        status = SpotStatus.fromApi(json['status'] as String),
        outOfServiceReason = json['outOfServiceReason'] as String?,
        availableInInterval = json['availableInInterval'] as bool?;
}

// jedno ocitavanje senzora na mestu
class SensorReading {
  final int id;
  final bool occupied; // true = zauzeto, false = slobodno
  final DateTime receivedAt; // kad je backend primio poruku

  SensorReading.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        occupied = json['occupied'] as bool,
        receivedAt = DateTime.parse(json['receivedAt'] as String).toLocal();
}

// cenovnik lokacije
class PriceList {
  final double pricePerHour;
  final double minCharge;
  final double overstayFine;
  final double noShowFine;
  final DateTime validFrom; // od kada vazi (lokalno vreme)

  PriceList.fromJson(Map<String, dynamic> json)
      : pricePerHour = (json['pricePerHour'] as num).toDouble(),
        minCharge = (json['minCharge'] as num).toDouble(),
        overstayFine = (json['overstayFine'] as num).toDouble(),
        noShowFine = (json['noShowFine'] as num).toDouble(),
        validFrom = DateTime.parse(json['validFrom'] as String).toLocal();
}

// stanja rezervacije
enum ReservationStatus {
  kreirana('KREIRANA', 'Kreirana'),
  potvrdjena('POTVRDJENA', 'Potvrđena'),
  otkazana('OTKAZANA', 'Otkazana'),
  istekla('ISTEKLA', 'Istekla'),
  aktivna('AKTIVNA', 'Parkiranje u toku'),
  placanjeNeuspesno('PLACANJE_NEUSPESNO', 'Plaćanje neuspešno'),
  zavrsena('ZAVRSENA', 'Završena');

  const ReservationStatus(this.apiValue, this.label);
  final String apiValue;
  final String label;

  // vozac moze da otkaze samo rezervaciju pre pocetka parkiranja
  bool get canCancel => this == kreirana || this == potvrdjena;

  static ReservationStatus fromApi(String value) =>
      values.firstWhere((s) => s.apiValue == value, orElse: () => kreirana);
}

// rezervacija
class Reservation {
  final int id;
  final int userId;
  final int lotId;
  final String lotName;
  final int spotId;
  final String spotNumber;
  final String plateNumber;
  final DateTime startAt;
  final DateTime endAt;
  final ReservationStatus status;

  Reservation.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        userId = (json['userId'] as num).toInt(),
        lotId = (json['lotId'] as num).toInt(),
        lotName = json['lotName'] as String,
        spotId = (json['spotId'] as num).toInt(),
        spotNumber = json['spotNumber'] as String,
        plateNumber = json['plateNumber'] as String,
        startAt = DateTime.parse(json['startAt'] as String).toLocal(),
        endAt = DateTime.parse(json['endAt'] as String).toLocal(),
        status = ReservationStatus.fromApi(json['status'] as String);
}

// stanje parkiranja
enum SessionStatus {
  aktivna('AKTIVNA', 'Parkiranje u toku'),
  placanjeNeuspesno('PLACANJE_NEUSPESNO', 'Plaćanje neuspešno'),
  zavrsena('ZAVRSENA', 'Završeno i plaćeno');

  const SessionStatus(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static SessionStatus fromApi(String value) =>
      values.firstWhere((s) => s.apiValue == value, orElse: () => aktivna);
}

// parking sesija - nastaje kad vozac zapocne parkiranje po rezervaciji
class Session {
  final int id;
  final int reservationId;
  final String lotName;
  final String spotNumber;
  final String plateNumber;
  final DateTime startedAt;
  final DateTime? endedAt; // null dok parkiranje traje
  final double? amount; // obracunat iznos
  final SessionStatus status;
  final bool startedByDevice; // parkiranje je zapoceo senzor
  final bool awaitingPayment; // vozilo je izaslo sa parkinga, a placanje jos nije uspelo
  final String? resolutionNote; // napomena operatera
  final bool coveredBySubscription; // pokriveno pretplatom

  Session.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        reservationId = (json['reservationId'] as num).toInt(),
        lotName = json['lotName'] as String,
        spotNumber = json['spotNumber'] as String,
        plateNumber = json['plateNumber'] as String,
        startedAt = DateTime.parse(json['startedAt'] as String).toLocal(),
        endedAt = json['endedAt'] == null
            ? null
            : DateTime.parse(json['endedAt'] as String).toLocal(),
        amount = (json['amount'] as num?)?.toDouble(),
        status = SessionStatus.fromApi(json['status'] as String),
        startedByDevice = json['startedBy'] == 'UREDJAJ',
        awaitingPayment = json['awaitingPayment'] as bool,
        resolutionNote = json['resolutionNote'] as String?,
        coveredBySubscription = json['coveredBySubscriptionId'] != null;
}

// jedan pokusaj placanja (uspesan ili odbijen)
class Payment {
  final int id;
  final int? sessionId;
  final int? penaltyId;
  final int? subscriptionId;
  final double amount;
  final bool success;
  final String? failureReason;
  final DateTime createdAt;

  Payment.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        sessionId = (json['sessionId'] as num?)?.toInt(),
        penaltyId = (json['penaltyId'] as num?)?.toInt(),
        subscriptionId = (json['subscriptionId'] as num?)?.toInt(),
        amount = (json['amount'] as num).toDouble(),
        success = json['status'] == 'USPESNO',
        failureReason = json['failureReason'] as String?,
        createdAt = DateTime.parse(json['createdAt'] as String).toLocal();

  // za sta je placeno
  String get purpose => penaltyId != null
      ? 'Kazna'
      : subscriptionId != null
          ? 'Pretplata'
          : 'Parkiranje';
}

// stanje kazne
enum PenaltyStatus {
  neplacena('NEPLACENA', 'Neplaćena'),
  placena('PLACENA', 'Plaćena'),
  ponistena('PONISTENA', 'Poništena');

  const PenaltyStatus(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static PenaltyStatus fromApi(String value) =>
      values.firstWhere((s) => s.apiValue == value, orElse: () => neplacena);
}

// kazna - izdaje je sistem automatski
class Penalty {
  final int id;
  final String lotName;
  final String spotNumber;
  final String plateNumber;
  final bool overstay; // true = prekoracenje vremena, false = neiskoriscena rezervacija
  final double amount;
  final PenaltyStatus status;
  final String? reason; // obrazlozenje operatera kad je ponisti
  final DateTime createdAt;

  Penalty.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        lotName = json['lotName'] as String,
        spotNumber = json['spotNumber'] as String,
        plateNumber = json['plateNumber'] as String,
        overstay = json['type'] == 'PREKORACENJE',
        amount = (json['amount'] as num).toDouble(),
        status = PenaltyStatus.fromApi(json['status'] as String),
        reason = json['reason'] as String?,
        createdAt = DateTime.parse(json['createdAt'] as String).toLocal();

  String get typeLabel => overstay ? 'Prekoračenje vremena' : 'Neiskorišćena rezervacija';
}

// tip pretplate koji pravi admin
class SubscriptionPlan {
  final int id;
  final int lotId;
  final String lotName;
  final String name;
  final int durationDays;
  final double price;
  final bool active;

  SubscriptionPlan.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        lotId = (json['lotId'] as num).toInt(),
        lotName = json['lotName'] as String,
        name = json['name'] as String,
        durationDays = (json['durationDays'] as num).toInt(),
        price = (json['price'] as num).toDouble(),
        active = json['active'] as bool;
}

// stanje pretplate
enum SubscriptionStatus {
  aktivna('AKTIVNA', 'Aktivna'),
  istekla('ISTEKLA', 'Istekla'),
  otkazana('OTKAZANA', 'Otkazana');

  const SubscriptionStatus(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static SubscriptionStatus fromApi(String value) =>
      values.firstWhere((s) => s.apiValue == value, orElse: () => aktivna);
}

// pretplata koju je vozac kupio
class Subscription {
  final int id;
  final String planName;
  final int lotId;
  final String lotName;
  final double price;
  final DateTime startDate;
  final DateTime endDate;
  final SubscriptionStatus status;

  Subscription.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        planName = json['planName'] as String,
        lotId = (json['lotId'] as num).toInt(),
        lotName = json['lotName'] as String,
        price = (json['price'] as num).toDouble(),
        startDate = DateTime.parse(json['startDate'] as String).toLocal(),
        endDate = DateTime.parse(json['endDate'] as String).toLocal(),
        status = SubscriptionStatus.fromApi(json['status'] as String);
}

// sve sto vozac vidi u istoriji
typedef History = ({
  List<Session> sessions,
  List<Payment> payments,
  List<Penalty> penalties,
  List<Subscription> subscriptions,
});

//


class ParkingApi {
  ParkingApi(this._api);
  final ApiClient _api;

  // GET /api/lots - aktivne lokacije (admin moze da trazi i neaktivne)
  Future<List<Lot>> lots({bool includeInactive = false}) async {
    final list =
        await _api.get(includeInactive ? '/lots?includeInactive=true' : '/lots') as List;
    return list.map((e) => Lot.fromJson(e)).toList();
  }

  // GET /api/lots/{id}/spots - sva mesta na lokaciji
  Future<List<Spot>> spots(int lotId, {DateTime? from, DateTime? to}) async {
    var path = '/lots/$lotId/spots';
    if (from != null && to != null) {
      path += '?from=${_iso(from)}&to=${_iso(to)}';
    }
    final list = await _api.get(path) as List;
    return list.map((e) => Spot.fromJson(e)).toList()
      ..sort((a, b) => compareSpotNumbers(a.spotNumber, b.spotNumber));
  }

  // GET /api/lots/{id}/price-list - vraca null ako lokacija jos nema cenovnik
  Future<PriceList?> priceList(int lotId) async {
    try {
      return PriceList.fromJson(await _api.get('/lots/$lotId/price-list'));
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  // POST /api/reservations - nova rezervacija
  Future<Reservation> createReservation({
    required int spotId,
    required String plateNumber,
    required DateTime startAt,
    required DateTime endAt,
  }) async {
    final json = await _api.post('/reservations', {
      'spotId': spotId,
      'plateNumber': plateNumber.trim(),
      'startAt': startAt.toUtc().toIso8601String(),
      'endAt': endAt.toUtc().toIso8601String(),
    });
    return Reservation.fromJson(json);
  }

  // POST /api/reservations/{id}/extend - produzenje parkiranja koje je u toku (salje se novi kraj)
  Future<Reservation> extendReservation(int reservationId, DateTime newEnd) async =>
      Reservation.fromJson(await _api.post(
          '/reservations/$reservationId/extend', {'endAt': newEnd.toUtc().toIso8601String()}));

  // GET /api/reservations/my - rezervacije vozaca
  Future<List<Reservation>> myReservations() async {
    final list = await _api.get('/reservations/my') as List;
    return list.map((e) => Reservation.fromJson(e)).toList()
      ..sort((a, b) => b.startAt.compareTo(a.startAt));
  }

  // POST /api/reservations/{id}/cancel - otkazivanje rezervacije
  Future<void> cancelReservation(int id) => _api.post('/reservations/$id/cancel');

  // PARKIRANJE I PLACANJE (vozac)

  // GET /api/sessions/my - moja parkiranja
  Future<List<Session>> mySessions() async {
    final list = await _api.get('/sessions/my') as List;
    return list.map((e) => Session.fromJson(e)).toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  }

  // POST /api/sessions/start - pocetak parkiranja po rezervaciji
  Future<Session> startParking(int reservationId) async =>
      Session.fromJson(await _api.post('/sessions/start', {'reservationId': reservationId}));

  // POST /api/sessions/{id}/end - kraj parkiranja, vraca obracunat iznos
  Future<Session> endParking(int sessionId) async =>
      Session.fromJson(await _api.post('/sessions/$sessionId/end'));

  // POST /api/payments - simulirano placanje (decline = "odbijena kartica")
  Future<Payment> pay(int sessionId, {bool decline = false}) async => Payment.fromJson(
      await _api.post('/payments', {'sessionId': sessionId, 'simulateDecline': decline}));

  // GET /api/payments/my - istorija placanja
  Future<List<Payment>> myPayments() async {
    final list = await _api.get('/payments/my') as List;
    return list.map((e) => Payment.fromJson(e)).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  // GET /api/me/history - istorija parkiranja, placanja, kazne i pretplate
  Future<History> history() async {
    final json = await _api.get('/me/history') as Map<String, dynamic>;
    List<T> list<T>(String key, T Function(Map<String, dynamic>) fromJson) =>
        (json[key] as List).map((e) => fromJson(e as Map<String, dynamic>)).toList();
    return (
      sessions: list('sessions', Session.fromJson),
      payments: list('payments', Payment.fromJson),
      penalties: list('penalties', Penalty.fromJson),
      subscriptions: list('subscriptions', Subscription.fromJson),
    );
  }

  // POST /api/payments sa penaltyId - placanje kazne
  Future<Payment> payPenalty(int penaltyId, {bool decline = false}) async => Payment.fromJson(
      await _api.post('/payments', {'penaltyId': penaltyId, 'simulateDecline': decline}));

  // GET /api/subscription-plans - tipovi pretplata (admin moze da trazi i neaktivne)
  Future<List<SubscriptionPlan>> plans({bool includeInactive = false}) async {
    final list = await _api.get(includeInactive
        ? '/subscription-plans?includeInactive=true'
        : '/subscription-plans') as List;
    return list.map((e) => SubscriptionPlan.fromJson(e)).toList()
      ..sort((a, b) => '${a.lotName} ${a.name}'.compareTo('${b.lotName} ${b.name}'));
  }

  // POST /api/subscriptions - kupovina uz simulirano placanje (odbijena kartica)
  Future<Subscription> buySubscription(int planId, {bool decline = false}) async =>
      Subscription.fromJson(
          await _api.post('/subscriptions', {'planId': planId, 'simulateDecline': decline}));

  // GET /api/subscriptions/my - moje pretplate
  Future<List<Subscription>> mySubscriptions() async {
    final list = await _api.get('/subscriptions/my') as List;
    return list.map((e) => Subscription.fromJson(e)).toList()
      ..sort((a, b) => b.startDate.compareTo(a.startDate));
  }

  // POST /api/subscriptions/{id}/cancel - otkazivanje pretplate
  Future<void> cancelSubscription(int id) => _api.post('/subscriptions/$id/cancel');

  // OPERATER I ADMIN

  // GET /api/penalties?status= - kazne po statusu
  Future<List<Penalty>> searchPenalties(PenaltyStatus status) async {
    final list = await _api.get('/penalties?status=${status.apiValue}') as List;
    return list.map((e) => Penalty.fromJson(e)).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  // POST /api/penalties/{id}/void - operater ponistava kaznu uz obrazlozenje
  Future<void> voidPenalty(int id, String reason) =>
      _api.post('/penalties/$id/void', {'reason': reason.trim()});

  // GET /api/sessions?status= - parkiranja (npr sa neuspesnim placanjem)
  Future<List<Session>> searchSessions(SessionStatus status) async {
    final list = await _api.get('/sessions?status=${status.apiValue}') as List;
    return list.map((e) => Session.fromJson(e)).toList();
  }

  // POST /api/sessions/{id}/resolve - operater zatvara slucaj neuspesnog placanja
  Future<void> resolveSession(int sessionId, String note) =>
      _api.post('/sessions/$sessionId/resolve', {'note': note.trim()});

  // GET /api/reservations?lotId=&status=&from=&to= - sve rezervacije
  Future<List<Reservation>> searchReservations(
      {int? lotId, ReservationStatus? status, DateTime? from, DateTime? to}) async {
    final query = [
      if (lotId != null) 'lotId=$lotId',
      if (status != null) 'status=${status.apiValue}',
      if (from != null) 'from=${_iso(from)}',
      if (to != null) 'to=${_iso(to)}',
    ].join('&');
    final list = await _api.get('/reservations?$query') as List;
    return list.map((e) => Reservation.fromJson(e)).toList();
  }

  // PATCH /api/spots/{id}/service-status - mesto van upotrebe / vracanje
  Future<void> setSpotOutOfService(int spotId, bool outOfService, {String? reason}) =>
      _api.patch('/spots/$spotId/service-status', {
        'outOfService': outOfService,
        'reason': reason?.trim(),
      });

  // ADMIN

  // POST /api/lots - nova lokacija
  // latitude/longitude
  Future<void> createLot(String name, String address, int capacity,
          {double? latitude, double? longitude}) =>
      _api.post('/lots', {
        'name': name.trim(),
        'address': address.trim(),
        'capacity': capacity,
        'latitude': latitude,
        'longitude': longitude,
      });

  // PUT /api/lots/{id} - izmena lokacije
  Future<void> updateLot(int lotId, String name, String address, int capacity,
          {double? latitude, double? longitude}) =>
      _api.put('/lots/$lotId', {
        'name': name.trim(),
        'address': address.trim(),
        'capacity': capacity,
        'latitude': latitude,
        'longitude': longitude,
      });

  // POST /api/lots/{id}/activate ili /deactivate
  Future<void> setLotActive(int lotId, bool active) =>
      _api.post('/lots/$lotId/${active ? 'activate' : 'deactivate'}');

  // POST /api/lots/{id}/spots - jedno novo mesto
  Future<void> createSpot(int lotId, String spotNumber) =>
      _api.post('/lots/$lotId/spots', {'spotNumber': spotNumber.trim()});

  // POST /api/lots/{id}/spots/bulk - vise mesta odjednom
  Future<void> createSpots(int lotId, String prefix, int count) =>
      _api.post('/lots/$lotId/spots/bulk', {'prefix': prefix.trim(), 'count': count});

  // PUT /api/spots/{id} - nova oznaka mesta
  Future<void> renameSpot(int spotId, String spotNumber) =>
      _api.put('/spots/$spotId', {'spotNumber': spotNumber.trim()});

  // GET /api/spots/{id}/readings - istorija ocitavanja senzora, najnovije prvo
  Future<List<SensorReading>> readings(int spotId, {int limit = 50}) async {
    final list = await _api.get('/spots/$spotId/readings?limit=$limit') as List;
    return list.map((e) => SensorReading.fromJson(e)).toList();
  }

  // GET /api/price-lists?lotId= - sve verzije cenovnika, najnovija prva
  Future<List<PriceList>> priceHistory(int lotId) async {
    final list = await _api.get('/price-lists?lotId=$lotId') as List;
    return list.map((e) => PriceList.fromJson(e)).toList();
  }

  // PUT /api/price-lists/{lotId} - nova verzija cenovnika
  Future<void> createPriceList(int lotId,
          {required double pricePerHour,
          required double minCharge,
          required double overstayFine,
          required double noShowFine,
          DateTime? validFrom}) =>
      _api.put('/price-lists/$lotId', {
        'pricePerHour': pricePerHour,
        'minCharge': minCharge,
        'overstayFine': overstayFine,
        'noShowFine': noShowFine,
        if (validFrom != null) 'validFrom': validFrom.toUtc().toIso8601String(),
      });

  // POST /api/subscription-plans - nova pretplata
  // ili PUT /api/subscription-plans/{id} - izmena
  // active = false -> tip pretplate vise ne postoji
  Future<void> savePlan(
      {int? id,
      required int lotId,
      required String name,
      required int durationDays,
      required double price,
      bool active = true}) {
    final body = {
      'lotId': lotId,
      'name': name.trim(),
      'durationDays': durationDays,
      'price': price,
      'active': active,
    };
    return id == null
        ? _api.post('/subscription-plans', body)
        : _api.put('/subscription-plans/$id', body);
  }

  // GET /api/users - svi nalozi
  Future<List<User>> users() async {
    final list = await _api.get('/users') as List;
    return list.map((e) => User.fromJson(e)).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  // PUT /api/users/{id}/role - promena uloge (admin ne moze sam sebi)
  Future<void> changeRole(int userId, UserRole role) =>
      _api.put('/users/$userId/role', {'role': role.name.toUpperCase()});

  // Backend ocekuje vreme sa vremenskom zonom
  static String _iso(DateTime t) =>
      Uri.encodeQueryComponent(t.toUtc().toIso8601String());
}

// prikaz datuma i vremena

String _two(int n) => n.toString().padLeft(2, '0');
String formatDate(DateTime t) => '${_two(t.day)}.${_two(t.month)}.${t.year}.';
String formatTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

// iznos u dinarima
String formatDin(double v) =>
    '${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2)} din';

int compareSpotNumbers(String a, String b) {
  final re = RegExp(r'^(.*?)(\d+)$');
  final ma = re.firstMatch(a), mb = re.firstMatch(b);
  if (ma == null || mb == null) return a.compareTo(b);
  final byPrefix = ma.group(1)!.compareTo(mb.group(1)!);
  if (byPrefix != 0) return byPrefix;
  return int.parse(ma.group(2)!).compareTo(int.parse(mb.group(2)!));
}
