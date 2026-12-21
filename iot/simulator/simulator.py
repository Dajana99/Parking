"""Simulator senzora zauzetosti parking mesta (F3).

Svako mesto na lokaciji ima virtuelni senzor koji salje MQTT poruke na temu
smartpark/{lotId}/spots/{spotId}/occupancy:

  {"deviceId":"senzor-12","type":"OCCUPANCY","occupied":true,"ts":...,"seq":...,"sig":""}
  {"deviceId":"senzor-12","type":"HEARTBEAT","ts":...,"seq":...,"sig":""}

Spisak lokacija i mesta simulator cita sa backend-a (nalog operatera).

  python simulator.py auto                        vozila sama dolaze i odlaze
  python simulator.py zauzmi "Parking FIN" A3     vozilo je stalo na mesto
  python simulator.py oslobodi "Parking FIN" A3   vozilo je otislo
"""
import argparse
import json
import os
import random
import signal
import sys
import time
import urllib.error
import urllib.request

import paho.mqtt.client as mqtt

API_URL = os.getenv("SIM_API_URL", "http://localhost:8080")
EMAIL = os.getenv("SIM_EMAIL", "operater@demo.rs")
PASSWORD = os.getenv("SIM_PASSWORD", "demo1234")
MQTT_HOST = os.getenv("SIM_MQTT_HOST", "localhost")
MQTT_PORT = int(os.getenv("SIM_MQTT_PORT", "1883"))
RETRY_S = 5


class Api:
    """Cita lokacije i mesta sa backend-a; token se obnavlja kad istekne."""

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
        self.token = self._request("/api/auth/login", {"email": EMAIL, "password": PASSWORD})["token"]

    def get(self, path):
        if self.token is None:
            self.login()
        try:
            return self._request(path)
        except urllib.error.HTTPError as e:
            if e.code != 401:
                raise
            self.login()
            return self._request(path)

    def find_lot(self, name):
        lots = self.get("/api/lots")
        for lot in lots:
            if lot["name"].lower() == name.lower():
                return lot
        sys.exit(f"Nema lokacije '{name}'. Postoje: " + ", ".join(lot["name"] for lot in lots))

    def spots(self, lot_id):
        return self.get(f"/api/lots/{lot_id}/spots")


class Sensors:
    """Salje poruke u ime senzora na mestima."""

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

    def _next_seq(self, now_ms):
        # seq krece od trenutnog vremena, pa raste i kad se simulator ponovo pokrene
        self.last_seq = max(self.last_seq + 1, now_ms)
        return self.last_seq

    def _send(self, spot, fields):
        now_ms = int(time.time() * 1000)
        message = {"deviceId": f"senzor-{spot['id']}", **fields,
                   "ts": now_ms, "seq": self._next_seq(now_ms), "sig": ""}  
        topic = f"smartpark/{spot['lotId']}/spots/{spot['id']}/occupancy"
        return self.client.publish(topic, json.dumps(message), qos=1)

    def occupancy(self, spot, occupied):
        print(f"{time.strftime('%H:%M:%S')}  {spot['spotNumber']:>4}  {'ZAUZETO' if occupied else 'slobodno'}")
        return self._send(spot, {"type": "OCCUPANCY", "occupied": occupied})

    def heartbeat(self, spot):
        return self._send(spot, {"type": "HEARTBEAT"})

    def close(self):
        self.client.disconnect()
        self.client.loop_stop()


def wait_for_api(action):
    """Backend se podize sporije od simulatora, pa se ceka dok ne odgovori."""
    while True:
        try:
            return action()
        except urllib.error.HTTPError as e:
            if e.code in (400, 401, 403):
                sys.exit(f"Prijava na backend nije uspela za {EMAIL} (HTTP {e.code}). "
                         "Proverite SIM_EMAIL i SIM_PASSWORD, ili pokrenite demo skriptu.")
            print(f"Backend je vratio HTTP {e.code}, novi pokusaj za {RETRY_S} s")
        except OSError as e:
            print(f"Backend {API_URL} nije dostupan ({e}), novi pokusaj za {RETRY_S} s")
        time.sleep(RETRY_S)


def run_auto(api, sensors, args):
    """Vozila dolaze samo na mesta koja su slobodna, rezervisana se ne diraju."""
    lot = wait_for_api(lambda: api.find_lot(args.lokacija))
    spots = wait_for_api(lambda: api.spots(lot["id"]))
    print(f"{lot['name']}: {len(spots)} senzora, novo vozilo na oko {args.razmak:g} s (Ctrl+C za kraj)")

    parked = {}  # spotId -> (mesto, vreme odlaska)
    next_arrival = next_heartbeat = time.time()
    try:
        while True:
            now = time.time()
            for spot_id, (spot, leaves_at) in list(parked.items()):
                if now >= leaves_at:
                    sensors.occupancy(spot, False)
                    del parked[spot_id]

            if now >= next_heartbeat:
                for spot in spots:
                    sensors.heartbeat(spot)
                next_heartbeat = now + args.heartbeat

            if now >= next_arrival:
                spots = wait_for_api(lambda: api.spots(lot["id"]))
                free = [s for s in spots if s["status"] == "SLOBODNO" and s["id"] not in parked]
                if free and len(parked) < args.najvise:
                    spot = random.choice(free)
                    sensors.occupancy(spot, True)
                    parked[spot["id"]] = (spot, now + random.uniform(*args.zadrzavanje))
                next_arrival = now + random.uniform(0.5, 1.5) * args.razmak
            time.sleep(0.2)
    finally:
        # da mesta ne ostanu zauzeta kad se simulator ugasi
        for spot, _ in parked.values():
            sensors.occupancy(spot, False).wait_for_publish(5)


def run_single(api, sensors, args):
    lot = wait_for_api(lambda: api.find_lot(args.lokacija))
    for spot in wait_for_api(lambda: api.spots(lot["id"])):
        if spot["spotNumber"].lower() == args.mesto.lower():
            info = sensors.occupancy(spot, args.komanda == "zauzmi")
            info.wait_for_publish(10)
            if not info.is_published():
                sys.exit("Broker nije potvrdio poruku.")
            return
    sys.exit(f"Na lokaciji {lot['name']} nema mesta {args.mesto}.")


def parse_args():
    parser = argparse.ArgumentParser(description="Simulator senzora zauzetosti")
    commands = parser.add_subparsers(dest="komanda", required=True)

    auto = commands.add_parser("auto", help="vozila sama dolaze i odlaze")
    auto.add_argument("--lokacija", default="Parking FIN")
    auto.add_argument("--razmak", type=float, default=8, help="prosecan broj sekundi izmedju dva dolaska")
    auto.add_argument("--zadrzavanje", type=float, nargs=2, default=(30, 120), metavar=("OD", "DO"),
                      help="koliko sekundi vozilo ostaje")
    auto.add_argument("--najvise", type=int, default=10, help="najvise vozila odjednom")
    auto.add_argument("--heartbeat", type=float, default=60, help="na koliko sekundi se senzori javljaju")

    for name, text in (("zauzmi", "vozilo je stalo na mesto"), ("oslobodi", "vozilo je otislo")):
        single = commands.add_parser(name, help=text)
        single.add_argument("lokacija")
        single.add_argument("mesto")
    return parser.parse_args()


def main():
    args = parse_args()
    # "docker stop" salje SIGTERM - gasimo se isto kao na Ctrl+C
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    sensors = Sensors()
    try:
        sensors.connect()
        (run_auto if args.komanda == "auto" else run_single)(Api(), sensors, args)
    except KeyboardInterrupt:
        print("Simulator je zaustavljen")
    finally:
        sensors.close()


if __name__ == "__main__":
    main()
