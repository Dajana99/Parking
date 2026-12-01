# SmartPark – backend

Java 21, Spring Boot 3.5, Maven, PostgreSQL + Flyway, Spring Security + JWT.

## Pokretanje lokalno

1. Napravi `.env` od primera i upiši vrednosti (lozinku baze i JWT tajnu):

       cp .env.example .env
       openssl rand -base64 48      # rezultat nalepi u JWT_SECRET

2. Podigni bazu (potreban Docker Desktop):

       docker compose up -d

3. Pokreni backend:

       mvn spring-boot:run

Aplikacija se podiže na http://localhost:8080, a Swagger UI je na
http://localhost:8080/swagger-ui.html. Flyway sam pravi tabele pri prvom pokretanju.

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

Obračun (FR-16): naplaćuje se svaki započeti minut po ceni iz cenovnika koji je važio na
početku parkiranja, a najmanje `min_charge`. Ako je iznos 0, parkiranje se zatvara odmah.

Plaćanje je simulirano: `"simulateDecline": true` glumi odbijenu karticu, a
`smartpark.payment.decline-above` odbija sve iznose iznad granice (0 = isključeno).
Odbijeno plaćanje vraća 201 sa `status: NEUSPESNO` (ne grešku), da bi pokušaj ostao zapisan.
