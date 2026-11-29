# HUAWEI FreeClip 2 para Omarchy

Widget de barra para los **HUAWEI FreeClip 2** en Omarchy: batería real de cada
audífono y del estuche, ecualizador y las acciones de los gestos — lo mismo que
la app del teléfono, sin el teléfono.

## Qué hace

| Sección | Detalle |
|---|---|
| Batería | Izquierdo, derecho y estuche, leídos por el protocolo SPP de Huawei |
| Ecualizador | Los 4 presets: Predeterminado, Motivación, Agudos, Voces |
| Gestos | Doble toque, triple toque, toque largo y deslizar, por lado. Sección plegable |
| Ajustes | Auto pausa del PC e indicador de doble conexión |
| Barra | Icono de tamaño configurable, sin porcentaje |

El porcentaje del estuche y el de cada audífono **no** se pueden obtener por
BlueZ: `org.bluez.Battery1` solo expone el agregado. Por eso hay un daemon que
habla el protocolo del fabricante.

Los FreeClip 2 **no tienen cancelación de ruido** — son open-ear — así que no
hay sección de ANC, y nunca la habrá.

La sección de gestos está plegada por defecto: son seis filas y, desplegadas,
el panel tapaba media pantalla. Un clic en el título las abre.

### El icono de la barra

El glifo de la barra se pinta a `Style.bar.iconSize` (12 px, de solo lectura), y
se veía diminuto. `BarIconButton` no permite agrandarlo, y usar su etiqueta
dejaba un renderizado nativo que desentonaba con los iconos vecinos. Aquí el
glifo se dibuja con `OpticalGlyph` —el mismo que usan los widgets integrados,
con campos de distancia— a un tamaño configurable:

*Ajustes del plugin → Tamaño del icono*, de 12 a 24 px, por defecto 16.

Sin porcentaje en la barra a propósito: mostrar un solo número obliga a elegir
entre el audífono izquierdo, el derecho o el estuche, y cualquiera de las tres
opciones miente sobre el estado real. Los tres valores están en el panel.

### Auto pausa y doble conexión

- **Auto pausa**: lo implementa **este plugin, del lado del PC**. El ajuste
  equivalente de los audífonos no hace nada en Linux: la decisión de pausar la
  toma la app del teléfono, que recibe el aviso de detección de uso. Aquí el
  daemon lee ese sensor (`2b 25`) cada 3 s y, cuando te quitas los dos, manda
  `Pause` por MPRIS al reproductor activo; al volver a ponértelos, `Play`.
  Solo reanuda si fuimos nosotros quienes pausamos. No requiere `playerctl`:
  usa `busctl` sobre MPRIS. Se puede desactivar con el interruptor, y la
  preferencia se guarda en `~/.config/freeclip2/config.json`.
- **Doble conexión**: solo **indica**. Dos puntos, rellenos tantos como
  dispositivos conectados, con sus nombres debajo. No cambia nada: el multipunto
  se gestiona desde el teléfono. Ojo con lo de siempre: el canal de control SPP
  es exclusivo, así que si el teléfono lo tiene tomado, el panel del PC pierde
  batería y ajustes hasta que se desconecte.

## Requisitos

- Omarchy con el shell de Quickshell
- BlueZ
- `python3` (solo biblioteca estándar, sin dependencias)
- Los audífonos **emparejados con bonding** en este equipo

## Instalación

```bash
omarchy plugin add <url-de-este-repo> --enable
cd ~/.config/omarchy/plugins/io.github.victornfws.freeclip2
./setup
```

`omarchy plugin add` clona el plugin y lo activa, pero **nunca ejecuta hooks de
instalación** — es una decisión de diseño de Omarchy, no un descuido. `./setup`
es lo que instala y arranca el servicio de usuario del daemon.

Para desarrollo, un symlink en `~/.config/omarchy/plugins/` también funciona:

```bash
ln -s ~/Projects/FreeClip2-Plugin ~/.config/omarchy/plugins/io.github.victornfws.freeclip2
omarchy plugin enable io.github.victornfws.freeclip2
```

Ojo: el symlink funciona para el shell pero `omarchy plugin validate` lo
rechaza. Es esperado; un repo real no es un symlink.

## Cómo funciona

```
┌──────────────┐   Socket Unix (JSON por líneas)   ┌──────────────┐
│   Panel.qml  │◄─────────────────────────────────►│  freeclipd   │
│  Service.qml │        /run/user/N/freeclip2.sock │   (Python)   │
└──────────────┘                                   └──────┬───────┘
       ▲                                                  │
       │ Quickshell                                       └─ RFCOMM SCN 1
       ▼                                                     protocolo SPP
┌──────────────┐
│  omarchy.bar │
└──────────────┘
```

**Por qué un daemon y no QML puro:** QML no puede abrir un socket RFCOMM, y el
canal SPP es exclusivo — hay que sostenerlo y reconectar cuando el dispositivo
se va. Además el daemon mantiene el lock que impide dos instancias peleándose el
canal.

### Protocolo

Frames `5A <len:2BE> 00 <cmd:2> <TLV…> <CRC16-XMODEM>`, sobre RFCOMM canal 1
(SCN 1, UUID SPP estándar).

| Función | Lectura | Escritura |
|---|---|---|
| Batería | `01 08` (y `01 27` no solicitado) | — |
| Ecualizador | `2b 4a` | `2b 49` |
| Doble toque | `01 20` | `01 1f` |
| Triple toque | `01 26` | `01 25` |
| Toque largo | `2b 17` | `2b 16` |
| Deslizar | `2b 1f` | `2b 1e` |
| Auto pausa | `2b 11` | `2b 10` |
| Doble conexión | `2b 2f` | `2b 2e` |

Cada escritura se confirma releyendo el comando: el panel nunca muestra un
estado optimista que el dispositivo no aceptó.

Los IDs de comando provienen de [OpenFreebuds](https://github.com/melianmiko/OpenFreebuds)
(GPL-3.0, driver `OfbDriverHuaweiFreeClip2`). Son constantes del protocolo,
verificadas contra esta unidad con `tools/explore.py`; la implementación es
propia y este plugin es MIT.

Ver [docs/paso-0-hallazgos.md](docs/paso-0-hallazgos.md) para la evidencia
capturada en hardware real.

### Comandos del daemon

| Comando | Efecto |
|---|---|
| `status` | Snapshot completo |
| `refresh_settings` | Relee EQ y gestos del dispositivo |
| `set_eq` | Cambia el preset de ecualización |
| `set_gesture` | Cambia la acción de un gesto |
| `set_auto_pause` | Activa o desactiva el auto pausa del PC (persistente) |
| `set_flag` | Activa o desactiva el flag de doble conexión del dispositivo |
| `simulate_in_ear` | Diagnóstico: fuerza una transición de uso y prueba el auto pausa |

## Diagnóstico

```bash
systemctl --user status freeclip2.service
journalctl --user -u freeclip2 -n 50
./daemon/freeclipd --once      # snapshot sin arrancar el servicio
./tools/explore.py             # solo lecturas, sin daemon
./tools/probe.py               # solo batería, sin daemon
```

### El canal está ocupado

Si el daemon reporta *"canal de control ocupado por otro dispositivo"*, el
teléfono con la app Huawei AI Life tiene tomado el SPP. El canal es exclusivo:
desconecta los audífonos del teléfono y el daemon reconecta solo.

### No aparece la batería

1. `systemctl --user is-active freeclip2.service`
2. ¿Hay bonding? `bluetoothctl info <MAC>` debe decir `Bonded: yes`.
3. Si el bonding se perdió: `./tools/step0.sh` con los audífonos en modo
   emparejamiento (estuche abierto, botón ~2 s hasta que el LED parpadee).

## Lo que no hace

- **Cancelación de ruido**: no existe en este modelo.
- **Configuración de audio del sistema** (perfiles A2DP/HFP, micrófono): se
  probó y se descartó. En Linux, pasar al perfil con micrófono degrada el audio
  a calidad telefónica, y con adaptadores Realtek (RTL8821C) provocó además
  reinicios del controlador y paquetes SCO corruptos. No es un ajuste que valga
  la pena exponer en un panel.
- **Audio espacial y control por movimiento de cabeza**: hay hardware (un IMU
  de 6 ejes) y hay una pista de protocolo, pero el renderizado parece del
  teléfono. Ver la sección siguiente.
- **Baja latencia**: el comando responde con un formato distinto al resto
  (parámetro 127 empaquetado) y no se ha verificado que tenga efecto.

## Tests

```bash
python3 -m py_compile daemon/freeclipd
python3 tools/probe.py --help
omarchy plugin validate .
```

Las capturas reales del protocolo viven en `tests/fixtures/`.

## Licencia

MIT. Ver [LICENSE](LICENSE).

## Audio espacial y seguimiento de cabeza

Lo que se sabe, con evidencia y sin promesas:

1. **El hardware existe.** Los despieces del FreeClip 2 documentan un sensor de
   6 ejes (giroscopio + acelerómetro) usado para capturar el movimiento de la
   cabeza ([despiece](https://www.52audio.com/archives/259942.html)).
2. **Huawei lo limita a su ecosistema.** La propia documentación de soporte
   dice que el audio espacial HD solo funciona con teléfonos/tabletas Huawei
   con EMUI 13 o HarmonyOS 4 en adelante
   ([soporte Huawei](https://consumer.huawei.com/za/support/content/en-us15902980/)).
   Eso apunta a que el procesado (HRTF + pose) lo hace el teléfono, no los
   audífonos.
3. **Hay una pista de comando.** Otro proyecto de integración
   ([HuaweiPods-ColorOS](https://github.com/ByteJuno/HuaweiPods-ColorOS)) usa el
   comando SPP `2B B4` con *feature* `18` para el modo de audio espacial:
   `0` apagado, `2` posición fija, `1` seguimiento de cabeza — en FreeBuds 7, con
   una codificación distinta a la de los 7i.

**Conclusión honesta:** es plausible *cambiar el modo* si `2B B4` responde en
esta unidad; probarlo es barato (una lectura). Lo que **no** es plausible es
tener seguimiento real en Linux: aunque se pudiera activar, el renderizado
espacial necesitaría el procesado del teléfono o una implementación de HRTF en
PipeWire alimentada por la pose de la cabeza, y ese canal no está documentado.

Si quieres, `tools/explore.py` puede sondear `2B B4` en modo lectura y salimos de
la duda con datos.
