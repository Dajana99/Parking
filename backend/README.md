# SmartPark – backend

Java 21, Spring Boot 3.5, Maven, PostgreSQL + Flyway, Spring Security + JWT.

## Pokretanje lokalno

1. Napravi `.env` od primera i upiši vrednosti (lozinku baze i JWT tajnu):

       cp .env.example .env
       openssl rand -base64 48      # rezultat nalepi u JWT_SECRET

2. Podigni bazu i MQTT broker (potreban Docker Desktop):

       docker compose up -d

3. Pokreni backend:

       mvn spring-boot:run

   Ili sve u Docker-u (baza, broker i backend):

       docker compose --profile app up -d --build

   Ako su u `.env` postavljeni `ADMIN_EMAIL` i `ADMIN_PASSWORD`, pri prvom pokretanju se pravi
   administrator (registracija uvek pravi vozača). Ostale uloge administrator dodeljuje preko `/api/users`.

Aplikacija se podiže na http://localhost:8080, a Swagger UI je na
http://localhost:8080/swagger-ui.html. Flyway sam pravi tabele pri prvom pokretanju.

## IoT simulator (F3)

Simulator (`iot/simulator`) glumi senzore na parking mestima i brojač vozila na ulazu/izlazu. Mesta čita sa
backend-a, pa backend mora da radi. Rezervacije i plaćanja pravi nalog vozača `simulator@demo.rs`, koji se sam
registruje pri prvom pokretanju (drugi nalog vozača: `SIM_EMAIL` i `SIM_PASSWORD` u `.env`).
Komande se pokreću iz foldera `backend`. Posle izmene simulatora prvo: `docker compose --profile sim build simulator`.

    docker compose --profile sim run --rm simulator auto                            # normalan dan (Parking FIN)
    docker compose --profile sim run --rm simulator auto --scenario guzva           # gužva
    docker compose --profile sim run --rm simulator auto --scenario kvar            # kvar senzora
    docker compose --profile sim run --rm simulator auto --lokacija "Parking Plaza" # druga lokacija
    docker compose --profile sim run --rm simulator zauzmi "Parking FIN" A3         # vozilo je stalo na A3
    docker compose --profile sim run --rm simulator oslobodi "Parking FIN" A3       # vozilo je otišlo

| Scenario | Šta se dešava |
|---|---|
| `normalan` | Vozila dolaze sa rezervacijom, senzor započinje i završava parkiranje, pa se ono plati |
| `guzva` | Parking se brzo puni, deo vozila dolazi bez rezervacije, a kad nema mesta vozilo uđe i odmah izađe |
| `kvar` | Jedan senzor ćuti (vozilo na tom mestu vidi samo brojač), a jedan treperi |

Poruke brojača idu na temu `smartpark/{lotId}/counters/ulaz-1/events`, `type` je `ENTRY`, `EXIT` ili `HEARTBEAT`:

    {"deviceId":"brojac-3","type":"ENTRY","ts":1766070000000,"seq":42,"sig":""}

Sve poruke na brokeru se vide sa:

    docker exec smartpark-mosquitto mosquitto_sub -v -t "smartpark/#"

## Testovi

    mvn test

Integracioni testovi pokreću PostgreSQL preko Testcontainers-a, pa Docker mora da radi.

## Autentifikacija (FR-01, FR-02)

| Metoda | Putanja | Telo | Odgovor |
|---|---|---|---|
| POST | `/api/auth/register` | `{"name","email","password"}` | 201 + token; 400; 409 ako e-mail postoji |
| POST | `/api/auth/login` | `{"email","password"}` | 200 + token; 400; 401 |
| POST | `/api/auth/logout` | – | 204 (klijent briše token) |
| GET | `/api/me` | – | 200 podaci o prijavljenom korisniku; 401 bez tokena |

Odgovor na registraciju i prijavu:

```json
{
  "token": "eyJhbGciOi...",
  "tokenType": "Bearer",
  "expiresIn": 3600,
  "user": { "id": 1, "name": "Ana Anić", "email": "ana@example.com", "role": "VOZAC", "createdAt": "..." }
}
```

Svaki zaštićeni zahtev šalje zaglavlje `Authorization: Bearer <token>`.
Greške imaju oblik `{"status", "error", "message", "path", "fieldErrors"?}`.

Uloge: `VOZAC`, `OPERATER`, `ADMINISTRATOR`. Registracija uvek pravi vozača; ostale uloge dodeljuje administrator (FR-05).

## Lokacije i mapa (FR-06, FR-07)

| Metoda | Putanja | Ko | Telo | Odgovor |
|---|---|---|---|---|
| GET | `/api/lots` | svi prijavljeni | – | aktivne lokacije (admin: `?includeInactive=true`) |
| GET | `/api/lots/{id}` | svi prijavljeni | – | jedna lokacija |
| POST | `/api/lots` | admin | `{"name","address","capacity","latitude"?,"longitude"?}` | 201; 400 neispravne koordinate |
| PUT | `/api/lots/{id}` | admin | isto kao POST | 200; bez koordinata ostaju postojeće |

Svaka lokacija u odgovoru ima i polja za mapu:
`latitude`, `longitude` (WGS84, `null` dok admin ne označi lokaciju na mapi) i
`pricePerHour` iz trenutno važećeg cenovnika (`null` ako cenovnik još ne postoji).
Koordinate se šalju zajedno: širina od -90 do 90, dužina od -180 do 180 (migracija `V4__koordinate_lokacija.sql`).

Migracija `V5__parking_lokacije_kragujevac.sql` pri prvom pokretanju upisuje 10 parking lokacija u centru
Kragujevca i okolini (Centar, Velika pijaca, FIN, Klinički centar, Plaza, Autobuska stanica, Stadion Čika Dača,
Šumarice, Sajmište, Aerodrom): koordinate za mapu, parking mesta u redovima po 10 (A1–A10, B1–B10, ...),
cenovnik od 50 do 120 din/h i mesečnu pretplatu. Koordinate su približne; admin ih pomera klikom na mapu.
Lokacija sa istim nazivom koja već postoji se ne dira.

## Parkiranje i plaćanje (FR-13, FR-14, FR-16, FR-17, FR-18)

Tok jednog parkiranja:

    rezervacija POTVRDJENA
      └─ POST /api/sessions/start ──► AKTIVNA (mesto ZAUZETO)
           └─ POST /api/sessions/{id}/end ──► obračun, mesto se oslobađa, čeka se plaćanje
                └─ POST /api/payments ──► USPESNO: ZAVRSENA
                                     └──► NEUSPESNO: PLACANJE_NEUSPESNO ──► ponovo /api/payments
                                                                        └─► operater: /resolve

| Metoda | Putanja | Ko | Telo | Odgovor |
|---|---|---|---|---|
| POST | `/api/sessions/start` | vozač | `{"reservationId"}` | 201 sesija; 403 tuđa rezervacija; 409 van vremenskog prozora / već započeto |
| POST | `/api/sessions/{id}/end` | vozač | – | 200 sesija sa `amount`; 409 ako parkiranje nije u toku |
| GET | `/api/sessions/my` | vozač | – | moja parkiranja |
| GET | `/api/sessions/{id}` | vlasnik, operater, admin | – | jedno parkiranje |
| GET | `/api/sessions?status=` | operater, admin | – | podrazumevano otvorena (AKTIVNA i PLACANJE_NEUSPESNO) |
| POST | `/api/sessions/{id}/resolve` | operater, admin | `{"note"}` | PLACANJE_NEUSPESNO → ZAVRSENA; 409 za drugo stanje |
| POST | `/api/payments` | vozač | `{"sessionId", "simulateDecline"?}` | 201, `status` je `USPESNO` ili `NEUSPESNO`; 409 ako je plaćeno ili parkiranje traje |
| GET | `/api/payments/my` | vozač | – | moja plaćanja |

### Produženje parkiranja

| Metoda | Putanja | Ko | Telo | Odgovor |
|---|---|---|---|---|
| POST | `/api/reservations/{id}/extend` | vozač | `{"endAt"}` – novi kraj | 200 rezervacija sa novim `endAt`; 400; 403 tuđa rezervacija; 409 |

`{id}` je ID rezervacije (u sesiji polje `reservationId`), a `endAt` je nov krajnji trenutak, ne broj minuta:
sadašnji kraj (`reservedUntil`) + 30 min, 1 h ili 2 h.

- 400 – novi kraj nije posle sadašnjeg ili bi cela rezervacija trajala duže od 24 h;
- 409 – mesto je u produženom periodu već rezervisano, parkiranje nije u toku, ili je od kraja
  rezervacije prošlo više od tolerancije za prekoračenje (10 min), pa kazna ne može da se izbegne.

Produženje se ne plaća posebno: pri završetku se naplaćuje stvarno trajanje parkiranja.

Obračun (FR-16): naplaćuje se svaki započeti minut po ceni iz cenovnika koji je važio na
početku parkiranja, a najmanje `min_charge`. Ako je iznos 0, parkiranje se zatvara odmah.

Plaćanje je simulirano: `"simulateDecline": true` glumi odbijenu karticu, a
`smartpark.payment.decline-above` odbija sve iznose iznad granice (0 = isključeno).
Odbijeno plaćanje vraća 201 sa `status: NEUSPESNO` (ne grešku), da bi pokušaj ostao zapisan.

Plaćanje kazne ide istim putem: `POST /api/payments` sa `{"penaltyId", "simulateDecline"?}`
(popunjava se tačno jedno od `sessionId` i `penaltyId`).

## Pretplate (FR-20 do FR-22)

| Metoda | Putanja | Ko | Telo | Odgovor |
|---|---|---|---|---|
| GET | `/api/subscription-plans?lotId=` | svi prijavljeni | – | aktivni tipovi pretplata (admin: `&includeInactive=true`) |
| POST | `/api/subscription-plans` | admin | `{"lotId","name","durationDays","price","active"?}` | 201 |
| PUT | `/api/subscription-plans/{id}` | admin | isto | izmena; `active: false` povlači plan iz ponude |
| POST | `/api/subscriptions` | vozač | `{"planId","simulateDecline"?}` | 201 AKTIVNA; 402 odbijena kartica; 409 već postoji aktivna za lokaciju |
| GET | `/api/subscriptions/my` | vozač | – | moje pretplate |
| POST | `/api/subscriptions/{id}/cancel` | vozač | – | OTKAZANA (bez povraćaja) |

Pretplata važi od trenutka kupovine `durationDays` dana. Važeća pretplata za lokaciju pokriva
celu cenu parkiranja koje je počelo u periodu važenja (iznos 0, `coveredBySubscriptionId`);
kazne se i dalje plaćaju. Istekle pretplate planer prebacuje u ISTEKLA.

## Kazne (FR-23, FR-24)

| Metoda | Putanja | Ko | Telo | Odgovor |
|---|---|---|---|---|
| GET | `/api/penalties/my` | vozač | – | moje kazne |
| GET | `/api/penalties?status=` | operater, admin | – | podrazumevano NEPLACENA |
| POST | `/api/penalties/{id}/void` | operater | `{"reason"}` | PONISTENA; 409 ako je plaćena ili već poništena |

Kazne nastaju automatski, iznos je iz cenovnika lokacije:

- `NEISKORISCENA_REZERVACIJA` (`no_show_fine`) – rezervacija je istekla jer vozač nije stigao;
- `PREKORACENJE` (`overstay_fine`) – parkiranje je završeno više od
  `smartpark.penalty.overstay-tolerance-minutes` (podrazumevano 10) posle kraja rezervacije.

## IoT: napad na nezaštićenu komunikaciju (F3)

Skripta `iot/napad` pokazuje zašto faza C (TLS, lozinke, HMAC potpis) treba da postoji: dok toga nema,
svako ko se poveže na broker može da prisluškuje, lažira i ponavlja poruke senzora. Pušta se SAMO na
lokalnom brokeru, iz foldera `backend`:

    docker compose --profile napad run --rm napad njuskaj                      # ispisuje sav saobraćaj (nije šifrovan)
    docker compose --profile napad run --rm napad lazno-slobodno 3 123         # lažno "slobodno" za mesto (lotId spotId)
    docker compose --profile napad run --rm napad lazno-zauzeto  3 123         # lažno "zauzeto"
    docker compose --profile napad run --rm napad ponovi                       # snimi pravu poruku pa je pošalji ponovo

`lotId` i `spotId` se pročitaju iz `njuskaj` (vide se u temi `smartpark/{lotId}/spots/{spotId}/occupancy`).
U fazi C isti napad prestaje da radi: broker traži lozinku i TLS, a backend odbija poruke bez ispravnog potpisa.

## IoT: istorija očitavanja i broj vozila (F3)

| Metoda | Putanja | Ko | Telo | Odgovor |
|---|---|---|---|---|
| GET | `/api/lots/{id}/vehicles` | operater, admin | – | `{lotId, vehicles, lastSeenAt}`; 404 nepoznata lokacija |
| GET | `/api/spots/{id}/readings?limit=` | operater, admin | – | `[{id, occupied, deviceTs, receivedAt}]`, najnovije prvo; 404 nepoznato mesto |

`limit` je od 1 do 200, podrazumevano 50. Heartbeat poruke se ne prikazuju.

`vehicles` je broj vozila po brojaču: ulaz dodaje, izlaz oduzima. Posle prekida dužeg od
`smartpark.iot.silence-minutes` (3) kreće se od broja mesta koja su po senzorima zauzeta.
Novo mesto odmah dobija senzor `senzor-{spotId}`, a nova lokacija brojač `brojac-{lotId}` (tema `ulaz-1`).

## IoT: upozorenja (F3)

| Metoda | Putanja | Ko | Telo | Odgovor |
|---|---|---|---|---|
| GET | `/api/alerts?status=` | operater, admin | – | najnovija prva, najviše 200; bez statusa sva nezatvorena |
| POST | `/api/alerts/{id}/acknowledge` | operater, admin | – | OTVORENO → POTVRDJENO; 409 za drugo stanje |
| POST | `/api/alerts/{id}/close` | operater, admin | `{"note"}` | POTVRDJENO → ZATVORENO; 400 bez napomene; 409 za drugo stanje |

Upozorenje: `{id, type, lotId, lotName, spotId, spotNumber, message, status, createdAt, acknowledgedAt, closedAt, resolutionNote}`.
`spotId` i `spotNumber` su `null` kad se upozorenje odnosi na brojač ili na celu lokaciju.

| `type` | Kada nastaje |
|---|---|
| `ZAUZETO_BEZ_REZERVACIJE` | senzor javi zauzeto, a nema važeće rezervacije |
| `TREPERENJE` | senzor promeni stanje bar 6 puta za 60 s |
| `SENZOR_CUTI` | uređaj se ne javlja duže od 3 min dok ostali rade; ako ćute svi, jedno upozorenje za lokaciju |
| `NESLAGANJE_BROJACA` | broj vozila po brojaču nije jednak broju zauzetih mesta po senzorima |

Za isti kvar postoji najviše jedno nezatvoreno upozorenje. Brojač se poredi sa senzorima tek kad se 5 s niko ne
kreće, a senzor koji treperi se ne računa. Kad operater zatvori neslaganje, brojač kreće od stanja senzora.
Granice se menjaju u `application.properties` (`smartpark.iot.*`). Sva pravila se probaju scenarijem `kvar`.

## Moj nalog i nalozi (FR-04, FR-05, FR-19)

| Metoda | Putanja | Ko | Telo | Odgovor |
|---|---|---|---|---|
| PUT | `/api/me` | svi | `{"name","currentPassword"?,"newPassword"?}` | 200; 400 pogrešna trenutna lozinka |
| DELETE | `/api/me` | svi | `{"password"}` | 204; 400 pogrešna lozinka; 409 parkiranje u toku ili neplaćena kazna |
| GET | `/api/me/history` | vozač | – | `{sessions, payments, penalties, subscriptions}` |
| GET | `/api/users?role=` | admin | – | spisak naloga |
| PUT | `/api/users/{id}/role` | admin | `{"role"}` | nova uloga važi odmah; 409 za sopstveni nalog |

Brisanje naloga (spec. 8.2): briše se red u `users` (ime, e-mail, heš lozinke), registarske
oznake se menjaju u `OBRISANO`, buduće rezervacije i aktivne pretplate se otkazuju, a veza
rezervacija i pretplata sa korisnikom postaje NULL – iznosi ostaju za izveštaje.
