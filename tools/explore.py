#!/usr/bin/env python3
"""Explorador de solo lectura del protocolo de los FreeClip 2.

No escribe nada en el dispositivo: solo manda peticiones de lectura y muestra
las respuestas con sus TLVs decodificados. Sirve para confirmar qué comandos
responde la unidad antes de implementar escrituras.

Fuente de los IDs de comando: OpenFreebuds (GPL-3.0), driver
`OfbDriverHuaweiFreeClip2` y sus handlers. Los IDs son datos del protocolo; la
implementación de aquí es propia.

El canal RFCOMM es exclusivo: hay que parar el daemon antes de ejecutarlo.

    systemctl --user stop freeclip2
    ./tools/explore.py
    systemctl --user start freeclip2
"""

from __future__ import annotations

import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from probe import Link, build_frame, parse_tlvs  # noqa: E402

MAC = "C0:DA:5E:C0:F7:74"
CHANNEL = 1

# (etiqueta, comando, params de la petición de lectura)
READS: list[tuple[str, bytes, list[int]]] = [
    ("EQ presets", b"\x2b\x4a", [1, 2, 3, 4, 5, 6, 7, 8]),
    ("Doble toque", b"\x01\x20", [1, 2]),
    ("Triple toque", b"\x01\x26", [1, 2]),
    ("Toque largo (base)", b"\x2b\x17", [1, 2]),
    ("Toque largo (ANC)", b"\x2b\x19", [1, 2]),
    ("Deslizar", b"\x2b\x1f", [1, 2]),
    ("Auto pausa", b"\x2b\x11", [1]),
    ("Baja latencia", b"\x2b\x6c", [1]),
    ("Doble conexión", b"\x2b\x2f", [1]),
]

ACTION_NAMES = {
    -1: "off",
    0: "assistant / answer",
    1: "pause/play",
    2: "next",
    7: "prev",
}


def describe(payload: bytes) -> str:
    parts = []
    for tlv_type, value in parse_tlvs(payload):
        if len(value) == 1:
            signed = int.from_bytes(value, "big", signed=True)
            text = f"p{tlv_type}=0x{value[0]:02x} ({signed}"
            if tlv_type in (1, 2) and signed in ACTION_NAMES:
                text += f", {ACTION_NAMES[signed]}"
            text += ")"
            parts.append(text)
        else:
            parts.append(f"p{tlv_type}=[{len(value)}] {value.hex(' ')}")
    return "  ".join(parts)


def main() -> int:
    link = Link(MAC, CHANNEL)
    print(f"Conectando a {MAC} canal {CHANNEL}…")
    try:
        link.connect()
    except OSError as exc:
        print(f"ERROR: {exc}")
        print("¿Sigue corriendo el daemon? `systemctl --user stop freeclip2`")
        return 1

    try:
        for label, cmd, params in READS:
            tlv_bytes = b"".join(bytes([p, 0]) for p in params)
            frame = build_frame(cmd, tlv_bytes)
            link.send(frame)
            responses = link.read_frames(time.monotonic() + 1.2)
            matching = [(c, p) for c, p in responses if c == cmd]
            print(f"\n== {label}  (cmd {cmd.hex(' ')})")
            if not matching:
                others = [c.hex(" ") for c, _ in responses]
                print(f"   sin respuesta a {cmd.hex(' ')}" + (f"; llegó: {others}" if others else ""))
                continue
            for _, payload in matching:
                print(f"   {payload.hex(' ')}")
                print(f"   → {describe(payload)}")
    finally:
        link.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
