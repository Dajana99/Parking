"""Simulator uredjaja na parkingu (F3): senzori na mestima i brojac vozila na ulazu/izlazu.

Senzor mesta, tema smartpark/{lotId}/spots/{spotId}/occupancy:
  {"deviceId":"senzor-12","type":"OCCUPANCY","occupied":true,"ts":...,"seq":...,"sig":""}
  {"deviceId":"senzor-12","type":"HEARTBEAT","ts":...,"seq":...,"sig":""}

Brojac, tema smartpark/{lotId}/counters/ulaz-1/events (type je ENTRY, EXIT ili HEARTBEAT):
  {"deviceId":"brojac-3","type":"ENTRY","ts":...,"seq":...,"sig":""}

Vozilo prvo prodje pored brojaca, pa stane na mesto. Kad odlazi, oslobodi mesto, pa prodje pored brojaca.

  python simulator.py auto                        normalan dan: vozila dolaze sa rezervacijom
  python simulator.py auto --scenario guzva       parking se brzo puni, neki dolaze bez rezervacije
  python simulator.py auto --scenario kvar        jedan senzor cuti, jedan treperi
  python simulator.py zauzmi "Parking FIN" A3     jedno vozilo je stalo na mesto
  python simulator.py oslobodi "Parking FIN" A3   vozilo je otislo

Spisak mesta cita sa backend-a. Rezervacije i placanja pravi obican nalog vozaca (simulator@demo.rs),
koji se sam registruje pri prvom pokretanju.
"""
import argparse
import heapq
import itertools
import json
import os
import random
import signal
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

import paho.mqtt.client as mqtt

DEFAULT_EMAIL = "simulator@demo.rs"
API_URL = os.getenv("SIM_API_URL", "http://localhost:8080")
EMAIL = os.getenv("SIM_EMAIL", DEFAULT_EMAIL)
PASSWORD = os.getenv("SIM_PASSWORD", "demo1234")
MQTT_HOST = os.getenv("SIM_MQTT_HOST", "localhost")
MQTT_PORT = int(os.getenv("SIM_MQTT_PORT", "1883"))
RETRY_S = 5
DRIVE_S = 2  # voznja od ulaza do mesta, i od mesta do izlaza

# razmak = sekundi izmedju dva dolaska, najvise = vozila odjednom, bez_rezervacije = udeo takvih vozila
SCENARIOS = {
    "normalan": {"razmak": 10, "najvise": 10, "bez_rezervacije": 0},
    "guzva": {"razmak": 2, "najvise": 500, "bez_rezervacije": 0.15},
    "kvar": {"razmak": 10, "najvise": 5, "bez_rezervacije": 0},
}


class Api:
    """Pozivi ka backend-u u ime vozaca; token se obnavlja kad istekne."""

    def __init__(self):
        self.token = None

    def _request(self, path, body=None):
        headers = {"Content-Type": "application/json"}
        if self.token:
            headers["Authorization"] = f"Bearer {self.token}"
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(API_URL + path, data=data, headers=headers)
        with urllib.request.urlopen(req, timeout=10) as resp:
            return json.load(resp)

    def login(self):
        self.token = None
        account = {"email": EMAIL, "password": PASSWORD}
        try:
            self.token = self._request("/api/auth/login", account)["token"]
        except urllib.error.HTTPError as e:
            if e.code != 401 or EMAIL != DEFAULT_EMAIL:
                raise
            # prvo pokretanje, ili je demo skripta obrisala nalog
            self.token = self._request("/api/auth/register", {"name": "Simulator vozila", **account})["token"]

    def call(self, path, body=None):
        if self.token is None:
            self.login()
        try:
            return self._request(path, body)
        except urllib.error.HTTPError as e:
            if e.code != 401:
                raise
            self.login()
            return self._request(path, body)

    def find_lot(self, name):
        lots = self.call("/api/lots")
        for lot in lots:
            if lot["name"].lower() == name.lower():
                return lot
        sys.exit(f"Nema lokacije '{name}'. Postoje: " + ", ".join(lot["name"] for lot in lots))

    def spots(self, lot_id):
        return self.call(f"/api/lots/{lot_id}/spots")

    def reserve(self, spot, duration):
        now = datetime.now(timezone.utc)
        plate = f"KG-{random.randint(100, 999)}-{random.choice('ABCDEFGH')}{random.choice('ABCDEFGH')}"
        body = {"spotId": spot["id"], "plateNumber": plate,
                "startAt": now.isoformat(), "endAt": (now + duration).isoformat()}
        return self.call("/api/reservations", body)["id"]

    def cancel(self, reservation_id):
        self.call(f"/api/reservations/{reservation_id}/cancel", {})

    def pay_finished(self):
        for session in self.call("/api/sessions/my"):
            if session["awaitingPayment"]:
                self.call("/api/payments", {"sessionId": session["id"]})
                log(session["spotNumber"], f"placeno {session['amount']} din")


class Devices:
    """Salje MQTT poruke u ime senzora i brojaca."""

    def __init__(self):
        self.last_seq = 0
        self.client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
        self.client.on_disconnect = self._on_disconnect

    def connect(self):
        while True:
            try:
                self.client.connect(MQTT_HOST, MQTT_PORT)
                break
            except OSError as e:
                print(f"MQTT broker {MQTT_HOST}:{MQTT_PORT} nije dostupan ({e}), novi pokusaj za {RETRY_S} s")
                time.sleep(RETRY_S)
        self.client.loop_start()  # posle prekida se sam ponovo povezuje

    @staticmethod
    def _on_disconnect(client, userdata, flags, reason, properties):
        if reason.is_failure:
            print(f"Veza sa brokerom je prekinuta ({reason}), ponovo se povezujem")

    def _send(self, topic, device_id, fields):
        now_ms = int(time.time() * 1000)
        # seq krece od trenutnog vremena, pa raste i kad se simulator ponovo pokrene
        self.last_seq = max(self.last_seq + 1, now_ms)
        message = {"deviceId": device_id, **fields,
                   "ts": now_ms, "seq": self.last_seq, "sig": ""}  # potpis dolazi u fazi C
        return self.client.publish(topic, json.dumps(message), qos=1)

    def _sensor(self, spot, fields):
        return self._send(f"smartpark/{spot['lotId']}/spots/{spot['id']}/occupancy", f"senzor-{spot['id']}", fields)

    def occupancy(self, spot, occupied):
        log(spot["spotNumber"], "ZAUZETO" if occupied else "slobodno")
        return self._sensor(spot, {"type": "OCCUPANCY", "occupied": occupied})

    def sensor_heartbeat(self, spot):
        return self._sensor(spot, {"type": "HEARTBEAT"})

    def counter(self, lot_id, kind):
        """kind: ENTRY (vozilo je uslo), EXIT (izaslo) ili HEARTBEAT."""
        if kind != "HEARTBEAT":
            log("brojac", "ulaz" if kind == "ENTRY" else "izlaz")
        return self._send(f"smartpark/{lot_id}/counters/ulaz-1/events", f"brojac-{lot_id}", {"type": kind})

    def close(self):
        self.client.disconnect()
        self.client.loop_stop()


class Simulation:
    """Vozila koja sama dolaze i odlaze. Sve sto treba da se desi stoji u redu, poredjano po vremenu."""

    def __init__(self, api, devices, args):
        self.api, self.devices, self.args = api, devices, args
        self.lot = wait_for_api(lambda: api.find_lot(args.lokacija))
        self.spots = wait_for_api(lambda: api.spots(self.lot["id"]))
        self.queue = []
        self.order = itertools.count()  # da red ne poredi funkcije kad je vreme isto
        self.cars = {}  # spotId -> {"spot", "reservation", "parked"}
        self.silent = self.flickering = None  # pokvareni senzori (scenario kvar)
        self.flicker_on = False

    def at(self, delay, action, *params):
        heapq.heappush(self.queue, (time.time() + delay, next(self.order), action, params))

    def run(self):
        print(f"{self.lot['name']}: {len(self.spots)} senzora i brojac, scenario {self.args.scenario}, "
              f"novo vozilo na oko {self.args.razmak:g} s (Ctrl+C za kraj)")
        self.at(0, self.heartbeats)
        if self.args.scenario == "kvar":
            self.break_sensors()
        self.at(1, self.arrivals)
        self.at(3, self.payments)
        try:
            while True:
                when, _, action, params = self.queue[0]
                time.sleep(max(0.0, when - time.time()))
                heapq.heappop(self.queue)
                self.attempt(action, *params)
        finally:
            self.empty_lot()

    @staticmethod
    def attempt(action, *params):
        """Kad backend odbije zahtev ili ne odgovara, simulacija ide dalje."""
        try:
            action(*params)
        except urllib.error.HTTPError as e:
            if e.code == 403:
                sys.exit(f"Nalog {EMAIL} ne sme da rezervise. SIM_EMAIL mora biti nalog vozaca.")
            print(f"Backend je odbio zahtev (HTTP {e.code})")
        except OSError as e:
            print(f"Backend nije dostupan ({e})")

    # ---- ponavlja se

    def heartbeats(self):
        self.at(self.args.heartbeat, self.heartbeats)
        self.devices.counter(self.lot["id"], "HEARTBEAT")
        for spot in self.spots:
            if spot is not self.silent:
                self.devices.sensor_heartbeat(spot)

    def payments(self):
        self.at(5, self.payments)
        self.api.pay_finished()

    def arrivals(self):
        self.at(random.uniform(0.5, 1.5) * self.args.razmak, self.arrivals)
        if len(self.cars) >= self.args.najvise:
            return
        broken = [s["id"] for s in (self.silent, self.flickering) if s]
        free = [s for s in self.api.spots(self.lot["id"])
                if s["status"] == "SLOBODNO" and s["id"] not in self.cars and s["id"] not in broken]
        if not free:
            log("brojac", "nema slobodnih mesta, vozilo se okrece")
            self.devices.counter(self.lot["id"], "ENTRY")
            self.at(2 * DRIVE_S, self.devices.counter, self.lot["id"], "EXIT")
            return
        spot = random.choice(free)
        reservation = None
        if random.random() >= self.args.bez_rezervacije:
            stay = timedelta(seconds=self.args.zadrzavanje[1])
            reservation = self.api.reserve(spot, max(timedelta(hours=1), stay + timedelta(minutes=15)))
        self.cars[spot["id"]] = {"spot": spot, "reservation": reservation, "parked": False}
        self.devices.counter(self.lot["id"], "ENTRY")
        self.at(DRIVE_S, self.park, spot)

    # ---- jedno vozilo

    def park(self, spot):
        self.cars[spot["id"]]["parked"] = True
        self.devices.occupancy(spot, True)
        self.at(random.uniform(*self.args.zadrzavanje), self.leave, spot)

    def leave(self, spot):
        self.cars[spot["id"]]["parked"] = False
        self.cars[spot["id"]]["reservation"] = None  # iskoriscena je
        self.devices.occupancy(spot, False)
        self.at(DRIVE_S, self.drive_out, spot)

    def drive_out(self, spot):
        self.devices.counter(self.lot["id"], "EXIT")
        del self.cars[spot["id"]]

    # ---- kvar

    def break_sensors(self):
        free = [s for s in self.spots if s["status"] == "SLOBODNO"]
        if len(free) < 2:
            sys.exit("Za scenario kvar trebaju bar dva slobodna mesta.")
        self.silent, self.flickering = random.sample(free, 2)
        log(self.silent["spotNumber"], "KVAR: senzor cuti, a na mestu stoji vozilo koje je samo brojac video")
        log(self.flickering["spotNumber"], "KVAR: senzor treperi")
        self.devices.counter(self.lot["id"], "ENTRY")
        self.at(5, self.flicker)

    def flicker(self):
        self.at(random.uniform(1, 3), self.flicker)
        self.flicker_on = not self.flicker_on
        self.devices.occupancy(self.flickering, self.flicker_on)

    # ---- kraj

    def empty_lot(self):
        """Sva vozila odlaze, da mesta i brojac ne ostanu zauzeti kad se simulator ugasi."""
        print("Vozila napustaju parking...")
        if self.silent:
            self.devices.counter(self.lot["id"], "EXIT")
        if self.flicker_on:
            self.devices.occupancy(self.flickering, False)
        for car in self.cars.values():
            if car["parked"]:
                self.devices.occupancy(car["spot"], False)
            elif car["reservation"]:
                self.attempt(self.api.cancel, car["reservation"])
            self.devices.counter(self.lot["id"], "EXIT").wait_for_publish(2)
        # vozila koja su usla, a nisu nasla mesto
        for _, _, action, params in self.queue:
            if action == self.devices.counter:
                action(*params).wait_for_publish(2)
        time.sleep(1.5)  # backend za to vreme zavrsi parkiranja
        self.attempt(self.api.pay_finished)


def log(who, what):
    print(f"{time.strftime('%H:%M:%S')}  {who:>6}  {what}")


def wait_for_api(action):
    """Backend se podize sporije od simulatora, pa se ceka dok ne odgovori."""
    while True:
        try:
            return action()
        except urllib.error.HTTPError as e:
            if e.code in (400, 401, 403, 409):
                sys.exit(f"Prijava na backend nije uspela za {EMAIL} (HTTP {e.code}). "
                         "Proverite SIM_EMAIL i SIM_PASSWORD.")
            print(f"Backend je vratio HTTP {e.code}, novi pokusaj za {RETRY_S} s")
        except OSError as e:
            print(f"Backend {API_URL} nije dostupan ({e}), novi pokusaj za {RETRY_S} s")
        time.sleep(RETRY_S)


def run_single(api, devices, args):
    """Jedno vozilo, za probu i prezentaciju. Rezervaciju pravi vozac u aplikaciji."""
    lot = wait_for_api(lambda: api.find_lot(args.lokacija))
    spots = wait_for_api(lambda: api.spots(lot["id"]))
    spot = next((s for s in spots if s["spotNumber"].lower() == args.mesto.lower()), None)
    if spot is None:
        sys.exit(f"Na lokaciji {lot['name']} nema mesta {args.mesto}.")
    if args.komanda == "zauzmi":
        sent = [devices.counter(lot["id"], "ENTRY"), devices.occupancy(spot, True)]
    else:
        sent = [devices.occupancy(spot, False), devices.counter(lot["id"], "EXIT")]
    for info in sent:
        info.wait_for_publish(10)
        if not info.is_published():
            sys.exit("Broker nije potvrdio poruku.")


def parse_args():
    parser = argparse.ArgumentParser(description="Simulator senzora i brojaca vozila")
    commands = parser.add_subparsers(dest="komanda", required=True)

    auto = commands.add_parser("auto", help="vozila sama dolaze i odlaze")
    auto.add_argument("--lokacija", default="Parking FIN")
    auto.add_argument("--scenario", choices=SCENARIOS, default="normalan")
    auto.add_argument("--razmak", type=float, help="prosecan broj sekundi izmedju dva dolaska")
    auto.add_argument("--najvise", type=int, help="najvise vozila odjednom")
    auto.add_argument("--bez-rezervacije", type=float, help="udeo vozila bez rezervacije, od 0 do 1")
    auto.add_argument("--zadrzavanje", type=float, nargs=2, default=(30, 120), metavar=("OD", "DO"),
                      help="koliko sekundi vozilo ostaje")
    auto.add_argument("--heartbeat", type=float, default=60, help="na koliko sekundi se uredjaji javljaju")

    for name, text in (("zauzmi", "vozilo je stalo na mesto"), ("oslobodi", "vozilo je otislo")):
        single = commands.add_parser(name, help=text)
        single.add_argument("lokacija")
        single.add_argument("mesto")

    args = parser.parse_args()
    if args.komanda == "auto":
        # sta nije zadato u komandi, uzima se iz scenarija
        for key, value in SCENARIOS[args.scenario].items():
            if getattr(args, key) is None:
                setattr(args, key, value)
    return args


def main():
    args = parse_args()
    # "docker stop" salje SIGTERM - gasimo se isto kao na Ctrl+C
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    devices = Devices()
    try:
        devices.connect()
        if args.komanda == "auto":
            Simulation(Api(), devices, args).run()
        else:
            run_single(Api(), devices, args)
    except KeyboardInterrupt:
        print("Simulator je zaustavljen")
    finally:
        devices.close()


if __name__ == "__main__":
    main()
