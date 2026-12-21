# M5Stack ATOM Echo - pipnutie na povel cez USB.
# Povely (jeden znak): "B" = 3x dvojton (nova objednavka), "1".."9" = pocet dvojtonov.
import sys, time, math, struct, select
from machine import I2S, Pin

try:
    import neopixel
    led = neopixel.NeoPixel(Pin(27), 1)
except Exception:
    led = None


def svetlo(r, g, b):
    if led:
        led[0] = (r, g, b)
        led.write()


RATE = 16000
AMP = 15000          # hlasitost (max 32767) - maly reproduktor nepretazovat


def ton(f, ms):
    n = RATE * ms // 1000
    buf = bytearray(n * 4)
    nab = RATE * 8 // 1000          # 8 ms nabeh / dobeh, aby to nepukalo
    for i in range(n):
        a = AMP
        if i < nab:
            a = AMP * i // nab
        elif i > n - nab:
            a = AMP * (n - i) // nab
        v = int(a * math.sin(6.2831853 * f * i / RATE))
        struct.pack_into("<hh", buf, i * 4, v, v)
    return buf


svetlo(40, 25, 0)                    # oranzova = startujem
TON1 = ton(2300, 170)
TON2 = ton(3000, 170)
TICHO = bytearray(RATE * 90 // 1000 * 4)


def pip(n=3):
    svetlo(0, 0, 70)
    a = I2S(0, sck=Pin(19), ws=Pin(33), sd=Pin(22), mode=I2S.TX, bits=16,
            format=I2S.STEREO, rate=RATE, ibuf=8000)
    try:
        for _ in range(n):
            a.write(TON1)
            a.write(TON2)
            a.write(TICHO)
        a.write(TICHO)
        time.sleep_ms(250)
    finally:
        a.deinit()
        svetlo(0, 12, 0)


svetlo(0, 12, 0)                     # zelena = pripraveny
pip(1)                               # po zapnuti raz pipne
p = select.poll()
p.register(sys.stdin, select.POLLIN)
while True:
    if p.poll(500):
        c = sys.stdin.read(1)
        if c in ("B", "b"):
            pip(3)
        elif c and c in "123456789":
            pip(int(c))
