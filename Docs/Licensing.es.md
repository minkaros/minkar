# Licencias: sustituir la APSL 1.x

El código propio de Minkar es BSD-2-Clause; el de terceros conserva su licencia, listada en
[NOTICE](../NOTICE). Parte del código del que viene Minkar sigue bajo las versiones 1.0, 1.1
y 1.2 de la Apple Public Source License. La FSF no considera libres esas versiones (sí la
2.0, aunque es incompatible con la GPL), así que Minkar está sustituyendo cada fichero que
las lleva. Esta página es el plan y su estado.

## Estado

El 1 de diciembre de 2026, `devel` tiene 111 ficheros bajo la APSL 1.x (110 bajo la 1.1 y 1
bajo la 1.2; ya ninguno bajo la 1.0), frente a 855 esa misma mañana. [tools/check/apsl1x-allowed.txt](../tools/check/apsl1x-allowed.txt)
los lista uno a uno, y NOTICE los resume por componente. La lista solo puede encoger:
`tools/check/apsl1x.py`, que ejecuta la CI, falla si un fichero bajo la APSL 1.x no está en
ella, y si la lista nombra un fichero que ya no lo está (`apsl1x.py --update` lo quita).

Casi todo lo que queda se compila (unas 60.000 líneas).

## Cómo sale un fichero

Por orden de preferencia:

1. **Se borra**, si nada lo compila, lo instala ni lo incluye.
2. **Se sustituye por código libre ya publicado**: una versión posterior del mismo componente
   bajo la APSL 2.0 u otra licencia libre, o un equivalente de FreeBSD o NetBSD, tras la
   revisión habitual de licencia y origen.
3. **Se reescribe en sala limpia**, como BSD-2-Clause: lo escribe alguien que no ha leído el
   fichero, a partir de cómo lo usa el resto del código (sus llamadas, tipos y cabeceras
   públicas) y de documentación pública, anotando de dónde sale cada decisión (como `iig`).

Quien reescribe un fichero no lo lee, ni su historial, ni copias suyas en otros sitios; el
fichero se aparta antes de empezar. La reescritura se comprueba contra el comportamiento del
original (pruebas, puertas de arranque), nunca contra su código.

## Hitos

| | Qué | Tamaño |
|---|---|---|
| L0 | NOTICE lista todo lo que está bajo la APSL 1.x; la CI rechaza ficheros nuevos | hecho el 1 dic 2026 |
| L1 | Borrar lo que no se usa; traer la sustitución de dtrace de la rama darwin25 | hecho el 1 dic 2026 |
| L2 | Por componente: ¿hay una versión libre o un equivalente BSD? Un informe; decide el mantenedor | una semana |
| L3 | El kernel: los ficheros de xnu bajo la APSL 1.x (kdebug, stackshot, firma de código, trust cache, SETUP...), con el paso a Darwin 25 | 2–4 semanas |
| L4 | Los kexts de Darwin 19 (AppleAPIC, AppleI386PCI, ApplePS2Controller, AppleIntelPIIXATA, IOATAFamily, IOPCIFamily, IOGraphics...), tras ver cuáles necesita aún el hardware objetivo | 4–8 semanas |
| L5 | El userland: libsystem_info, libsystem_c, dyld, las cabeceras de IOKit, lo que Security aún compila, con el paso del userland a Darwin 25 | 2–4 semanas |
| L6 | Ningún fichero bajo la APSL 1.x en ningún sitio: la lista vacía y NOTICE sin esa sección | días |

Ya hecho: los ficheros de dtrace bajo la APSL 1.1 son propios de Minkar, y las herramientas
CTF de minkar-toolchain no tienen ninguno. hfs.util está reescrito en sala limpia (BSD-2-Clause) y
fstyp_hfs, que nada usaba, ya no está.
