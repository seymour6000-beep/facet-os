#!/usr/bin/env python3
"""A stand-in for the truck game: loads the logbook add-on the way the game does, tells it
about jobs, driving and deliveries in the kit's own shapes, and lets it go again.

  fake_truck.py ADD-ON.so [ats|eut2]      (HOME decides where the trips end up)
"""
import ctypes as C
import sys

INIT = C.c_void_p


class Value(C.Structure):
    class U(C.Union):
        _fields_ = [("s32", C.c_int32), ("u32", C.c_uint32), ("s64", C.c_int64), ("f", C.c_float), ("s", C.c_char_p), ("b", C.c_uint8), ("room", C.c_uint8 * 40)]
    _fields_ = [("type", C.c_uint32), ("_p", C.c_uint32), ("u", U)]


class Named(C.Structure):
    _fields_ = [("name", C.c_char_p), ("index", C.c_uint32), ("_p", C.c_uint32), ("value", Value)]


class Told(C.Structure):
    _fields_ = [("id", C.c_char_p), ("attributes", C.POINTER(Named))]


assert (C.sizeof(Value), C.sizeof(Named), C.sizeof(Told)) == (48, 64, 16)
LOG = C.CFUNCTYPE(None, C.c_int32, C.c_char_p)
EVENT = C.CFUNCTYPE(None, C.c_uint32, C.c_void_p, C.c_void_p)
CHANNEL = C.CFUNCTYPE(None, C.c_char_p, C.c_uint32, C.POINTER(Value), C.c_void_p)
REG_E = C.CFUNCTYPE(C.c_int32, C.c_uint32, C.c_void_p, C.c_void_p)
UNREG_E = C.CFUNCTYPE(C.c_int32, C.c_uint32)
REG_C = C.CFUNCTYPE(C.c_int32, C.c_char_p, C.c_uint32, C.c_uint32, C.c_uint32, C.c_void_p, C.c_void_p)
UNREG_C = C.CFUNCTYPE(C.c_int32, C.c_char_p, C.c_uint32, C.c_uint32)


class Params(C.Structure):
    _fields_ = [("game_name", C.c_char_p), ("game_id", C.c_char_p), ("game_version", C.c_uint32), ("_p", C.c_uint32), ("log", LOG),
                ("reg_e", REG_E), ("unreg_e", UNREG_E), ("reg_c", REG_C), ("unreg_c", UNREG_C)]


assert C.sizeof(Params) == 64


class Game:
    def __init__(self, addon, game="ats", version=(1, 1), old=False):
        self.events, self.channels, self.log, self.where = {}, {}, [], {}
        self.lib = C.CDLL(addon)

        def reg_e(e, cb, _):
            if old and e == 6:
                return -4
            self.events[e] = EVENT(cb)
            return 0

        def reg_c(n, i, t, f, cb, ctx):
            self.channels[n.decode()] = (CHANNEL(cb), t)
            self.where[n.decode()] = ctx
            return 0
        self.p = Params(b"American Truck Simulator", game.encode(), 0x10005, 0, LOG(lambda t, m: self.log.append(m.decode())), REG_E(reg_e), UNREG_E(lambda e: 0), REG_C(reg_c), UNREG_C(lambda n, i, t: 0))
        self.started = self.lib.scs_telemetry_init(version[0] << 16 | version[1], C.byref(self.p))

    def tell(self, event, name, **attributes):
        a = (Named * (len(attributes) + 1))()
        for i, (k, v) in enumerate(attributes.items()):
            a[i].name, a[i].index = k.replace("_", ".").encode(), 0xFFFFFFFF
            if isinstance(v, str):
                a[i].value.type, a[i].value.u.s = 12, v.encode()
            elif isinstance(v, bool):
                a[i].value.type, a[i].value.u.b = 1, v
            elif isinstance(v, float):
                a[i].value.type, a[i].value.u.f = 5, v
            elif k == "revenue":
                a[i].value.type, a[i].value.u.s64 = 13, v
            else:
                a[i].value.type, a[i].value.u.u32 = 3, v
        t = Told(name.encode(), a)
        self.events[event](event, C.cast(C.byref(t), C.c_void_p), None)

    def job(self, **a):
        self.tell(5, "job", **a)

    def measure(self, name, v):
        cb, t = self.channels[name]
        x = Value(t, 0)
        if t in (2, 3):
            x.u.s32 = v
        elif t == 1:
            x.u.b = v
        else:
            x.u.f = v
        cb(name.encode(), 0xFFFFFFFF, C.byref(x), self.where[name])

    def drive(self, km, litres, odo=1000.0, fuel=600.0, steps=1000):
        for i in range(steps + 1):
            self.measure("truck.odometer", odo + km * i / steps)
            self.measure("truck.fuel.amount", fuel - litres * i / steps)

    def delivered(self, **a):
        self.tell(6, "job.delivered", **a)

    def cruise(self):
        """3.3: on the road, as the dashboard shows it. Same figures as in the pictures."""
        self.tell(5, "truck", rpm_limit=2200.0)
        self.job(source_city="Amarillo", destination_city="Santa Fe", cargo="Frozen Food", cargo_mass=18600.0, income=18240, delivery_time=10000)
        for n, v in {"truck.speed": 27.7, "truck.navigation.speed.limit": 29.06, "truck.engine.rpm": 1350.0, "truck.displayed.gear": 11, "truck.navigation.distance": 173800.0, "truck.navigation.time": 6720.0, "truck.fuel.range": 547.0, "rest.stop": 190, "game.time": 9700, "truck.wear.engine": 0.04}.items():
            self.measure(n, v)
        self.events[4](4, None, None)
        self.events[2](2, None, None)

    def lamp(self, name, v):
        """3.3.1: one of the turn signals, and the frame it happened in."""
        self.measure(name, v)
        self.events[2](2, None, None)

    def quit(self):
        self.lib.scs_telemetry_shutdown()


# ATS: Reno > Boise > Salt Lake City > Denver > Amarillo > Santa Fe
JOBS = [("Reno", "Boise", "Lumber", 20100.0, 22100, 681, 402, 0.0, 250.0), ("Boise", "Salt Lake City", "Potatoes", 18400.0, 17750, 547, 330, 0.021, 210.0),
        ("Salt Lake City", "Denver", "Steel Coils", 21300.0, 29300, 838, 512, 0.0, 345.0), ("Denver", "Amarillo", "Tractors", 14900.0, 24900, 698, 431, 0.0, 268.0),
        ("Amarillo", "Santa Fe", "Frozen Food", 18600.0, 18240, 460, 291, 0.0, 165.0)]


def play(addon, game="ats"):
    g = Game(addon, game)
    if g.started != 0:
        return g
    for a, b, cargo, kg, pay, km, minutes, damage, litres in JOBS:
        g.job(source_city=a, destination_city=b, source_company="Wallbert", destination_company="Sell Goods", cargo=cargo, cargo_mass=kg, income=pay)
        g.drive(float(km), litres)
        g.job()
        g.delivered(revenue=pay, earned_xp=900, cargo_damage=damage, distance_km=km, delivery_time=minutes, auto_park_used=False)
    g.quit()
    return g


if __name__ == "__main__":
    if sys.argv[2:] == ["cruise"]:      # 3.3: drive until stopped, for the dashboard
        import time
        g = Game(sys.argv[1])
        while True:
            g.cruise()
            time.sleep(0.3)
    r = play(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "ats")
    print("\n".join(r.log))
    sys.exit(0 if r.started == 0 else 1)
