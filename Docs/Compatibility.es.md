# Compatibilidad

Hasta dónde llega en Minkar el binario publicado de cada app designada, y qué frameworks
piden esas apps que Minkar todavía no tiene. Para quien elige en qué trabajar. Última
revisión: 14 dic 2026. Es una copia de [Compatibility.md](Compatibility.md) y se actualiza
en el mismo commit.

El trabajo en frameworks se ordena por esta página y por el registro de stubs ruidosos,
sea cual sea la API a la que pertenece un símbolo. Las partes generadas (entre los
marcadores `compat:`) salen de `bmake progress`; no se editan a mano.

## La matriz

El gate BC (`bmake bc-check`; carril BC en [ROADMAP.es.md](ROADMAP.es.md)) instala en la
imagen el binario publicado de cada app designada como lo haría un usuario, lo arranca con
el usuario de la sesión y anota hasta dónde llegó en
[progress/compatibility.tsv](progress/compatibility.tsv) (`BC_UPDATE=yes` lo escribe).

La matriz de abajo es la de Darwin 25 (`devel`, System Integrity Protection en `0x3FB`).
Cada app llega tan lejos como en 19.6.0 (`v19.6.0`, Darwin 19), etapa por etapa. De los
binarios designados solo los de iTerm2 y VSCodium usan chained fixups, y ninguno llega
todavía a dyld: iTerm2 se detiene en su firma y VSCodium en su imagen de disco APFS.

<!-- compat:matrix:begin -->
_Comprobado: 2026-12-18 on 42fbf08e8d; ProductVersion 26.0; the gate took 12 minutes._

10 de 16 apps funcionan; 1 más muestran una ventana.

### El conjunto 19 (BC4)

| App | Versión | Mínima | Arquitecturas | Resultado | Menús | Motivo |
| --- | --- | --- | --- | --- | --- | --- |
| Firefox | 160.0 | 10.15 | arm64, x86_64 | `works` | sí | as minkar; a window at 0,22, 1280x708; menus, About, a local page loaded, its title shown, Quit and a second launch |
| HexFiend | 2.18.1 | 10.14.6 | arm64, x86_64 | `works` | sí | as minkar; a window at 167,275, 367x442; menus, About, a byte typed into a file and a copy saved, Quit and a second launch |
| KeepingYouAwake | 1.6.8 | 10.13 | arm64, x86_64 | `works` | no | as minkar; its item in the menu bar at 1020,11; its menu, on and off (caffeinate running), Quit and a second launch |
| Platypus | 5.4.1 | 10.11 | arm64, x86_64 | `works` | sí | as minkar; a window at 308,127, 664x546; menus, About, an app made from a script runs it, Quit and a second launch |
| Sloth | 3.4 | 10.13 | arm64, x86_64 | `works` | sí | as minkar; a window at 322,97, 892x633; menus, About, its list of open files has rows (launchd (151)), Quit and a second launch |
| TextMate | 2.0.23 | 10.12 | arm64, x86_64 | `works` | sí | as minkar; a window at 426,164, 427x425; menus, About, a document typed into and saved, Quit and a second launch |

### Las apps designadas siguientes (BC5 en adelante)

| App | Versión | Mínima | Arquitecturas | Resultado | Menús | Motivo |
| --- | --- | --- | --- | --- | --- | --- |
| Cyberduck | 9.6.0 | 10.13 | arm64, x86_64 | `window` | sí | as minkar; a window at 374,204, 532x392; works: no check of its own action yet |
| IINA | 1.5.1 | 11 | arm64, x86_64 | `no-load` | no | as minkar; dyld[2414]: Library not loaded: /System/Library/PrivateFrameworks/PIP.framework/Versions/A/PIP Referenced from: <6C3E684E-70D8-35EE-AB4A-DEF847BECBE9> /Applications/IINA.app/Contents/MacOS/IINA Reason: tried: '/System/Library/PrivateFrameworks/PIP.framework/Versions/A/PIP' (no such file,  |
| iTerm2 | 3.7.8 | 13.0 | arm64, x86_64 | `no-load` | no | as minkar; dyld[1604]: Library not loaded: /usr/lib/libaprutil-1.0.dylib Referenced from: <4832CBF2-1972-3106-9D71-45BD06069A51> /Applications/iTerm.app/Contents/MacOS/iTerm2 Reason: tried: '/usr/lib/libaprutil-1.0.dylib' (no such file, no dyld cache)  |
| KeePassXC | 2.8.0 | 12.0 | x86_64 | `no-load` | no | as minkar; dyld[2277]: Library not loaded: /System/Library/Frameworks/PCSC.framework/Versions/A/PCSC Referenced from: <C2516E20-6F4A-3B35-AB8B-2893E1CA7165> /Applications/KeePassXC.app/Contents/MacOS/KeePassXC Reason: tried: '/System/Library/Frameworks/PCSC.framework/Versions/A/PCSC' (no such file,  |
| LibreOffice | 26.8.3 | 11.0.0 | x86_64 | `works` | sí | as minkar; a window at 128,70, 1024x588; menus, About, a text document typed into and saved, Quit and a second launch |
| Skim | 1.7.19 | 10.13 | arm64, x86_64 | `works` | sí | as minkar; a window at 334,104, 480x382; menus, About, a PDF opened, Quit and a second launch |
| Transmission | 4.1.4 | 12.0 | arm64, x86_64 | `works` | sí | as minkar; a window at 71,309, 480x309; menus, About, a torrent opened, its name shown, Quit and a second launch |
| UTM | 5.0.9 | 12.0 | arm64, x86_64 | `no-load` | no | as minkar; dyld[2728]: Library not loaded: /System/Library/Frameworks/SwiftUI.framework/Versions/A/SwiftUI Referenced from: <2104DE3A-AF91-3CEC-9564-A27EAB40FF40> /Applications/UTM.app/Contents/MacOS/UTM Reason: tried: '/System/Library/Frameworks/SwiftUI.framework/Versions/A/SwiftUI' (no such file,  |
| VLC | 3.0.24 | 10.7.5 | arm64, x86_64 | `works` | sí | as minkar; a window at 418,22, 716x355; menus, About, a sound file opened, its name on the window, Quit and a second launch |
| VSCodium | 1.143.17232 | 12.0 | x86_64 | `no-load` | no | as minkar; dyld[3114]: Library not loaded: /System/Library/Frameworks/AVFAudio.framework/Versions/A/AVFAudio Referenced from: <4C4C44E5-5555-3144-A12E-92EF29D7B335> /Applications/VSCodium.app/Contents/Frameworks/Electron Framework.framework/Versions/A/Electron Framework Reason: tried: '/System/Libra |

Resultados, del que menos llega al que más:

- `install`: no se pudo instalar el archivo descargado
- `signature`: el kernel rechazó su firma
- `no-load`: dyld no pudo cargarla (falta una biblioteca o un símbolo)
- `before-main`: terminó antes de que corrieran los inicializadores de sus bibliotecas
- `at-start`: terminó después, antes de mostrar una ventana
- `no-window`: corre, pero no mostró ninguna ventana
- `min-version`: su versión mínima es mayor que la que reporta Minkar y no mostró ventana (el motivo dice hasta dónde llegó)
- `not-run`: el gate no llegó a ella
- `window`: muestra una ventana (el motivo dice hasta dónde llegaron las comprobaciones de works)
- `works`: además de la ventana, sus menús funcionan (su About se abre y se cierra), una acción propia hace lo que debe, comprobado por su efecto, sale limpia y vuelve a arrancar
<!-- compat:matrix:end -->

Una app que vive en la barra de menús (`LSUIElement` en su Info.plist, como KeepingYouAwake)
no tiene ventana que mostrar (decidido el 2026-12-16): para ella, `window` es que su icono
aparece en la barra de menús, y `works` es, en este orden, que un clic secundario en el
icono abre su menú y Escape lo cierra, un clic la activa y se ve su efecto (KeepingYouAwake:
corre `caffeinate`), otro clic la desactiva y el efecto termina, Salir desde su menú la
cierra antes de 30 segundos sin fallo y sin dejar nada de lo que arrancó, y un segundo
arranque vuelve a mostrar el icono. La pregunta de primer arranque que una app hace antes
de su ventana (la de VLC) se contesta una vez como un usuario, con la opción que no activa
red ni actualizaciones; las comprobaciones que siguen son las mismas.

## Bibliotecas que aún le faltan a cada app

Para cada app designada que aún no funciona, las bibliotecas y frameworks del sistema que
requieren sus binarios (un enlace débil no cuenta) y que Minkar no tiene, de menos a más.
El gate BC las lee de los comandos de carga de los propios binarios de la app y escribe
[progress/missing-libraries.tsv](progress/missing-libraries.tsv) en cada pasada que
actualiza la matriz. Cada pasada añade además una línea a
[progress/compatibility-history.tsv](progress/compatibility-history.tsv), que solo crece:
la fecha, el commit, el ProductVersion, cuántas apps funcionan y muestran ventana, y qué
cambió.

<!-- compat:libraries:begin -->
| App | Resultado | Faltan | Bibliotecas que requiere y Minkar no tiene |
| --- | --- | ---: | --- |
| Cyberduck | `window` | 1 | JavaRuntimeSupport |
| KeePassXC | `no-load` | 4 | ColorSync, libncurses.5.4.dylib, Network, PCSC |
| IINA | `no-load` | 7 | ColorSync, CoreDisplay, libcharset.1.dylib, libswiftNetwork.dylib, PIP (private), SafariServices, SwiftUI |
| iTerm2 | `no-load` | 8 | Charts, Contacts, DeviceCheck, libaprutil-1.0.dylib, libncurses.5.4.dylib, libsandbox.1.dylib, libswiftNetwork.dylib, SwiftUI |
| UTM | `no-load` | 9 | Hypervisor, libarchive.2.dylib, libncurses.5.4.dylib, libsasl2.2.dylib, libswiftNetwork.dylib, MetalFX, ParavirtualizedGraphics, SwiftUI, vmnet |
| VSCodium | `no-load` | 16 | AVFAudio, CoreBluetooth, CoreHaptics, CoreMediaIO, CoreML, CoreWLAN, CryptoTokenKit, ForceFeedback, GameController, GSS, libpmenergy.dylib, libpmsample.dylib, libsandbox.1.dylib, MediaAccessibility, Network, StoreKit |
<!-- compat:libraries:end -->

## Frameworks que piden las apps designadas

Cada framework que importa una app designada y que Minkar no tiene, y los que tiene solo
en parte, desde [progress/frameworks.tsv](progress/frameworks.tsv): cuántas de las apps
designadas lo importan, cuántos símbolos distintos importan de él y, de esos, cuántos
implementa Minkar, cuántos son stubs ruidosos (funciones cuyo código llama a
`_minkar_stub`, `<minkar/stub.h>`), cuántos son funciones cuyo código solo retorna y
cuántos faltan. Las clases van juntas: un stub ruidoso, o una función que solo retorna,
está exportado, así que la app enlaza, pero no hace el trabajo. Una clase de Objective-C cuenta
como implementada; sus métodos stub los cuenta el inventario de selectores. Para refrescar
los datos, se pasa `tools/symbols/symbol-inventory.py` por las apps (escribe `stubs.tsv`) y
`tools/symbols/trivial-functions.py` al mismo informe, y después
`tools/compat/matrix.py --frameworks <el informe> Docs/progress/frameworks.tsv`.

Estado: **Plan**, en el roadmap; **Partial**, el framework existe con parte de su API;
**Decide**, sin plan todavía; **Out**, fuera del alcance decidido (los servicios en la
nube del fabricante) u obsoleto.

<!-- compat:frameworks:begin -->
De los 12619 símbolos que las apps designadas importan del sistema, 11164 están implementados, 34 son stubs ruidosos, 77 son funciones cuyo código solo retorna (nada, cero, una constante o su argumento) y faltan 1344. Las funciones que solo retornan están en revisión: cada una se justifica en una línea (`tools/symbols/trivial-reviewed.tsv`, cuentan como implementadas) o pasa a stub ruidoso.

| Framework | Apps | Símbolos | Implementados | Stubs ruidosos | Solo retornan | Faltan | Estado |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| AppKit | 16 | 847 | 834 | 0 | 4 | 9 | Partial |
| CoreFoundation | 16 | 542 | 540 | 0 | 2 | 0 | Partial |
| CoreServices | 16 | 182 | 167 | 4 | 0 | 11 | Partial |
| Foundation | 16 | 936 | 890 | 1 | 2 | 43 | Partial |
| Security | 16 | 292 | 268 | 14 | 1 | 9 | Partial |
| ApplicationServices | 14 | 210 | 205 | 4 | 1 | 0 | Partial |
| CoreGraphics | 14 | 423 | 416 | 2 | 4 | 1 | Partial |
| Carbon | 10 | 55 | 51 | 1 | 1 | 2 | Partial |
| ImageIO | 10 | 32 | 31 | 0 | 1 | 0 | Partial |
| CoreText | 9 | 148 | 146 | 1 | 1 | 0 | Partial |
| Metal | 8 | 60 | 59 | 0 | 1 | 0 | Plan (pista GPU) |
| CoreImage | 5 | 49 | 47 | 0 | 0 | 2 | Partial |
| VideoToolbox | 5 | 78 | 73 | 0 | 5 | 0 | Partial |
| Accelerate | 4 | 47 | 47 | 0 | 0 | 0 | Partial |
| CFNetwork | 4 | 46 | 44 | 0 | 0 | 2 | Partial |
| LocalAuthentication | 4 | 1 | 1 | 0 | 0 | 0 | Partial |
| MediaPlayer | 4 | 25 | 25 | 0 | 0 | 0 | Partial |
| ColorSync | 3 | 10 | 9 | 1 | 0 | 0 | Plan |
| CoreLocation | 3 | 7 | 7 | 0 | 0 | 0 | Partial |
| CoreMIDI | 3 | 25 | 24 | 0 | 1 | 0 | Partial |
| MetalKit | 3 | 7 | 7 | 0 | 0 | 0 | Plan (pista GPU) |
| ScreenCaptureKit | 3 | 14 | 14 | 0 | 0 | 0 | Partial |
| SwiftUI | 3 | 1022 | 182 | 0 | 12 | 828 | Plan (carril SU) |
| Accessibility | 2 | 3 | 3 | 0 | 0 | 0 | Partial |
| AudioUnit | 2 | 15 | 15 | 0 | 0 | 0 | Plan (AU9) |
| AuthenticationServices | 2 | 38 | 38 | 0 | 0 | 0 | Partial |
| IOBluetooth | 2 | 8 | 7 | 1 | 0 | 0 | Partial |
| OpenDirectory | 2 | 8 | 8 | 0 | 0 | 0 | Partial |
| ScriptingBridge | 2 | 2 | 2 | 0 | 0 | 0 | Partial |
| Vision | 2 | 21 | 21 | 0 | 0 | 0 | Partial |
| AppIntents | 1 | 216 | 0 | 0 | 0 | 216 | Decide |
| CoreDisplay | 1 | 1 | 0 | 1 | 0 | 0 | Partial |
| DeviceCheck | 1 | 1 | 1 | 0 | 0 | 0 | Out |
| DiskImageKit | 1 | 33 | 0 | 0 | 0 | 33 | Decide |
| FoundationModels | 1 | 70 | 0 | 0 | 0 | 70 | Decide |
| Hypervisor | 1 | 19 | 18 | 1 | 0 | 0 | Partial |
| JavaRuntimeSupport | 1 | 23 | 0 | 0 | 0 | 23 | Decide |
| StoreKit | 1 | 3 | 3 | 0 | 0 | 0 | Out |
| Symbols | 1 | 6 | 0 | 0 | 0 | 6 | Decide |
| TipKit | 1 | 28 | 0 | 0 | 0 | 28 | Decide |
| VisionKit | 1 | 40 | 0 | 0 | 0 | 40 | Decide |
| vmnet | 1 | 20 | 17 | 3 | 0 | 0 | Partial |
<!-- compat:frameworks:end -->

Estado y notas, escritos a mano: la tabla toma el estado de aquí, y solo lista un
framework que Minkar tiene si tiene línea aquí. Un framework que falta y no tiene línea es
Decide. Los símbolos que faltan en los frameworks que Minkar tiene están en el registro de
stubs ruidosos.

- **Accelerate**: Partial — vDSP (aritmética, transformadas de Fourier, filtros), vForce y las conversiones de vImage que importan las apps (AU9); BLAS y LAPACK cuando una app los pida.
- **AudioUnit**: Plan (AU9) — la unidad de salida existe; alojar unidades de terceros y CoreAudioKit en AU9.
- **Accessibility**: Partial — contenido propio para tecnologías de asistencia y el ajuste del punto de inserción sin parpadeo; sin lector de pantalla.
- **AuthenticationServices**: Partial — sin proveedores de inicio de sesión; las peticiones de llaves de acceso terminan sin atender (aún no hay autenticador).
- **ColorSync**: Plan — sobre Little CMS.
- **CoreImage**: Partial — el registro de CIFilter, las unidades de imagen y un contexto sobre CoreGraphics; faltan los kernels y la mayoría de los filtros.
- **CoreLocation**: Partial — los servicios de ubicación, apagados.
- **CoreMIDI**: Partial — el servidor MIDI, endpoints virtuales entre procesos y el driver IAC (AU8); aún sin drivers de hardware MIDI.
- **DeviceCheck**: Out — servicio en la nube del fabricante.
- **IOBluetooth**: Partial — sin driver de Bluetooth.
- **LocalAuthentication**: Partial — todavía no hay con qué autenticar.
- **MediaPlayer**: Partial — lo que se reproduce y los mandos remotos.
- **Metal**: Plan (pista GPU) — la API existe sin dispositivo; darling-metal e Indium.
- **MetalKit**: Plan (pista GPU) — `MTKView` dibuja para su delegado sin drawable.
- **OpenDirectory**: Partial — Directory Services con `directoryd`; solo nodos locales.
- **ScreenCaptureKit**: Partial — pantallas, ventanas y aplicaciones capturadas a resolución de puntos; sin audio ni cursor.
- **ScriptingBridge**: Partial — las clases existen; todavía no alcanzan ninguna aplicación (no hay Open Scripting Architecture).
- **StoreKit**: Out — servicio en la nube del fabricante.
- **SwiftUI**: Plan (carril SU) — capa pública propia de Minkar sobre un motor basado en SwiftCrossUI; ver [SwiftUI.md](SwiftUI.md).
- **VideoToolbox**: Partial — decodificación (H.264, HEVC, VP9, AV1) con FFmpeg; sin codificador.
- **Vision**: Partial — sin reconocimiento de texto.

**Todavía no los importa ninguna app designada** (salen de esta lista cuando una lo haga):
Accounts, AGL, AppleScriptKit, AppleScriptObjC, AudioVideoBridging, Automator,
BusinessChat, CalendarStore, CloudKit, Collaboration, ContactsUI, CoreAudioKit,
CoreSpotlight, DirectoryService, DriverKit, DVDPlayback, EndpointSecurity, EventKit,
ExecutionPolicy, ExternalAccessory, FileProvider, FileProviderUI, FinderSync, GameKit,
GameplayKit, GLKit, GLUT, ICADevices, ImageCaptureCore, InputMethodKit, InstallerPlugins,
IOBluetoothUI, IOUSBHost, JavaVM, LDAP, LinkPresentation, MapKit, MediaLibrary,
MediaToolbox, MetalPerformanceShaders, ModelIO, MultipeerConnectivity, NaturalLanguage,
NetFS, NetworkExtension, NotificationCenter, OpenAL, OpenCL, PencilKit, Photos, PhotosUI,
PushKit, Python, RealityKit, Ruby, SceneKit, ScreenSaver, SecurityFoundation, Social,
SoundAnalysis, Speech, SpriteKit, SyncServices, SystemExtensions, Tk, TWAIN,
VideoSubscriberAccount.

## Lo que Minkar tiene

Accelerate (vDSP, vForce, las conversiones de vImage), Accessibility (en parte), AddressBook,
AppKit, ApplicationServices (con PrintCore), AudioToolbox, AudioUnit (la
unidad de salida), AVFoundation, AVKit, Carbon, CFNetwork, Cocoa, Combine, CoreAudio,
CoreData, CoreFoundation, CoreGraphics, CoreImage (en parte), CoreMedia, CoreServices,
CoreText, CoreVideo, DiskArbitration, ExceptionHandling, Foundation, ImageIO, IOKit,
IOSurface, MediaPlayer, OpenDirectory (en parte), OpenGL (Mesa, en vistas y capas),
OSAKit, PDFKit, PreferencePanes, Quartz, QuartzCore, QuickLook, ScreenCaptureKit, ScriptingBridge (en parte), SecurityInterface (el candado), Security (un
subconjunto), ServiceManagement, System, SystemConfiguration, UniformTypeIdentifiers,
UserNotifications, VideoToolbox (decodificación), WebKit (sobre el motor de WPE WebKit),
XCTest y JavaScriptCore (privado, dentro de WPE WebKit). Presentes, a la espera del hardware o de un bloque
posterior: CoreMIDI, Metal, MetalKit, Vision, CoreLocation, LocalAuthentication,
AuthenticationServices, IOBluetooth.

## Servicios del sistema que faltan

| Servicio | Estado | Notas |
| --- | --- | --- |
| Indexado para búsquedas | Plan (25.x, K4) | `MDItem` y `mdls`, `mdfind` (busca en el disco), `mdutil`; sin indexador todavía (decidido el 23 nov 2026) |
| Imprimir en impresoras | Partial | Impresoras de red que aceptan PDF (IPP Everywhere) con `cupsd`, PrintCore y el panel Impresoras; las USB en 19.6.0 |
| Wi-Fi y Bluetooth | Decide | Todavía sin drivers |
| Cámara y captura de vídeo | Decide | |
| Autorización (authd, derechos, contraseña de administrador) | Hecho | authd y cliente APSL, el Agente de autorización de Atlas, `AuthorizationExecuteWithPrivileges`, el candado de los paneles (SecurityInterface) |
| Llavero con cifrado | Plan | El subconjunto actual de Security se sustituye por las fuentes APSL de Security |
| Copias de seguridad (`tmutil`) | Plan (25.x) | Se mueve con las copias de seguridad (decidido el 23 nov 2026) |
| Accesibilidad (lector de pantalla, servidor de accesibilidad) | Decide | Existen los ajustes y el contenido propio del framework Accessibility |
| Asistente de voz, dictado, almacenamiento en la nube, tienda de apps, continuidad entre dispositivos | Out | Servicios del fabricante |
