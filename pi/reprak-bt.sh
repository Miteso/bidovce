#!/bin/bash
# Bluetooth reproduktor (C-tech SPK-08 alebo iny) - pipne pri kazdom novom blocku.
# Spustenie na Raspberry:
#   curl -fsSL https://raw.githubusercontent.com/Miteso/bidovce/main/pi/reprak-bt.sh | sudo bash
# Ine meno reproduktora:  ... | sudo bash -s -- "CAST MENA"
# Tlacovy program (pizza-tlac) sa NEMENI a pocas instalacie bezi dalej.
[ "$(id -u)" = 0 ] || { echo "Spusti cez sudo"; exit 1; }
B=https://raw.githubusercontent.com/Miteso/bidovce/main/pi
krok() { echo; echo "=== $1 ==="; }
koniec() { echo; echo "CHYBA: $1"; exit 1; }

krok "1/5 Instalujem nastroje (1-3 minuty)"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq || true
apt-get install -y -qq bluez alsa-utils >/dev/null || koniec "nepodarilo sa nainstalovat bluez"
apt-get install -y -qq bluez-alsa-utils >/dev/null || koniec "balik bluez-alsa-utils nie je dostupny"
command -v aplay >/dev/null || koniec "chyba aplay"
systemctl stop pizza-reprak-bt.service 2>/dev/null || true

krok "2/5 Zapinam Bluetooth"
rfkill unblock bluetooth || true
systemctl enable -q --now bluetooth || koniec "sluzba bluetooth nenabehla"
SL=$(systemctl list-unit-files --no-legend 2>/dev/null | awk '{print $1}' | grep -E '^(bluealsa|bluez-alsa)\.service$' | head -1)
[ -n "$SL" ] || koniec "sluzba bluealsa nie je nainstalovana"
systemctl enable -q --now "$SL" || koniec "sluzba $SL nenabehla"
sleep 2
bluetoothctl power on >/dev/null 2>&1 || true
sleep 1
bluetoothctl show | grep -q "Powered: yes" || koniec "Bluetooth sa nezapol (bluetoothctl show)"
echo "Bluetooth zapnuty, zvuk: $SL"

krok "3/5 Hladam reproduktor (30 sekund) - musi byt zapnuty a NESMIE byt spojeny s telefonom"
VZOR="${1:-SPK|C-TECH|CTECH|C_TECH|M5_SPEAKER}"
bluetoothctl --timeout 30 scan bredr >/dev/null 2>&1 || bluetoothctl --timeout 30 scan on >/dev/null 2>&1 || true
MAC=$(bluetoothctl devices | grep -iE "$VZOR" | awk '{print $2}' | head -1)
if [ -z "$MAC" ]; then
  echo "Reproduktor ($VZOR) som nenasiel. Zariadenia s menom v okoli:"
  bluetoothctl devices | grep -vE '^Device ([0-9A-F:]{17}) ([0-9A-F]{2}-){5}[0-9A-F]{2}$' || true
  koniec "reproduktor nevidim. Je zapnuty? Nie je spojeny s telefonom (vypni na telefone Bluetooth)? Potom spusti znova."
fi
echo "Reproduktor: $MAC"

krok "4/5 Parujem a pripajam (asi 40 sekund)"
( echo "agent NoInputNoOutput"; sleep 1; echo "default-agent"; sleep 1; echo "scan on"; sleep 12
  echo "pair $MAC"; sleep 12; echo "trust $MAC"; sleep 2; echo "connect $MAC"; sleep 10
  echo "scan off"; sleep 1; echo "quit" ) | bluetoothctl >/tmp/reprak-bt-par.log 2>&1 || true
sleep 2
if ! bluetoothctl info "$MAC" | grep -q "Connected: yes"; then
  bluetoothctl connect "$MAC" >/dev/null 2>&1 || true; sleep 4
fi
bluetoothctl info "$MAC" | grep -E "Name|Paired|Trusted|Connected" || true
bluetoothctl info "$MAC" | grep -q "Connected: yes" || { tail -15 /tmp/reprak-bt-par.log; koniec "reproduktor sa nepripojil"; }
echo "$MAC" > /etc/pizza-reprak-bt.conf

krok "5/5 Zvuk a sluzba"
mkdir -p /usr/local/share
python3 - <<'P'
import math, struct, wave
R = 44100
def ticho(s): return [0.0] * int(R * s)
def ton(f, s):
    n = int(R * s); o = []
    for i in range(n):
        obal = min(1.0, i / 400.0, (n - i) / 400.0)
        o.append(0.7 * obal * math.sin(2 * math.pi * f * i / R))
    return o
z = ticho(0.9)
for _ in range(3):
    z += ton(880, 0.16) + ticho(0.04) + ton(1320, 0.22) + ticho(0.30)
z += ticho(0.4)
w = wave.open("/usr/local/share/pizza-pip.wav", "wb")
w.setnchannels(2); w.setsampwidth(2); w.setframerate(R)
w.writeframes(b"".join(struct.pack("<hh", int(v * 32767), int(v * 32767)) for v in z))
w.close()
P
[ -s /usr/local/share/pizza-pip.wav ] || koniec "zvukovy subor sa nevytvoril"
curl -fsSL $B/reprak-bt.py -o /usr/local/bin/pizza-reprak-bt.py || koniec "nepodarilo sa stiahnut program"
chmod 755 /usr/local/bin/pizza-reprak-bt.py
cat > /etc/systemd/system/pizza-reprak-bt.service <<S
[Unit]
Description=Pipnutie Bluetooth reproduktora pri novom blocku
After=bluetooth.service $SL pizza-tlac.service
Wants=bluetooth.service $SL

[Service]
ExecStartPre=-/usr/sbin/rfkill unblock bluetooth
ExecStart=/usr/bin/python3 -u /usr/local/bin/pizza-reprak-bt.py
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
S
systemctl daemon-reload
systemctl enable -q pizza-reprak-bt.service
echo "Skuska: reproduktor ma teraz 3x pipnut..."
python3 -u /usr/local/bin/pizza-reprak-bt.py test || true
systemctl restart pizza-reprak-bt.service
sleep 5
echo; systemctl --no-pager --lines=3 status pizza-reprak-bt.service | tail -4
echo; echo "HOTOVO. Reproduktor svieti nazeleno a pipne pri kazdom novom blocku."
