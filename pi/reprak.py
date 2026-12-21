#!/usr/bin/env python3
"""Pipnutie reproduktora (M5Stack ATOM Echo na USB) pri kazdom vytlacenom blocku.

Tlacovy program sa nemeni: tato sluzba iba cita jeho zaznam (journal) a ked v nom
pribudne riadok "vytlacene o ...", posle reproduktoru povel "B".
"""
import glob, subprocess, sys, time
import serial

CAKAT_S = 4          # po otvoreni portu sa reproduktor restartuje
ODSTUP_S = 3         # dva blocky hned po sebe = jedno pipnutie


def log(*a):
    print(time.strftime("%d.%m %H:%M:%S"), *a, flush=True)


def port():
    z = sorted(glob.glob("/dev/ttyUSB*") + glob.glob("/dev/ttyACM*"))
    return z[0] if z else None


class Reprak:
    def __init__(self):
        self.s = None

    def otvor(self):
        p = port()
        if not p:
            raise OSError("reproduktor nepripojeny")
        s = serial.Serial()
        s.port, s.baudrate, s.timeout = p, 115200, 0.2
        s.dtr = False
        s.rts = False
        s.open()
        time.sleep(CAKAT_S)
        s.reset_input_buffer()
        self.s = s
        log("reproduktor", p)

    def povel(self, znak):
        for pokus in (1, 2):
            try:
                if self.s is None:
                    self.otvor()
                self.s.write(znak.encode())
                self.s.flush()
                return True
            except Exception as e:
                log("chyba reproduktora:", e)
                try:
                    if self.s:
                        self.s.close()
                except Exception:
                    pass
                self.s = None
                time.sleep(1)
        return False


def main():
    r = Reprak()
    log("start")
    if len(sys.argv) > 1 and sys.argv[1] == "test":
        print("OK" if r.povel("B") else "ZLYHALO")
        time.sleep(3)
        return
    try:
        r.otvor()
    except Exception as e:
        log("zatial bez reproduktora:", e)
    j = subprocess.Popen(["journalctl", "-u", "pizza-tlac", "-f", "-n", "0", "-o", "cat"],
                         stdout=subprocess.PIPE, text=True)
    naposledy = 0.0
    for riadok in j.stdout:
        if " vytlacene o " in riadok and time.time() - naposledy > ODSTUP_S:
            naposledy = time.time()
            log("pip:", riadok.strip()[-40:], "->", "OK" if r.povel("B") else "ZLYHALO")
    raise SystemExit("journalctl skoncil")


if __name__ == "__main__":
    main()
