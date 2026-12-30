# Minkar

Minkar es un sistema operativo libre para PC x86-64 que ejecuta los binarios publicados
de las apps hechas para la plataforma de referencia, sin modificarlos ni recompilarlos. Se
apoya en el kernel y el runtime de Darwin (XNU, objc4, CoreFoundation), en su propio
Foundation y su AppKit basado en Cocotron, y en el userland de FreeBSD, con código nuevo
para los huecos. Su escritorio es Atlas, con su propio lenguaje visual.

Última revisión: 27 nov 2026. Es una copia de [README.md](README.md) y se actualiza en el
mismo commit.

## Estado

<!-- progress:readme:begin -->
**Funciona hoy**

- Arranca en PC x86-64 genéricos (PC 1, PC 2) y en QEMU, desde SATA, NVMe o virtio, con todas las CPU
- Una base Unix: launchd, red, SSH y 354 de las 367 órdenes del sistema de referencia
- Objective-C, Swift 6.4, Foundation y Combine; siete herramientas libres pasan sus pruebas
- Un servidor de ventanas que compone en la GPU y el escritorio Atlas: inicio de sesión, barra de menús, Dock, Files, Preferencias
- Las apps de Atlas: Terminal, Editor de texto, Calculadora, Discos y siete más; imágenes de disco, impresión, un instalador
- WebKit sobre WPE, audio, MIDI y vídeo (CoreAudio, CoreMIDI, AVFoundation, los medios de WebKit)
- 15 de las 16 apps designadas desde sus binarios publicados: Firefox, LibreOffice, VLC, iTerm2, VSCodium...

**En curso**

- Las apps de Atlas a su propio repositorio (R4): el piloto, Información del sistema, está hecho
- Fiabilidad: KeepingYouAwake e IINA fallan a veces, y algunas pruebas cada noche
- Drivers de GPU: la RDNA2 del PC 1 copia y se recupera de un cuelgue (R3), activada a mano

**Siguiente**

- 25.6.0: cada app designada que funciona lo hace siempre
- 25.x: MB4, D4, K4, audio USB, reposo, los casos del cargador (BC2), Vulkan en el PC 1, las pruebas en el PC 2
- Después de 25.x: arm64 en QEMU, SwiftUI, rendimiento

_Actualizado el 2026-12-30, devel `c4fdaaded0`_
<!-- progress:readme:end -->

Todos los hitos: [Docs/Progress.md](Docs/Progress.md). Qué apps funcionan y hasta dónde:
[Docs/Compatibility.es.md](Docs/Compatibility.es.md).

## Características

- **Compatibilidad binaria**, el objetivo principal: arrancan y funcionan los binarios
  publicados de un conjunto de apps designadas, un nivel de API por detrás del actual de la
  plataforma de referencia.
- **Compatibilidad de fuentes:** una app Cocoa se puede compilar en Minkar y ejecutar.
- **El escritorio Atlas:** una barra de menús que refleja la app activa, un Dock, Files,
  Preferencias del sistema y apps de uso diario, sobre las API Cocoa que esperan las apps.
- **La organización de la plataforma de referencia:** `/Library`, `/System`, `/Users`,
  `/Volumes`, apps en paquetes, instaladas desde imágenes de disco.
- **Sistemas de archivos:** HFS+ (la raíz), FAT y exFAT (lectura y escritura), NFS; APFS en
  solo lectura.
- **Aceleración por GPU:** un compositor pensado para la GPU, drivers de AMD y el Vulkan de
  Mesa, con un rendimiento igual o mejor que el del sistema de referencia en la misma
  máquina como gate de una versión.
- **Seguridad:** firmas de código y entitlements comprobados por el kernel, y un sandbox
  para las apps.
- **Un entorno Unix actual:** los shells y las herramientas de hoy, de FreeBSD y de sus
  propios proyectos.

## Probarlo

Minkar 25.5.3, una Pre Alpha para probar el sistema y contribuir a él, tiene una imagen
para descargar: [la versión 25.5.3](https://github.com/minkaros/minkar/releases/tag/v25.5.3). Grábala en un USB y arranca un PC desde él; su
Instalador **usa el disco entero que elijas y lo borra**
([las notas de la versión](Docs/Releases/25.5.3.md#installing)). Para compilar una y
arrancarla en QEMU, mira el [inicio rápido](Docs/BUILDING.es.md#inicio-rápido).

## Por dónde empezar

- [Docs/README.md](Docs/README.md): la documentación, por lector.
- [Docs/CONTRIBUTING.es.md](Docs/CONTRIBUTING.es.md): cómo contribuir, y las primeras tareas.
- [Docs/Compatibility.es.md](Docs/Compatibility.es.md): qué apps funcionan y qué necesitan.
- [Docs/Releases/25.5.3.md](Docs/Releases/25.5.3.md): las notas de Minkar 25.5.3, una versión de
  seguridad (en inglés). Las anteriores no son seguras.
- [SECURITY.md](SECURITY.md): qué versiones reciben correcciones y cómo avisar de un fallo de
  seguridad (en inglés).

## Créditos

Minkar es un fork de [ravynOS](https://github.com/ravynsoft/ravynos). Sus colaboradores
hasta el fork están en [CREDITS-ravynOS.txt](CREDITS-ravynOS.txt), y la licencia propia de
ravynOS en [LICENSE-ravynOS](LICENSE-ravynOS). Los colaboradores de Minkar están en
[AUTHORS](AUTHORS).

## Marcas

Ver [TRADEMARKS.md](TRADEMARKS.md).

## Licencia

El código escrito para Minkar va bajo la licencia BSD de 2 cláusulas
([LICENSE-minkar](LICENSE-minkar)). Cada otro archivo mantiene la licencia con la que
llegó; ver [NOTICE](NOTICE) para los componentes de terceros y sus licencias.
