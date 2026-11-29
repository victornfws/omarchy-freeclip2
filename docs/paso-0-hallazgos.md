# Paso 0 — Resultados en hardware real

Dispositivo: **HUAWEI FreeClip 2**, MAC `C0:DA:5E:C0:F7:74`, modelo `BTFT0027`
(Modalias `bluetooth:v027Dp4113d0000`).
Adaptador: `10:68:38:07:8D:88` ("omarchy"), BlueZ 5.87, PipeWire 1.6.9,
WirePlumber 0.5.18.

Fecha: 2026-11-29.

## 1. Bonding — resuelto

Estado inicial: `Paired: no`, `Bonded: no`, `Trusted: yes`.

La entrada se eliminó y se re-emparejó con el estuche en modo emparejamiento:

```
Paired: yes
Bonded: yes
Trusted: yes
Connected: yes
```

**Conclusión:** el bonding roto era la causa de los problemas iniciales. No hace
falta nada más a nivel BlueZ.

## 2. Protocolo SPP — validado

RFCOMM SCN 1, UUID SPP estándar (`00001101-...`), tal como documentan
OpenFreebuds (`OfbDriverHuaweiFreeClip2`) y HyperEars.

Consulta enviada: `5A 00 03 00 01 08 DF 73` (cmd `01 08`, CRC16/XMODEM `DF73`).
Las tres respuestas pasaron validación CRC y estructural.

### Batería (`01 08`)

```
5a 00 1b 00 01 08 01 01 64 02 03 64 64 43 03 03 00 00 00 04 02 14 0a 05 02 01 01 06 01 0a 18 ab
```

| Campo | Valor | Coincide con el teléfono |
|---|---|---|
| global | 100 % | ✅ |
| izquierdo | 100 % | ✅ |
| derecho | 100 % | ✅ |
| estuche | 67 % (`0x43`) | ✅ |
| cargando | no | ✅ |

**Los cuatro números coinciden exactamente con la captura de AI Life.** La
batería por componente es real y llega por SPP.

### TLVs no documentados en este modelo

El frame de batería trae tres TLVs que **no aparecen** en la documentación de
HyperEars (que solo describe los tipos `01`, `02` y `03`):

| TLV | Valor | ¿Qué podría ser? |
|---|---|---|
| `04 02 14 0a` | `20, 10` | Desconocido |
| `05 02 01 01` | `1, 1` | Desconocido — ¿estado de cada bot? |
| `06 01 0a` | `10` | Desconocido |

No se debe asumir nada sin más capturas en estados distintos (estuche abierto,
cargando, un solo audífono puesto, etc.).

### Frame no solicitado `2B AC`

Tras la consulta, el dispositivo empujó por su cuenta:

```
5a 00 27 00 2b ac 01 01 01 02 01 01 03 01 00 04 01 00 05 01 00 06 01 00
07 01 00 08 01 00 09 01 00 0a 01 00 0b 01 00 0e 01 00 3f fe
```

Son TLVs de un byte con índice `01`–`0b` y `0e`, con valores `01, 01, 00, 00, …`.
El patrón sugiere **un mapa de capacidades o de banderas de configuración**: dos
en `01` y el resto en `00`.

Esto es interesante porque la familia `2B` es justamente la de control de
audio/ruido en la familia Huawei, y es la superficie donde podrían vivir las
funciones que AI Life expone y que OpenFreebuds aún no modela (audio espacial,
control por cabeza). **Hipótesis, no hecho.** Requiere captura comparativa:
mismo frame con audio espacial encendido y apagado desde el teléfono.

## 3. Batería por BlueZ — sí, pero insuficiente

`org.bluez.Battery1.Percentage` responde `100`. BlueZ sí expone batería, pero
**solo el porcentaje agregado**: no hay forma de obtener izquierdo, derecho y
estuche por esta vía.

**Conclusión:** el daemon SPP es necesario para el panel de componentes. BlueZ
sirve como respaldo si el SPP falla, pero no reemplaza al daemon.

## 4. Micrófono — causa confirmada y arreglo probado

Diagnóstico del síntoma original ("el micrófono no se detecta"):

| Perfil | Códec | ¿Micrófono? |
|---|---|---|
| `a2dp-sink` (activo por defecto) | AAC | ❌ `sources: 0` |
| `a2dp-sink-sbc` / `_sbc_xq` | SBC / SBC-XQ | ❌ `sources: 0` |
| `headset-head-unit-cvsd` | CVSD | ✅ `sources: 1` |
| `headset-head-unit` | **mSBC** | ✅ `sources: 1` |

Con `a2dp-sink`, **la fuente de entrada simplemente no existe**: no es que la
app "no la detecte", es que PipeWire no publica ninguna. Eso explica
perfectamente la experiencia que describiste.

Cambio probado:

```bash
pactl set-card-profile bluez_card.C0_DA_5E_C0_F7_74 headset-head-unit
```

Aparece la fuente `bluez_input.C0:DA:5E:C0:F7:74` y **pasa a ser la fuente por
defecto**. Al volver a `a2dp-sink`, la fuente desaparece como se esperaba.

**Conclusión:** la sección "Audio y micrófono" del panel es 100 % viable y es la
función con mejor relación valor/esfuerzo del proyecto.

## 5. Códecs disponibles en Linux

`SBC`, `SBC-XQ`, `AAC`, `CVSD`, `mSBC`. **No hay L2HC ni LDAC.** Confirma la
limitación ya identificada: el audio en Linux nunca igualará al del teléfono
Huawei, y eso es independiente del plugin.

## Veredicto

| Supuesto | Estado |
|---|---|
| Bonding roto causa los problemas | **Confirmado** |
| SPP canal 1 lee batería por componente | **Confirmado** |
| Batería de BlueZ insuficiente | **Confirmado** |
| Micrófono = perfil HFP, no protocolo | **Confirmado** |
| Drive del daemon SPP propio | **Justificado** |
| `2B AC` es superficie de funciones ocultas | **Hipótesis abierta** |

## 6. Ecualizador y gestos — verificados (segunda sesión)

Con `tools/explore.py` (solo lectura) se confirmó que la unidad responde a
todos los comandos de configuración. Después se probó escritura, con relectura
de confirmación y restauración al valor original.

| Función | Lectura | Escritura | Resultado |
|---|---|---|---|
| Ecualizador | `2b 4a` | `2b 49` | ✅ preset 3 aplicado y restaurado a 1 |
| Doble toque | `01 20` | `01 1f` | ✅ acción 7 aplicada y restaurada a 1 |
| Triple toque | `01 26` | `01 25` | ✅ responde |
| Toque largo | `2b 17` | `2b 16` | ✅ responde |
| Deslizar | `2b 1f` | `2b 1e` | ✅ responde |
| Auto pausa | `2b 11` | `2b 10` | ✅ activada |
| Doble conexión | `2b 2f` | `2b 2e` | ✅ activada |

### Presets reales de esta unidad

La documentación de referencia lista `{1, 2, 3, 9}`. Esta unidad anuncia
`{1, 10, 3, 9}`: **el segundo preset es el 10, no el 2**.

| id | Nombre en la app |
|---|---|
| 1 | Predeterminado |
| 10 | Motivación |
| 3 | Amplificación de agudos |
| 9 | Voces |

### Acciones disponibles por gesto

Las que el dispositivo anuncia en el parámetro 3, filtradas a las conocidas:

| Gesto | Códigos | Estado actual de esta unidad |
|---|---|---|
| Doble toque | `1, 2, 7, 0, -1` | izq/der = 1 (reproducir/pausa) |
| Triple toque | `2, 7, -1` (+ 4, 5, 6 sin identificar) | izq = 7 (anterior), der = 2 (siguiente) |
| Toque largo | `0, 1, 2, 7, 10, -1` | izq/der = 0 (asistente) |
| Deslizar | `0, -1` | 0 (volumen) |

Mapa de códigos: `-1` desactivado · `0` asistente · `1` reproducir/pausa ·
`2` siguiente · `7` anterior · `10` cambiar modo de ruido (sin efecto en open-ear)
· `18`/`19` volumen arriba/abajo.

### Descartado: perfiles de audio y micrófono

Se implementó y se probó el cambio de perfil A2DP↔HFP. Se retiró por dos
motivos:

1. HFP es un perfil telefónico: mono, 16 kHz. La música suena a llamada por
   diseño, no por un fallo.
2. Con el adaptador de esta máquina (Realtek RTL8821C, USB `0bda:b00e`) el
   cambio provocó un reinicio del controlador (`hci0: command 0x200c tx
   timeout` → `Resetting usb device`, el adaptador reapareció como `hci1`) y
   `corrupted SCO packet`. Fue el único incidente de ese tipo en todo el arranque.

Un `dongle` con mejor soporte de SCO (Intel/CSR) probablemente lo resolvería,
pero queda fuera del alcance de un plugin de barra.

## 7. Audio espacial y control por cabeza — SÍ existen

Contradice la documentación de OpenFreebuds, que los marca como "necesita
investigación". El proyecto [HuaweiPods-ColorOS](https://github.com/ByteJuno/HuaweiPods-ColorOS)
ya hizo ese trabajo y documenta comandos **verificados contra una captura real
de FreeClip 2**. Aquí se reprodujeron por RFCOMM con éxito.

Un primer intento de sondeo falló porque se envió `TLV(0x12)`; el formato
correcto es `TLV(1)=0x18`.

### Consulta de estado

```text
02 B4 01 01 18 02 00 03 00     → modo en p2, escena en p3
```

Respuesta en la unidad: `p2=00, p3=00` (apagado, escena predeterminada).

### Modos de audio espacial (escritura)

| Modo | Paquete |
|---|---|
| Apagado (0) | `5A 00 09 00 2B B4 01 01 18 02 01 00 60 ED` |
| Posición fija (2) | `5A 00 09 00 2B B4 01 01 18 02 01 02 40 AF` |
| Seguimiento de cabeza (1) | `5A 00 09 00 2B B4 01 01 18 02 01 01 70 CC` |

Los tres se aplicaron y se leyeron de vuelta correctamente.

### Escenas (escritura)

| Escena | Valor |
|---|---|
| Predeterminado | 0 |
| Teatro | 1 |
| Cine | 2 |
| Sala de conciertos | 3 |

Se escriben en el parámetro 3: `2B B4 01 01 18 03 01 <escena>`.

### Control por cabeza (feature 0x0b)

Consulta: `2B B4 01 01 0B`. Respuesta en esta unidad:
`p2=01` (activado), `p3=01` (cabeceo = responder), `p4=02` (negación = rechazar).

Las acciones se definen como `0` ninguna, `1` responder, `2` rechazar, y se
escriben con `2B B4 01 01 0B <0x03 cabeza o 0x04 negación> 01 <acción>`.

### Lo que queda por comprobar

Que el audio **suene** espacial. Si el renderizado lo hacen los audífonos con su
IMU, basta con activar el modo desde Linux. Si lo hace el teléfono, el modo se
guardará pero no cambiará nada por A2DP.

### Prueba de audio: NO suena (veredicto final)

Se puso el modo en seguimiento de cabeza y se validó con relectura (`p2=01`).
Resultado en el uso real: **ningún cambio audible**, y el enlace de audio se
cayó al aplicar el modo:

```
13:44:17 wireplumber: spa.bluez5.sink.media: Missing completion reports for
         packet (0 suppressed): Bluetooth adapter firmware bug?
13:44:17 wireplumber: Failure in Bluetooth audio transport
         /org/bluez/hci1/dev_C0_DA_5E_C0_F7_74/fd0
```

Interpretación: el modo se guarda en los audífonos, pero **el renderizado no
ocurre en ellos**. Si lo hicieran, el cambio sería inmediato y audible sin tocar
el transporte A2DP. Coincide con que Huawei exija EMUI 13/HarmonyOS 4 y con que
el audio espacial HD dependa de L2HC, códec que Linux no usa.

Conclusión: **no es viable en Linux**, y no por tamaño del proyecto sino por
arquitectura. Implementar HRTF propio en PipeWire no arreglaría nada, porque
seguiría faltando la pose de la cabeza, que viaja por un canal no documentado.

El modo se dejó de nuevo en `0` (apagado), verificado por relectura.

### Efecto secundario encontrado y corregido

El corte de enlace hizo que el daemon comparara el sensor de uso contra el
estado anterior al corte y **pausara la música sin motivo**. Corregido: al
(re)conectar se descarta el estado de uso y la primera lectura es línea base.
También se silenciaron los sondeos fallidos para no inundar el journal.

## 8. Presets de EQ que cortan el audio

Observado en uso real, con la misma cadena y el mismo adaptador:

| Preset | Audio |
|---|---|
| Predeterminado (1) | ✅ limpio |
| Voces (9) | ✅ limpio |
| Agudos (3) | ❌ cortes |
| Motivación (10) | ❌ cortes |

El único cambio entre los dos grupos es el preset, así que los cortes vienen del
procesado del propio preset en los audífonos, no del enlace Bluetooth ni del
plugin. El panel avisa cuando el preset activo es de los problemáticos.

También se redujo el sondeo del sensor de uso de 2 s a 20 s: el dispositivo ya
avisa cada cambio, y el tráfico SPP comparte radio con el A2DP.

## 9. El enlace SPP caduca: hay que mantenerlo vivo

Los audífonos **cierran la conexión SPP tras ~10 segundos sin tráfico**. Medido:

| Sondeo del sensor de uso | Resultado en 20 min |
|---|---|
| cada 2 s | estable |
| cada 20 s | **54 reconexiones** (bucle de ~10 s) |
| cada 6 s | 0 reconexiones en 90 s |

Por eso el sondeo del sensor de uso no es solo una consulta: **es el keepalive
del enlace**. Está fijado en 6 s para quedar cómodamente por debajo del corte.
Bajarlo más reduce tráfico pero provoca reconexiones constantes, que reinician
la línea base del auto pausa y gastan batería en los audífonos.
