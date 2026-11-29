#!/usr/bin/env python3
"""Sonda mínima del protocolo SPP de los HUAWEI FreeClip 2.

Sin dependencias externas: usa AF_BLUETOOTH + BTPROTO_RFCOMM del stdlib.

Protocolo (fuente: HyperEars docs/huawei-freebuds-protocol.md, verificado en
FreeBuds Pro 3 / 5i, y OpenFreebuds OfbDriverHuaweiFreeClip2 para FreeClip 2):

    frame = 5A <len:2BE> <body:len> <crc:2BE>
    body  = 00 <cmd:2BE> <TLVs...>
    TLV   = <type:1> <len:1> <value:len>
    len   = bytes desde el 00 fijo hasta el último byte de parámetro
    total = len + 5
    crc   = CRC16/XMODEM (poly 0x1021, init 0x0000, sin reflexión, sin xor final)
            sobre todos los bytes previos al crc

Comandos relevantes:
    01 08  consulta de batería
    01 27  reporte de batería no solicitado (el dispositivo lo empuja)
"""

from __future__ import annotations

import argparse
import select
import socket
import sys
import time

FRAME_START = 0x5A
CMD_BATTERY_QUERY = b"\x01\x08"
CMD_BATTERY_REPORT = b"\x01\x27"

DEFAULT_MAC = "C0:DA:5E:C0:F7:74"
DEFAULT_CHANNEL = 1  # FreeClip 2 usa SCN 1 (SPP estándar)

CRC_TABLE: list[int] = []


def _build_crc_table() -> None:
    for i in range(256):
        crc = i << 8
        for _ in range(8):
            crc = ((crc << 1) ^ 0x1021) if (crc & 0x8000) else (crc << 1)
        CRC_TABLE.append(crc & 0xFFFF)


_build_crc_table()


def crc16_xmodem(data: bytes) -> int:
    crc = 0x0000
    for byte in data:
        crc = ((crc << 8) & 0xFFFF) ^ CRC_TABLE[((crc >> 8) ^ byte) & 0xFF]
    return crc


def build_frame(cmd: bytes, params: bytes = b"") -> bytes:
    body = b"\x00" + cmd + params
    frame = bytes([FRAME_START]) + len(body).to_bytes(2, "big") + body
    return frame + crc16_xmodem(frame).to_bytes(2, "big")


def parse_tlvs(payload: bytes) -> list[tuple[int, bytes]]:
    tlvs = []
    i = 0
    while i + 2 <= len(payload):
        tlv_type = payload[i]
        tlv_len = payload[i + 1]
        i += 2
        if i + tlv_len > len(payload):
            raise ValueError(
                f"TLV tipo 0x{tlv_type:02X} truncado: declara {tlv_len}, "
                f"quedan {len(payload) - i}"
            )
        tlvs.append((tlv_type, payload[i : i + tlv_len]))
        i += tlv_len
    return tlvs


def describe_battery(tlvs: list[tuple[int, bytes]]) -> dict:
    """Extrae los campos de un frame de batería 01 08 / 01 27."""
    out: dict = {"tlvs": [(t, v.hex(" ")) for t, v in tlvs]}
    for tlv_type, value in tlvs:
        if tlv_type == 0x01 and len(value) >= 1:
            out["overall"] = value[0]
            if out["overall"] > 100:
                out["overall_warning"] = "valor fuera de rango 0..100"
        elif tlv_type == 0x02 and len(value) >= 3:
            left, right, case = value[0], value[1], value[2]
            out["components"] = {
                "left": left if 0 < left <= 100 else None,
                "right": right if 0 < right <= 100 else None,
                "case": case if 0 < case <= 100 else None,
            }
        elif tlv_type == 0x03 and len(value) >= 1:
            # El doc dice "contiene 0x01" en cualquier posición, no un bit del
            # primer byte. El flag es de nivel dispositivo: el protocolo no
            # distingue qué componente está cargando.
            out["charging"] = 0x01 in value
    return out


class Link:
    """Conexión RFCOMM con framing incremental."""

    def __init__(self, mac: str, channel: int) -> None:
        self.sock = socket.socket(
            socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM
        )
        self.buf = bytearray()
        self.mac = mac
        self.channel = channel

    def connect(self, timeout: float = 8.0) -> None:
        self.sock.settimeout(timeout)
        self.sock.connect((self.mac, self.channel))
        self.sock.settimeout(None)

    def send(self, frame: bytes) -> None:
        self.sock.sendall(frame)

    def read_frames(self, deadline: float) -> list[tuple[bytes, bytes]]:
        """Devuelve [(cmd, body_tras_cmd_con_tlvs)] hasta agotar el deadline."""
        found: list[tuple[bytes, bytes]] = []
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                return found
            ready, _, _ = select.select([self.sock], [], [], min(remaining, 0.5))
            if not ready:
                continue
            chunk = self.sock.recv(4096)
            if not chunk:
                return found
            self.buf.extend(chunk)
            found.extend(self._drain())

    def _drain(self) -> list[tuple[bytes, bytes]]:
        out: list[tuple[bytes, bytes]] = []
        while True:
            idx = self.buf.find(FRAME_START)
            if idx < 0:
                self.buf.clear()
                return out
            if idx > 0:
                del self.buf[:idx]
            if len(self.buf) < 5:
                return out
            body_len = int.from_bytes(self.buf[1:3], "big")
            total = body_len + 5
            if not (3 <= body_len <= 1024):
                print(f"  [!] len inválido ({body_len}), descartando 5A")
                del self.buf[:1]
                continue
            if len(self.buf) < total:
                return out
            frame = bytes(self.buf[:total])
            del self.buf[:total]
            expected = crc16_xmodem(frame[:-2])
            actual = int.from_bytes(frame[-2:], "big")
            status = "CRC OK" if expected == actual else (
                f"CRC MAL (esperado {expected:04X}, recibido {actual:04X})"
            )
            body = frame[3:-2]
            cmd = body[1:3]
            print(f"  <- {frame.hex(' ')}   [{status}]")
            if expected == actual and len(body) > 3:
                out.append((cmd, body[3:]))
            elif expected == actual:
                out.append((cmd, b""))

    def close(self) -> None:
        try:
            self.sock.close()
        except OSError:
            pass


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--mac", default=DEFAULT_MAC)
    ap.add_argument("--channel", type=int, default=DEFAULT_CHANNEL)
    ap.add_argument("--wait", type=float, default=3.0, help="segundos de escucha")
    args = ap.parse_args()

    frame = build_frame(CMD_BATTERY_QUERY)
    print(f"MAC     : {args.mac}")
    print(f"Canal   : RFCOMM SCN {args.channel}")
    print(f"Consulta: {frame.hex(' ')}  (cmd 01 08, CRC {crc16_xmodem(frame[:-2]):04X})")
    print()

    link = Link(args.mac, args.channel)
    try:
        print("Conectando...")
        link.connect()
    except OSError as exc:
        print(f"ERROR de conexión: {exc}")
        print()
        print("Causas probables:")
        print("  - los audífonos no están conectados / apagados / dentro del estuche")
        print("  - no hay bonding con este equipo (bluetoothctl: Bonded: no)")
        print("  - el canal de control lo tiene otro dispositivo (p. ej. el teléfono)")
        return 1

    print("Conectado. Enviando consulta y escuchando...")
    print()
    try:
        link.send(frame)
        responses = link.read_frames(time.monotonic() + args.wait)
    except OSError as exc:
        print(f"ERROR de E/S: {exc}")
        return 1
    finally:
        link.close()

    if not responses:
        print("  (sin respuestas con CRC válido)")
        return 2

    print()
    for cmd, payload in responses:
        if cmd in (CMD_BATTERY_QUERY, CMD_BATTERY_REPORT):
            info = describe_battery(parse_tlvs(payload))
            print(f"== Batería (cmd {cmd.hex(' ')})")
            if "overall" in info:
                print(f"   global    : {info['overall']}%")
            if "components" in info:
                c = info["components"]
                for name, label in (("left", "izquierdo"), ("right", "derecho"), ("case", "estuche")):
                    value = c.get(name)
                    print(f"   {label:<10}: {'ausente' if value is None else f'{value}%'}")
            if "charging" in info:
                print(f"   cargando  : {'sí' if info['charging'] else 'no'}")
        else:
            print(f"== cmd {cmd.hex(' ')}  payload={payload.hex(' ')}")
        print()

    print("PASO 0: protocolo validado en este equipo.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
