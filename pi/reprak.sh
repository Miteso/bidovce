#!/bin/bash
# Reproduktor M5Stack ATOM Echo k tlaci objednavok (pipne pri kazdom novom blocku).
# Spustenie na Raspberry:  curl -fsSL https://miteso.github.io/bidovce/pi/reprak.sh | sudo bash
# Tlacovy program (pizza-tlac) sa NEMENI a pocas instalacie bezi dalej.
set -e
[ "$(id -u)" = 0 ] || { echo "Spusti cez sudo"; exit 1; }
B=https://miteso.github.io/bidovce/pi
krok() { echo; echo "=== $1 ==="; }

krok "1/6 Hladam reproduktor na USB"
PORT=$(ls /dev/ttyUSB* /dev/ttyACM* 2>/dev/null | head -1 || true)
if [ -z "$PORT" ]; then
  echo "CHYBA: reproduktor nevidim. Skontroluj kabel (musi byt datovy, nie len nabijaci) a spusti znova."
  echo "Pre kontrolu - zariadenia na USB:"; lsusb || true
  exit 1
fi
echo "Reproduktor je na $PORT"
systemctl stop pizza-reprak.service 2>/dev/null || true

krok "2/6 Instalujem nastroje (moze trvat 1-3 minuty)"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq || true
apt-get install -y -qq esptool python3-serial python3-venv python3-pip >/dev/null
[ -x /opt/pizza-reprak/bin/python ] || python3 -m venv --system-site-packages /opt/pizza-reprak
/opt/pizza-reprak/bin/pip install -q mpremote
ESPTOOL=$(command -v esptool || command -v esptool.py || true)
[ -n "$ESPTOOL" ] || { echo "CHYBA: esptool sa nenainstaloval"; exit 1; }
MPR="/opt/pizza-reprak/bin/python -m mpremote"

krok "3/6 Stahujem MicroPython pre reproduktor (z micropython.org)"
FW=$(curl -fsSL https://micropython.org/download/ESP32_GENERIC/ | grep -o '/resources/firmware/ESP32_GENERIC-[0-9]\{8\}-v[0-9.]*\.bin' | head -1 || true)
[ -n "$FW" ] || FW=/resources/firmware/ESP32_GENERIC-20241129-v1.24.1.bin
echo "Subor: $FW"
curl -fsSL "https://micropython.org$FW" -o /tmp/reprak-mp.bin
[ "$(stat -c %s /tmp/reprak-mp.bin)" -gt 1000000 ] || { echo "CHYBA: stiahnuty subor je prilis maly"; exit 1; }

krok "4/6 Nahravam do reproduktora (asi 2 minuty, neodpajaj kabel)"
$ESPTOOL --chip esp32 --port "$PORT" --baud 115200 erase_flash
$ESPTOOL --chip esp32 --port "$PORT" --baud 115200 write_flash -z 0x1000 /tmp/reprak-mp.bin
sleep 4

krok "5/6 Nahravam program pipania"
curl -fsSL $B/atom_main.py -o /tmp/reprak-main.py
$MPR connect "$PORT" fs cp /tmp/reprak-main.py :main.py
$MPR connect "$PORT" reset
sleep 5

krok "6/6 Sluzba na Raspberry"
curl -fsSL $B/reprak.py -o /usr/local/bin/pizza-reprak.py
chmod 755 /usr/local/bin/pizza-reprak.py
cat > /etc/systemd/system/pizza-reprak.service <<'S'
[Unit]
Description=Pipnutie reproduktora pri novom blocku
After=pizza-tlac.service

[Service]
ExecStart=/opt/pizza-reprak/bin/python -u /usr/local/bin/pizza-reprak.py
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
S
systemctl daemon-reload
systemctl enable -q pizza-reprak.service
echo "Skuska: reproduktor ma teraz 3x pipnut..."
/opt/pizza-reprak/bin/python -u /usr/local/bin/pizza-reprak.py test || true
systemctl restart pizza-reprak.service
sleep 6
echo; systemctl --no-pager --lines=4 status pizza-reprak.service | tail -5
echo; echo "HOTOVO. Reproduktor svieti nazeleno a pipne pri kazdom novom blocku."
echo "Skuska kedykolvek:  sudo systemctl stop pizza-reprak; sudo /opt/pizza-reprak/bin/python /usr/local/bin/pizza-reprak.py test; sudo systemctl start pizza-reprak"
