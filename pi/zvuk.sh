#!/bin/bash
# Zmena znelky reproduktora pri novom blocku.
# Pouzitie na Raspberry:  curl -fsSL https://raw.githubusercontent.com/Miteso/bidovce/main/pi/zvuk.sh | sudo bash -s -- 2
#   1 = zvoncek (ding-dong), 2 = gong (tri stupajuce tony), 3 = vyrazny alarm, 4 = povodne pipanie
[ "$(id -u)" = 0 ] || { echo "Spusti cez sudo"; exit 1; }
N="${1:-1}"
case "$N" in 1|2|3|4) ;; *) echo "Zadaj cislo 1 az 4"; exit 1;; esac
T=$(mktemp)
curl -fsSL "https://raw.githubusercontent.com/Miteso/bidovce/main/pi/zvuky/$N.wav" -o "$T" || { echo "CHYBA: zvuk sa nepodarilo stiahnut"; exit 1; }
[ "$(head -c 4 "$T")" = "RIFF" ] || { echo "CHYBA: stiahnuty subor nie je zvuk"; exit 1; }
install -m 644 "$T" /usr/local/share/pizza-pip.wav; rm -f "$T"
echo "Znelka $N nastavena. Skuska:"
python3 -u /usr/local/bin/pizza-reprak-bt.py test
