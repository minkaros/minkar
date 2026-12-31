# Hoja de ruta

Qué busca Minkar, cómo se mide, qué está hecho y qué queda abierto. Última revisión:
30 dic 2026. Es una copia de [ROADMAP.md](ROADMAP.md) y se actualiza en el mismo commit.

El estado de un vistazo está en [Progress.md](Progress.md), generada desde
`progress/status.toml`; hasta dónde llega cada app designada, en
[Compatibility.es.md](Compatibility.es.md); por qué las cosas son como son, en
[Decisions.md](Decisions.md).

## Objetivo

Minkar ejecuta los binarios publicados de las apps hechas para la plataforma de
referencia, sin modificarlos ni recompilarlos, un nivel de API por detrás del actual de la
plataforma: hoy el nivel actual es la API 26 (solo arm64), así que el objetivo es la
API 25. El avance se mide por las apps designadas, no por «API N completa»: una versión se
cierra cuando su conjunto de apps designadas arranca y funciona desde los binarios
publicados (gate BC).

«API N» nombra la API Cocoa pública de Darwin N; no es el kernel. El código, los plists y
las macros de disponibilidad usan el número de versión.

| API | Versión en el código | Año |
| --- | --- | --- |
| API 19 | 10.15 | 2019 |
| API 20 | 11.0 | 2020 |
| API 21 | 12.0 | 2021 |
| API 22–24 | 13.0 a 15.0 | 2022–2024 |
| API 25 | 26.0 | 2025, el objetivo |
| API 26 | 27.0 | 2026, el nivel actual de la plataforma de referencia (solo arm64) |

## Versiones

La versión de Minkar sigue el número de Darwin de su kernel. `ProductVersion` va aparte:
indica el nivel de compatibilidad, nunca la versión de Minkar. Desde el 14 dic 2026 es 26.0
(API 25, una por detrás de la API actual de la plataforma de referencia), por decisión del
mantenedor; fue 10.15. Ya no sube por conjuntos de apps.

**Publicadas:** 25.5.3 (29 dic 2026) es la versión vigente, una corrección de seguridad de la
línea 25.5: [sus notas](Releases/25.5.3.md) (en inglés). Antes salieron 25.5.2 (28 dic), 25.5.1
(25 dic), 25.5.0 (22 dic) y 19.6.0 (30 nov 2026). La próxima versión menor es 25.6.0. Cómo
siguen las ramas a las versiones está en [CONTRIBUTING.es.md](CONTRIBUTING.es.md#ramas).

| Minkar | Kernel | Qué la cierra |
| --- | --- | --- |
| 19.6.0 | Darwin 19.6.0 | Los gates M5 y M6 (con el audio AU1–AU6 y AU8–AU10) y el conjunto de apps 19 en verde (BC4) |
| 25.x | Darwin 25 | KX2 y KX3: todos los gates pasan con el kernel nuevo (hecho); después correcciones, MB4, D4, K4, las apps A5–A10 (hechas), el audio AU7, las pruebas en el PC 2 |
| Después | Su Darwin | Apps designadas, arm64, SwiftUI, rendimiento |

- Se mantiene una sola versión, la última 25.x (decidido el 8 y el 25 dic 2026): no hay
  19.6.x después de 19.6.0. Darwin 19 está en fin de vida: su línea es la rama `darwin19`,
  congelada, y la etiqueta `v19.6.0` queda como referencia.
- `ProductUserVisibleVersion` muestra la versión (25.5.3); `sw_vers` imprime
  `Minkar 25.5.3 (kernel Darwin 25.5.0)`. Todas las versiones son todavía Pre Alpha.
- Una corrección (x.y.Z) solo trae arreglos; una versión menor (x.Y.0) puede traer funciones
  nuevas ([Decisions.md](Decisions.md), en inglés, 25 dic 2026).
- `@available`, `NSProcessInfo` y `LSMinimumSystemVersion` leen `ProductVersion`; cada
  símbolo que falta es un stub ruidoso, así que `@available` no oculta ningún hueco
  silencioso. `SYSTEM_VERSION_COMPAT` para binarios enlazados con un SDK anterior está por
  hacer.
- Un gate decide una versión, no una fecha. El requisito de rendimiento (igual o mejor que
  el sistema de referencia en la misma máquina física) es el gate de una versión posterior
  a 25.x, medido con el kernel nuevo.

## Principios

1. **Gates comprobables, de abajo arriba.** Sin prueba de arranque en verde, no se cierra una fase.
2. **Los binarios publicados funcionan.** [Compatibility.es.md](Compatibility.es.md) y el registro de stubs ordenan el trabajo en frameworks, sea cual sea la API de un símbolo.
3. **Stubs ruidosos.** Cada stub registra su primera llamada.
4. **Reutilizar antes de escribir.** Primero código APSL, después swift-corelibs, después FreeBSD.
5. **Licencias limpias y sala limpia.** El código propio de Minkar es BSD-2-Clause o MIT; nadie que haya visto el código cerrado de la plataforma de referencia contribuye código.
6. **Alcance congelado por versión.** Un framework o una app entra solo si lo pide un binario designado o el registro de stubs; el audio y la GPU quedan fuera de la regla.
7. **Trabajo en curso limitado.** Como mucho dos carriles activos, más el audio y la GPU.

## Arquitectura

- Darwin 25 en `devel` (Darwin 19.6.0 en `darwin19`, congelada); objc4, CF-Lite, Foundation con el overlay `libswiftFoundation`, Swift 6.4.2, Combine desde OpenCombine.
- Un AppKit basado en Cocotron, el [servidor de ventanas](WindowServer.md) y el escritorio propios, [Atlas](Atlas.md); WPE WebKit bajo un `WebKit.framework` propio.
- Un compositor pensado para la GPU (Vulkan), Mesa, Metal sobre darling-metal e Indium ([GPU.md](GPU.md)); [SwiftUI](SwiftUI.md) sobre un motor adaptado de SwiftCrossUI.

## Fases cerradas

| Fase | Gate | Cerrada en |
| --- | --- | --- |
| 0 — Compilación, toolchain y CI | M0: la CI compila el sistema y lo arranca | `05fa75cb65` |
| 1 — Arranque de Darwin | M1: QEMU, PC 1 (SATA, NVMe, SMP) y PC 2 (NVMe, 24 hilos) | `9c3dbe9873` |
| 2 — Userland base | M2: launchd como PID 1, DHCP, acceso por consola y por SSH, resolución de nombres | `71d99e9cdb` |
| 3 — Frameworks base y Swift | M3: siete herramientas libres de línea de órdenes pasan sus pruebas | `22a0e67f0d` |
| 4 — Gráficos y WindowServer | M4: ventanas de AppKit dibujadas, arrastradas y con texto, en QEMU y en el PC 2 | `9d510ec6c2` |

Lo que quedó de estas fases:

- Procesadores AMD, x2APIC, arrancar sin `pci_keep_console=1`; en el PC 1, DNS por IPv6, ACPI S3 y Wi-Fi. El reposo del sistema (ACPI S3) va en 25.x: en 19.6.0, Reposo apaga la pantalla y una tecla la enciende de nuevo.
- Stubs ruidosos en todas partes, la caché compartida de dyld (también el remedio de una regresión aceptada el 18 dic 2026: Foundation reexporta libswiftFoundation, así que todo proceso que usa Foundation carga el runtime de Swift; [Decisions.md](Decisions.md)), libSystem optimizada; la prueba de velocidad de Rainbow en el gate M3.
  - Caché compartida, prueba de viabilidad del 20 dic 2026 (`tools/dyld-cache-builder` de PureDarwin, commit 6faec70b, sin integrar nada; la caché sigue sin abrirse): contra el dyld-1378 de Minkar no compila tal cual (está escrito para dyld-1335): las fuentes del constructor no se importaron (`cache_builder/`, `mach_o_writer/`, `other-tools/`; 105 ficheros bajo la APSL 2.0 y 4 bajo la APSL 1.0, que no se pueden importar, dos de ellos usados por `dyld_shared_cache_util`), el `common/Defines.h` propio de Minkar solo configura dyld y libdyld (los interruptores del constructor, como `POINTERS_ARE_UNSLID`, son trabajo de sala limpia) y sus cabeceras de anfitrión no traen lo que pide dyld-1378 (`dispatch_data_t`, `qsort_b`, atributos de volumen); fallan 19 de sus fuentes. Compilado como está pensado, sobre el dyld-1335 de PureDarwin, con el clang 21 de Minkar (libc++ y lld del anfitrión), funciona y rechaza las 264 bibliotecas de la raíz (356 MiB; 184 MiB sin las de WebKit, Perl y BIND): libsystem_platform y libobjc tienen segmentos escribibles distintos de `__DATA` sin split-seg v2, libcompiler_rt y las de BIND son de espacio de nombres plano, 43 (el runtime de Swift, Mesa, las de WebKit) no llevan información split-seg, y los otros 725 rechazos se siguen de esos a través de libSystem. Antes de una caché: enlazar las bibliotecas del sistema con split-seg v2 y espacio de nombres de dos niveles; después, el soporte de caché en dyld (su `Defines.h` dice que Minkar no tiene), el mapeo de la región compartida en el kernel y el cdhash de la caché en la trust cache estática, aún por comprobar.
- La fase 3 del sandbox (IOKit, mapeos, información de procesos, preferencias).
- Lecturas NVMe a 1 MB/s en QEMU.

## Trabajo abierto

### Fase 5 — Escritorio Atlas

Gate M5: desde el arranque empieza una sesión gráfica, se abre una app desde el Dock, Files
navega y la resolución cambia desde Preferencias del sistema, con el lenguaje visual de
Atlas. Detalle: [Atlas.md](Atlas.md). Pasado en el PC 1 el 26 nov 2026 (`tools/m5-gate.sh`
de las pruebas), y otra vez el 28 nov 2026 por el mantenedor, con una sesión, en un sistema
instalado desde el medio de publicación (`Minkar-19.6.0.img`, `b57f1c58dc`).

- [x] LoginWindow: Directory Services, la sesión Aqua del usuario y sus `LaunchAgents`, la pantalla bloqueada. `637ca4f310`
- [x] Menús: MB0–MB3 (MB4 en 25.x).
- [x] Dock: D0–D3 (D4 en 25.x).
- [x] Files: K0–K3 (K4 en 25.x).
- [x] Preferencias del sistema: la app y sus paneles, revisados frente a la referencia (pruebas `general-pane`, `users-pane`, `network-pane`).
- [x] El lenguaje visual de Atlas: aspectos claro y oscuro, colores de acento y de resaltado; aprobado el 25 nov 2026. `97657a1692`
- [x] Órdenes: `lsappinfo`, `mdls`, `mdfind`, `mdutil` (sin índice), `say` (pruebas `lsappinfo`, `md-commands`, `say`).

### Fase 6 — Aplicaciones y distribución

Gate M6, Minkar 19.6.0: instalado en una máquina física desde su propio medio USB; un DMG
descargado, montado y su app ejecutada; Atlas completo para el uso diario (MB2–MB3, D2–D3,
K2–K3, A0–A4, N0–N1, W0–W3); WebKit hasta W5; audio AU1–AU6 y AU8–AU10; el conjunto de apps
19 en verde (BC4).
Pasado el 29 nov 2026 con la imagen de `8de197835c`: en el PC 1, Minkar instalado desde el
medio USB de la versión (`Minkar-19.6.0.img`) en un disco propio, Setup creó el
administrador, y el sistema instalado no tiene cuentas de prueba, ni acceso de root, ni
`/usr/local`; el gate M5 y un DMG (`tools/m5-gate.sh` y `tools/m6-dmg.sh` de las pruebas); en
QEMU, los gates M2–M4 y BC, `install-gate.sh`, `check-release.sh` y la suite completa.

- [x] DMG: UDIF con bloques ADC, zlib, bzip2, LZFSE y LZMA; `hdiutil convert` y `create`.
- [x] Compresión de HFS+: lectura (zlib, LZVN, LZFSE) y escritura con `ditto --hfsCompression` (prueba `hfs-compression`).
- [x] Adaptación de hfs terminada: la lista de sysctl se construye una vez, aserciones según la configuración del kernel. `e0ef2f1168`
- [x] Instalador del sistema: medio USB, Instalador y Asistente; instala en el PC 1 (24 nov 2026; prueba `install-gate.sh`). `4bee1bce14`
- [x] Apps: A0–A4 ([Atlas.md](Atlas.md#5-applications)); A5–A10 en 25.x.
- [x] Órdenes: gitk y git gui sobre Tcl/Tk Aqua, `osascript`, `opendiff` (pruebas `tcltk-git`, `osascript`, `opendiff`); `tmutil` en 25.x.
- [x] Autorización de Security: authd, el Authorization Agent, el candado de los paneles (pruebas `authorization`, `pane-lock`). `725fc8177d`
- [x] Imprimir por red: cupsd, sus órdenes, el panel Impresoras y el panel de impresión; una impresora de red imprime desde el PC 1.
- [x] Imprimir por USB: `IOUSBInterfaceUserClient`, el plug-in de IOUSBLib, el backend USB de CUPS, un anillo por endpoint bulk en el driver xHCI y los modelos PDF genéricos del panel Impresoras; una impresora láser añadida desde el panel imprime en el PC 1 (28 nov 2026; pruebas `usb-apps`, `printers-pane`). `e75ceafe13` `ed2cb97416`
- [x] Arranque gráfico, del sistema instalado y del instalador: el selector con cuenta atrás, un logo y una barra que nunca se detiene, sin texto encima; modo detallado con Comando-V o desde el selector; visto en el PC 1 (28 nov 2026; pruebas `graphical-boot`, `loader-log`). `7e29e17901` `ee3d0b8e0b` `5e7c18a7b2`

#### WebKit

- [x] W0 — Sus 23 dependencias en `/usr/lib` pasan sus pruebas en el PC 1 (`bmake w0-check`). `8db248db40`
- [x] W1 — JavaScriptCore con su JIT: las doce suites de JSTests pasan en el PC 1 (`bmake w1-check`; exclusiones en `Tests/W1/skip.txt`). `27a2277e77`
- [x] W2 — WebCore y los procesos sobre una plataforma WPE de Minkar. `5abd93f984`
- [x] W3 — `WKWebView`. `a5d929ebdd`
- [x] W4 — El `WebView` antiguo. `86ed0b5d33`
- [x] W5 — Las vistas web de las apps designadas, desde sus binarios publicados (pruebas `foundation-w5-apps`, `appkit-w5-apps`). `ac148eb478`

#### Audio y medios

Frameworks propios de Minkar sobre FFmpeg (LGPL) y dav1d; sin GTK, Qt ni GStreamer.

- [x] AU1–AU6 — IOAudioFamily y HDA, el servicio de audio y CoreAudio, AudioToolbox, FFmpeg y dav1d, CoreMedia y AVFoundation, los medios de WebKit. `f39b73ee62`
- [ ] AU7 — USB Audio Class 2.0; en 25.x.
- [x] AU8 — CoreMIDI: midiserver, extremos virtuales entre procesos, el IAC Driver (prueba `coremidi`). `22ade151db`
- [x] AU9 — Alojar Audio Units; conversiones de vDSP, vForce y vImage de Accelerate (prueba `au-hosting`). `2f42b66c97`
- [x] AU10 — Plug-ins del servidor, dispositivos agregados, tomas de proceso; latencia y deriva medidas en el PC 1. `33ad929fb2`

### Carril BC — Compatibilidad binaria

Los binarios x86-64 publicados de las apps designadas arrancan y funcionan sin recompilar;
las apps y hasta dónde llega cada una están en [Compatibility.es.md](Compatibility.es.md).
Los nombres de instalación, la disposición de los ivars públicos y los tamaños de las
estructuras se mantienen como en la plataforma de referencia.

- [x] BC0 — Gate BC (`bmake bc-check`) en la CI con todas las apps designadas. `17505a91f2`
- [x] BC1 — La matriz generada, [Compatibility.es.md](Compatibility.es.md).
- [ ] BC2 — Casos del cargador: chained fixups, `LC_BUILD_VERSION`, binarios universales, frameworks incrustados, firmas y hardened runtime, `SYSTEM_VERSION_COMPAT`; parcial.
- [ ] BC3 — Auditoría de ABI a partir de las codificaciones de tipos de los binarios de las apps, sin las cabeceras del fabricante.
- [x] BC4 — El conjunto de apps 19 funciona (`works` en el gate BC): TextMate, Platypus, Sloth, Firefox, Hex Fiend (KeepingYouAwake en 25.x; Thunderbird retirado de las apps designadas el 2026-11-29); `28cdede29a`, de nuevo sobre `8de197835c`.
- [ ] BC5… — Un grupo de apps designadas por cada subida de `ProductVersion`.

### Carril ARM — arm64

Con el kernel nuevo, y por ahora solo en una máquina virtual.

- [x] ARM0 — El userland y los frameworks compilan para arm64 en la CI (cerca del 96 % de los objetos); no se enlaza ni se arranca nada.
- [ ] ARM1 — Darwin 25 arranca en arm64 en una VM hasta el gate M2; el destino de arranque no está decidido.
- [ ] ARM2 — El escritorio en arm64 en QEMU.
- [ ] ARM3 — Arrancan los binarios arm64 de las apps designadas.

### Carril KX — Kernel nuevo: Darwin 25

`xnu-12377.121.6`, primero x86-64; detalle en [ADR 0003](ADR/0003-Kernel-Upgrade.md).
Desde el 12 dic 2026 `devel` está sobre Darwin 25 y la línea de Darwin 19 es `darwin19`,
congelada; antes, Darwin 25 se levantaba en una rama llamada `darwin25` (las entradas de
abajo usan los nombres de su día).

- [x] KX0 — ADR 0003 aceptado para x86-64, con condiciones; una comprobación de que Darwin 25 compila.
- [x] KX1 — Darwin 25 arranca en QEMU hasta el gate M2 en una rama; después de publicar 19.6.0 y después de R1.
  Hecho el 2 dic 2026: la imagen compilada desde `darwin25` en `8dce76435d` pasa el gate M2
  con TCG y con KVM, y el sistema arranca en el PC 1 con el userland de Darwin 19
  ([ADR 0003, secciones 11 y 12](ADR/0003-Kernel-Upgrade.md)). De los tres atajos marcados
  `SHORTCUT(KX1 2.6)`, la trampa antigua de `mach_msg` ya no está (`0a8b9f69d6`: el
  libsyscall del userland es el de Darwin 25), y desde la etapa 3, paso 9, toda tarea lleva
  el endurecimiento de Mach (`b2f203d2f7`: sin lista de exclusiones), `vfork(2)` ya no está
  (`7f03d30fc9`) y todo binario de plataforma lleva las restricciones de plataforma
  (`4bc556614c`): no queda ninguno de los tres, y sshd no levanta guardas de puertos Mach.
- [x] KX2 — Todos los gates en QEMU, en el PC 1 y en el PC 2. Antes, la etapa 3 lleva el
  userland a Darwin 25. Bloques 0 y 1 hechos el 10 dic 2026
  ([ADR 0003, sección 13](ADR/0003-Kernel-Upgrade.md)): libsyscall, libplatform,
  libpthread, libmalloc, libdispatch, Libc, las hojas, dyld-1378 sin caché compartida,
  objc4-951 y Libsystem-1356 son los de Darwin 25; el barrido de IPC arregló launchd,
  liblaunch, libxpc, libnotify, syslogd, los puertos de CoreFoundation, IOKitUser y
  SystemConfiguration, así que toda tarea lleva el endurecimiento de Mach y todo binario de
  plataforma las restricciones de plataforma. El gate M2 pasa con KVM y con TCG, también el
  M3, el gate BC como antes, y el gate M4 en QEMU y en el PC 1 (`86ce7c2867`, `7a84d43a3e`). Los
  ficheros de firma de código se reescribieron en la sala limpia (10 dic 2026). Bloque 4
  hecho el 13 dic 2026: los atajos del ADR retirados o anotados como permanentes
  (`d585f5cfa0`, `5e4f2bcb27`, `6d362369ed`, `435504ba73`), System Integrity Protection
  aplicada (`0cf145a744`), los binarios de plataforma con `CS_KILL` y `CS_HARD`
  (`68f9c60211`), y las kexts, el escritorio, el instalador y los gates M5 y M6 pasando en
  QEMU. Bloque 5 hecho el 14 dic 2026: con Darwin 25 el gate BC llega tan lejos como la
  matriz de 19.6.0 en todas las apps, y más lejos en Cyberduck y UTM
  ([ADR 0003, sección 14](ADR/0003-Kernel-Upgrade.md)). Bloque 6: sobre `a49867a365` pasan en
  QEMU los gates M2, M3, M4, BC, M5, M6 y el de instalación; el PC 1, instalado desde el medio
  de `8562e34206` y actualizado a `a49867a365`, pasa M2, M3, M4, M5 y el DMG de M6
  (14 dic 2026). Cerrado el 14 dic 2026 por decisión del mantenedor, con el hardware propio
  del PC 2 (GCN 1.0, la BCM57762) sin probar: las pruebas pensadas para el PC 2 se pasaron en
  el PC 1, y ese hardware va con las pruebas en el PC 2 en 25.x.
- [x] KX3 — `devel` pasa a Darwin 25. Hecho en cuanto a la rama el 12 dic 2026: `darwin25`
  se renombró `devel`, y la `devel` anterior `darwin19`, congelada y sin mantenimiento; la
  etiqueta `v19.6.0` queda como referencia. KX2 se cerró el 14 dic 2026.
- [ ] El cliente NFS, que el núcleo de Darwin 25 ya no trae: xnu-12377.121.6 solo tiene el
  servidor, así que `mount_nfs` falla con ENODEV (desde el paso a Darwin 25; problema conocido
  de 25.5.0). Previsto para 25.5.x, tras comprobar si el cliente se publica como proyecto
  aparte y con qué licencia.
- [ ] El Instalador muestra el número de serie de cada disco, en su lista y en su
  confirmación, para distinguir dos discos del mismo modelo y tamaño (dos en el PC 1); antes,
  el driver SATA publica el número de serie. Previsto para 25.5.x (problema conocido de
  25.5.0).

### Carril SU — SwiftUI

Detalle en [SwiftUI.md](SwiftUI.md).

- [ ] SU0 — El inventario de símbolos informa de lo que importan de SwiftUI las apps designadas; en la CI.
- [x] SU0b — La revisión de sala limpia y de licencias de SwiftCrossUI, aprobada el 21 nov 2026.
- [x] SU1 — El diseño, [SwiftUI.md](SwiftUI.md); aprobado el 18 dic 2026.
- [x] SU2 — SwiftCrossUI importado; las apps de prueba de SwiftUI de Minkar muestran sus ventanas. Importado en `23bb300b26` (18 dic 2026, SwiftCrossUI v0.11.0); las pruebas de imagen de las apps de prueba (`swiftui-stacks`, `swiftui-controls`, `swiftui-charts`, `swiftui-engine`, `swiftui-update-cost`) pasan sobre `179a276f72`, en las pruebas de imagen completas del PC 1.
- [ ] SU3 — Cada símbolo de SwiftUI que importan los binarios designados existe con el mismo nombre y la misma disposición.
- [x] SU4 — Arranca un binario publicado que enlaza SwiftUI (candidata: iTerm2). iTerm2 3.7.8 es `works` en el gate BC desde `e00e3892ff` (21 dic 2026) y sobre `179a276f72` ([Compatibility.es.md](Compatibility.es.md)). SU3 no está hecho: UTM todavía necesita símbolos de SwiftUI que Minkar no da.

### Carril R — Estructura

El núcleo se queda en un repositorio; el resto sale por pasos. Detalle en
[Structure.md](Structure.md).

- [x] R0 — El inventario y Structure.md (aceptado); no se mueve nada. `697a4f2656` `a3f373ba29`
- [x] R1 — El toolchain a su propio repositorio ([minkaros/minkar-toolchain](https://github.com/minkaros/minkar-toolchain), versión 21.1.6-swift6.4.2-1), como artefacto fijado, con AArch64 (30 Nov 2026; [Structure.md](Structure.md#how-it-was-done)). `a4724777a2` `70bcc08709` `02c4588bce` `5cfe359f5b`
- [ ] R2 — Las fuentes de terceros de BSD como descargas fijadas más parches; 25.x.
- [ ] R3 — La CI publica cada capa compilada; 25.x, después de R1.
- [ ] R4 — Las apps de Atlas a su propio repositorio ([minkaros/minkar-apps](https://github.com/minkaros/minkar-apps)), compiladas con el SDK. En curso: el piloto, Información del sistema, está hecho (30 dic 2026). `6e3ade9a53`

### Pista de la GPU

En paralelo con todo, y base del requisito de rendimiento. GCN 1.0 (PC 2): G1–G4 hechos,
falta G5 (Metal); sus relojes y las pruebas en el PC 2, en 25.x. RDNA2 (PC 1): R0–R2
hechos, sigue R2b; R3–R4 dan allí la GPU a WebRender y al compositor. Después Intel Gen9.
Detalle en [GPU.md](GPU.md).

## Próximos pasos

Darwin 25 está hecho (KX2 y KX3) y publicado, de la 25.5.0 a la 25.5.3. Ahora, en `devel`:

1. **R4:** el resto de las apps de Atlas sale del árbol, por tandas
   ([Structure.md](Structure.md#6-r4--atlass-apps-to-their-own-repository), en inglés); el
   Editor de texto, al final, cuando sus pestañas no usen ninguna interfaz privada.
2. **Fiabilidad:** lo que hace fallar a veces a KeepingYouAwake y a IINA se arregla antes de
   la 25.6.0, y las pruebas que fallan cada noche se arreglan o se explican.
3. **La GPU del PC 1:** lo que queda de R3 y R2b, y después la R4 de [GPU.md](GPU.md) (Vulkan).

Más adelante en 25.x: los casos del cargador (BC2), los símbolos de SwiftUI que faltan (SU3),
el audio USB (AU7), el reposo (S3), MB4, D4, K4, el cliente NFS, R2, R3 y las pruebas en el PC 2.

## Riesgos

| Riesgo | Mitigación |
| --- | --- |
| Un equipo pequeño con muchas capas abiertas | Gates en orden; dos carriles más el audio y la GPU; alcance congelado por versión |
| Poca gente con experiencia en XNU | El arranque documentado paso a paso; primero QEMU |
| CF-Lite es anterior a las API que usan las apps | swift-corelibs CF como referencia; pruebas de puente en cada cambio |
| Los drivers de GPU, el bloque más largo | Una pista en paralelo, una familia cada vez |
| `ProductVersion` subida con la API incompleta | Stubs ruidosos; el gate BC antes de cada subida |
| Apps designadas poco representativas | La lista se revisa en cada subida |
| Piezas no publicadas del kernel nuevo | Listadas en el ADR 0003; un prototipo en una rama |
| Licencias y sala limpia | Una revisión de licencia en cada importación; los valores de interfaz sin fuente nunca se inventan; las marcas, contadas por `tools/check/unsourced.py` (no a mano): <!-- unsourced:count:begin -->210 marcas en 149 ficheros: 25 propias de Minkar, 74 en espera y 111 abiertas (106 valores distintos)<!-- unsourced:count:end -->, listadas en [Licensing.md](Licensing.md#interface-values-without-a-source) (en inglés) |
