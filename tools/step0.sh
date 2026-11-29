#!/usr/bin/env bash
# Paso 0: re-emparejar los HUAWEI FreeClip 2 con este equipo y validar el
# protocolo SPP. Sin dependencias fuera de bluez + python3.
#
# Uso:  ./tools/step0.sh
#       MAC=AA:BB:CC:DD:EE:FF ./tools/step0.sh
#
# REQUISITOS antes de ejecutarlo:
#   1. Bluetooth APAGADO en el teléfono (o audífonos desconectados de ahí).
#   2. Audífonos DENTRO del estuche, tapa ABIERTA.
#   3. Botón del estuche presionado ~2 s hasta que el LED parpadee en blanco.
#
# Cuidado: el paso `remove` borra la entrada actual (que no tiene bonding
# válido, así que no se pierde ninguna llave). Se puede rehacer siempre.

set -euo pipefail

MAC="${MAC:-C0:DA:5E:C0:F7:74}"
CHANNEL="${CHANNEL:-1}"
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

log() { printf '\n\033[1m== %s\033[0m\n' "$*"; }

log "Estado actual"
bluetoothctl info "$MAC" 2>/dev/null | grep -E 'Name|Paired|Bonded|Trusted|Connected' || true

log "Eliminando entrada sin bonding"
bluetoothctl remove "$MAC" 2>/dev/null || echo "  (no había entrada que borrar)"
sleep 1

log "Encendiendo adaptador"
bluetoothctl power on >/dev/null
bluetoothctl pairable on >/dev/null

log "Escaneando 15 s — pon los audífonos en modo emparejamiento AHORA"
bluetoothctl --timeout 15 scan on 2>/dev/null | grep -i --line-buffered "FreeClip" || true

if ! bluetoothctl info "$MAC" >/dev/null 2>&1; then
  echo "ERROR: el dispositivo no apareció en el escaneo." >&2
  echo "  Revisa que el LED del estuche esté parpadeando en blanco." >&2
  exit 1
fi

log "Emparejando (puede tardar hasta 30 s)"
bluetoothctl --timeout 30 pair "$MAC" || true

if ! bluetoothctl info "$MAC" | grep -q 'Bonded: yes'; then
  echo "ERROR: no se logró el bonding." >&2
  echo "  Causa típica: los audífonos siguen conectados a otro dispositivo." >&2
  exit 1
fi

log "Confiar y conectar"
bluetoothctl trust "$MAC" >/dev/null
bluetoothctl --timeout 20 connect "$MAC" || true
sleep 2

bluetoothctl info "$MAC" | grep -E 'Name|Paired|Bonded|Trusted|Connected'

log "Validando protocolo SPP (canal $CHANNEL)"
python3 "$HERE/probe.py" --mac "$MAC" --channel "$CHANNEL"
