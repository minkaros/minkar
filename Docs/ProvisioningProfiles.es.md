# Perfiles de aprovisionamiento

Un programa firmado fuera de la trust cache puede pedir un entitlement
restringido (uno que no sea `com.apple.security.*`, `com.apple.developer.*` ni
`com.apple.application-identifier`; ADR 0001) solo si su perfil de
aprovisionamiento lo permite. Hasta el 18 dic 2026 ese programa se rechazaba
siempre. Ahora el kernel pregunta en cada arranque y decide el perfil. Es lo
que necesitan iTerm2 (`keychain-access-groups`), KeePassXC (el mismo) y UTM
(`com.apple.vm.device-access`, `com.apple.vm.networking`).

Un perfil aceptado no da ningún privilegio al programa: le deja arrancar, y
ningún servicio de Minkar concede nada por esos entitlements.

## Cómo

- **MinkarCodeIntegrity** (`Kernel/Extensions/MinkarCodeIntegrity`):
  `check_signature` ya no rechaza un entitlement restringido fuera de la trust
  cache. `check_launch` (el gancho MAC de las restricciones de arranque, que
  corre en cada exec y posix_spawn tras cargar la imagen) pregunta a
  profilecheckd por el ejecutable principal: su ruta y el hash de su
  CodeDirectory.
- **profilecheckd** (`CoreServices/profilecheckd`, binario de plataforma en la
  trust cache, arrancado por launchd y mantenido vivo) recoge las peticiones
  con `__mac_syscall("MinkarCodeIntegrity", 2, ...)` y responde con la llamada
  3 (`ProfileService.h`). El kernel solo acepta esas llamadas de un binario de
  plataforma con el entitlement `org.minkar.code-integrity.profile-service`, y
  de un proceso a la vez.
- **Fallo cerrado.** Sin servicio, con la cola llena, sin respuesta en 30
  segundos o con la espera interrumpida, el arranque se rechaza. Los binarios
  de plataforma nunca dependen de profilecheckd.
- `profilecheckd -c RUTA` juzga un programa sin el kernel y dice por qué. Los
  rechazos están en el registro del kernel (`MinkarCodeIntegrity: refused
  RUTA: restricted entitlement NOMBRE outside the trust cache: MOTIVO`) y en
  `/var/log/profilecheckd.log`.

## Qué se comprueba

En orden; cualquier fallo rechaza.

1. **La firma del código** (Security, libsecurity_codesigning sobre el CMS del
   árbol): verifica, llega a las raíces del fabricante (`anchor apple
   generic`) y su equipo (el OU del certificado) es el de la CodeDirectory.
   Debe ser la firma que cargó el kernel: el mismo hash de CodeDirectory. Las
   páginas las comprueba el kernel, y los recursos del bundle no se miran. El
   resultado se guarda por hash de CodeDirectory.
2. **El perfil**, `Contents/embedded.provisionprofile` del bundle cuyo
   `Contents/MacOS` contiene el ejecutable. Se lee en cada arranque. Debe ser
   un mensaje CMS cuyo contenido es una lista de propiedades.
3. **R2. La cadena de su firmante** llega solo a las raíces del fabricante,
   juzgada en la `CreationDate` del perfil.
4. **R5. Su firmante** es el firmante de perfiles del fabricante:
   - la hoja tiene la extensión `1.2.840.113635.100.4.11`;
   - su uso de clave permite firmas digitales;
   - su emisor tiene la extensión `1.2.840.113635.100.6.2.1`;
   - su sujeto es exactamente CN "Mac OS X Provisioning Profile Signing",
     O "Apple Inc.", C "US".
5. **R2.** Su `ExpirationDate` es posterior a la fecha del arranque.
6. `Platform` contiene `OSX`. `ProvisionsAllDevices` es verdadero y no hay
   `ProvisionedDevices` (Minkar no tiene identificador de dispositivo).
7. **R4 y R3.** `TeamIdentifier` contiene el equipo de la firma. El
   certificado de la firma es uno de `DeveloperCertificates`, byte a byte,
   sea cual sea su fecha. El `com.apple.developer.team-identifier` del
   perfil, si lo tiene, es el equipo.
8. **R4.** El `com.apple.application-identifier` del perfil es
   `EQUIPO.BUNDLEID` de esta app, o `EQUIPO.*`. El identificador de aplicación
   de la propia firma, si lo tiene, es `EQUIPO.BUNDLEID`.
9. **Cada entitlement restringido** que pide la firma está en `Entitlements`
   del perfil:
   - un booleano verdadero solo si el del perfil es verdadero (uno falso no
     pide nada);
   - cada cadena igual a uno de los valores del perfil, o bajo uno que acaba
     en `.*` (`EQUIPO.*` permite `EQUIPO.x`, no `EQUIPOX.x`; un `*` solo no
     permite nada).

**R1. El certificado del código** se juzga en la fecha de su sello de tiempo
cuando el sello verifica: la cadena de su autoridad en la fecha del propio
sello, con el uso extendido `id-kp-timeStamping`, que debe ser crítico. Una
firma sin sello se juzga en la fecha actual. Un sello presente que no
verifica rechaza la firma: es más estricto que la regla decidida (que pasa a
la fecha actual), y cabe dentro de ella.

## Fuentes

- R1: RFC 3161, §2.3 ("This extension MUST be critical."), §2.4.2, §1 y §4.
  Que la cadena de la autoridad se juzgue en `genTime` se infiere de §1 y §4:
  regla del mantenedor.
- R2: https://developer.apple.com/support/developer-id/ ("will evaluate the
  validity of your Developer ID provisioning profile at every app launch";
  los perfiles son "valid for 18 years from the creation date" ...
  "regardless of the expiration date of your Developer ID certificate"). Que
  la cadena del firmante se juzgue en `CreationDate` es regla del mantenedor.
- R3, R4: la nota técnica del fabricante TN3125, "Inside Code Signing:
  Provisioning Profiles" (el perfil es "a property list wrapped within a CMS
  signature"; "The entitlements in the profile act as an allowlist"; "Every
  entitlement claimed by the app must be in the profile's allowlist";
  `TEAMID.*`). Comparar el certificado byte a byte y sin fecha es regla del
  mantenedor.
- R5: el Security publicado por el fabricante (APSL 2.0, en el árbol),
  `Frameworks/Security/OSX/sec/Security/SecPolicy.c`,
  `SecPolicyCreateOSXProvisioningProfileSigning`: "Require provisioning
  profile leaf marker OID (1.2.840.113635.100.4.11)", "Require intermediate
  marker OID (1.2.840.113635.100.6.2.1)", "Require key usage that allows
  signing". Exigir el sujeto exacto es regla del mantenedor (18 dic 2026);
  el nombre es el que el mismo Security da a su firmante de perfiles,
  `OSX/libsecurity_keychain/regressions/si-20-sectrust-provisioning.c`,
  línea 37 (grupo cr/unsourced-12, Licensing.md).

## Límites conocidos

- **La revocación no se comprueba**, ni para el firmante del perfil (la
  política del fabricante pide OCSP) ni para el certificado del código.
  Minkar aún no comprueba revocaciones.
- Solo bundles: un programa que no es `BUNDLE/Contents/MacOS/NOMBRE` y pide
  un entitlement restringido se rechaza.

## Pruebas

- `profilecheck-match-test` (en la imagen): las reglas de los entitlements.
  Con `signer HOJA INTERMEDIA RAÍZ` aplica R5 a los certificados dados.
- `image/profiles.sh` (minkar-tests) comprueba, sobre las apps publicadas y
  copias suyas:
  - las tres apps se aceptan, y el kernel deja arrancar a iTerm2;
  - la regla del firmante contra certificados hechos por una autoridad de
    prueba: sin la extensión, con otro sujeto, con otro emisor, con una
    clave que no puede firmar;
  - rechazos: sin perfil, un byte cambiado, el perfil de otro equipo, un
    perfil firmado por una autoridad de prueba, un ejecutable fuera de su
    bundle, un perfil caducado (el reloj adelantado veinte años);
  - sin servicio (rechazo inmediato), launchd que lo vuelve a arrancar, y un
    segundo servicio rechazado.
