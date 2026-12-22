#!/usr/bin/env python3
"""Pipnutie reproduktora M5Stack ATOM Echo cez BLUETOOTH pri kazdom vytlacenom blocku.

Reproduktor ma z vyroby program "Bluetooth reproduktor" (M5_SPEAKER_T1) - staci mu napajanie.
Tlacovy program sa nemeni: tato sluzba iba cita jeho zaznam (journal) a pri riadku
"vytlacene o ..." prehra kratky zvuk.
"""
import subprocess, sys, threading, time

CONF = "/etc/pizza-reprak-bt.conf"
WAV = "/usr/local/share/pizza-pip.wav"
ODSTUP_S = 3          # dva blocky hned po sebe = jedno pipnutie
KONTROLA_S = 45       # ako casto overit spojenie
zamok = threading.Lock()


def log(*a):
    print(time.strftime("%d.%m %H:%M:%S"), *a, flush=True)


def mac():
    return open(CONF).read().strip()


def spusti(cmd, t):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=t)
    except Exception as e:
        return subprocess.CompletedProcess(cmd, 1, "", str(e))


def pripojeny(m):
    return "Connected: yes" in spusti(["bluetoothctl", "info", m], 8).stdout


def pripoj(m):
    if pripojeny(m):
        return True
    spusti(["bluetoothctl", "connect", m], 20)
    time.sleep(2)
    return pripojeny(m)


def pip(m):
    with zamok:
        for pokus in (1, 2):
            if pripoj(m):
                r = spusti(["aplay", "-q", "-D", "bluealsa:DEV=%s,PROFILE=a2dp" % m, WAV], 25)
                if r.returncode == 0:
                    return True
                log("aplay:", (r.stderr or "").strip()[-120:])
            else:
                log("reproduktor nepripojeny (pokus %d)" % pokus)
            time.sleep(2)
    return False


def strazca(m):
    stav = None
    while True:
        with zamok:
            ok = pripoj(m)
        if ok != stav:
            log("bluetooth:", "pripojeny" if ok else "NEPRIPOJENY")
            stav = ok
        time.sleep(KONTROLA_S)


def main():
    m = mac()
    log("start", m)
    if len(sys.argv) > 1 and sys.argv[1] == "test":
        print("OK" if pip(m) else "ZLYHALO")
        return
    threading.Thread(target=strazca, args=(m,), daemon=True).start()
    j = subprocess.Popen(["journalctl", "-u", "pizza-tlac", "-f", "-n", "0", "-o", "cat"],
                         stdout=subprocess.PIPE, text=True)
    naposledy = 0.0
    for riadok in j.stdout:
        if " vytlacene o " in riadok and time.time() - naposledy > ODSTUP_S:
            naposledy = time.time()
            log("pip:", riadok.strip()[-40:], "->", "OK" if pip(m) else "ZLYHALO")
    raise SystemExit("journalctl skoncil")


if __name__ == "__main__":
    main()
