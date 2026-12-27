"""Rete mobile simulata: dà una porta esterna diversa e casuale a ogni coppia (porta del telefono, destinazione) e lascia
entrare solo chi è già stato contattato. Anche la rete di casa dell'altro giocatore accetta solo chi ha già contattato.
Tutto su questo PC: casa = 127.0.0.1, casa vista dal telefono = 127.0.0.2, telefono visto da casa = 127.0.0.3."""
import random, select, socket, threading

HOME, FAR, MOBILE = "127.0.0.1", "127.0.0.2", "127.0.0.3"


def udp(ip, port=0):
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind((ip, port)); s.setblocking(False)
    return s


class Carrier:
    def __init__(self, near=False):
        self.near = near                 # le porte esterne si seguono, come in molte reti vere
        self.last = random.randint(20000, 50000)
        self.doors = {}                  # porta di casa -> ingresso su 127.0.0.2
        self.out = {}                    # (porta del telefono, porta di casa) -> porta esterna
        self.kind = {}                   # socket -> ("door", porta di casa) oppure ("out", telefono, porta di casa)
        self.open = set()                # porte esterne che casa ha già contattato
        self.stats = {"passaggi": 0, "fermati": 0, "passati": 0}
        self.lock = threading.Lock()
        self.stun = [udp(MOBILE), udp(MOBILE)]
        for s in self.stun: self.kind[s] = ("stun",)
        threading.Thread(target=self.run, daemon=True).start()

    def stun_env(self): return ",".join("%s:%d" % s.getsockname() for s in self.stun)

    def door(self, home):
        with self.lock:
            if home not in self.doors:
                s = udp(FAR); self.doors[home] = s; self.kind[s] = ("door", home)
            return self.doors[home]

    def translate(self, asker, a):
        """Indirizzo di un altro giocatore così come lo vede chi lo chiede."""
        mine, his = (str(x.get("pub", "")).split(":")[0] for x in (asker, a))
        if mine == his or not mine or not his: return
        a["lan"] = []
        if his == HOME: a["pub"] = "%s:%d" % self.door(int(a["pub"].split(":")[1])).getsockname()

    def external(self, phone, home):
        key = (phone, home)
        if key not in self.out:
            while True:
                self.last = self.last + 1 if self.near else random.randint(1024, 65535)
                try: s = udp(MOBILE, self.last); break
                except OSError: pass
            self.out[key] = s; self.kind[s] = ("out", phone, home); self.stats["passaggi"] += 1
        return self.out[key]

    def run(self):
        while True:
            socks = list(self.kind)
            for i in range(0, len(socks), 400):      # select su Windows accetta al massimo 512 socket
                part = socks[i:i + 400]
                for s in select.select(part, [], [], 0.0005 if len(socks) > 400 else 0.002)[0]:
                    for _ in range(64):
                        try: d, (ip, port) = s.recvfrom(4096)
                        except (BlockingIOError, InterruptedError): break
                        except ConnectionResetError: continue
                        self.handle(s, d, ip, port)

    def handle(self, s, d, ip, port):
        k = self.kind[s]
        if k[0] == "stun":
            if len(d) == 20:      # ogni servizio vede una porta diversa: è una rete che cambia porta a ogni destinazione
                self.last += 1 if self.near else 0
                seen = self.last if self.near else random.randint(1024, 65535)
                x = bytes(a ^ b for a, b in zip(socket.inet_aton(MOBILE), b"\x21\x12\xa4\x42"))
                s.sendto(b"\1\1\0\x0c" + d[4:20] + b"\0\x20\0\x08\0\1" + (seen ^ 0x2112).to_bytes(2, "big") + x, (ip, port))
        elif k[0] == "door":              # dal telefono verso casa
            e = self.external(port, k[1])
            if e.getsockname()[1] in self.open: self.stats["passati"] += 1; e.sendto(d, (HOME, k[1]))
            else: self.stats["fermati"] += 1      # la rete di casa non conosce ancora questa porta
        else:                             # da casa verso una porta esterna del telefono
            if port != k[2]: return
            self.open.add(s.getsockname()[1])
            self.doors[k[2]].sendto(d, (HOME, k[1]))
