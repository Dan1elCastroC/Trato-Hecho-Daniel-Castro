# Apunte del examen transversal - Trato Hecho Mobile (grupo 12, DSY1105 005D)

## Antes de entrar a la sala (checklist, 10 min antes)
1. PC del laboratorio con: **JDK 17**, **XAMPP (MySQL)**, **Android SDK + emulador `Medium_Phone`** (o un celular con depuracion USB), Chrome/Edge.
2. En MySQL debe existir la base `tratohecho` con usuario `tratohecho` / clave `tratohecho123` (el API la crea sola con `ddl-auto`; si el usuario no existe: `CREATE USER 'tratohecho'@'localhost' IDENTIFIED BY 'tratohecho123'; GRANT ALL ON tratohecho.* TO 'tratohecho'@'localhost';`).
3. Doble clic en `demo\1_INICIAR_TODO.bat`. Enciende MySQL -> API (puerto 8080) -> emulador -> instala el APK firmado -> abre la app y el navegador. La primera vez tarda 2-4 min (Gradle). Si el PC es otro, el script busca solo el SDK, el JDK y XAMPP; si algo falta lo dice en rojo.
4. Usuario de la app: **daniel / 1234** (el API acepta usuario >= 3 caracteres y clave >= 4 sin espacios).
5. Llegar **todo el grupo** (si falta alguien no se presenta). Si se usa una IA en vivo durante la presentacion: nota 1.0.
6. Al terminar: `demo\4_DETENER_TODO.bat`.

Si el emulador no arranca en ese PC: conectar un celular con depuracion USB y ejecutar `adb install -r release\TratoHecho-release.apk` (la app llama al PC por `10.0.2.2:8080` en emulador; en celular real cambiar la URL base por la IP del PC).

---

## Punto 1 - Funciona de punta a punta, TODO desde la API (incluidos los combo box)

**Que decir:** la app no tiene datos escritos a mano. Login, listas desplegables, clientes, cotizaciones y contadores salen del microservicio Spring Boot + MySQL. Room es solo cache local; toda escritura va primero al API (remote-first) y cada pantalla se refresca al entrar (`sincronizar()`).

**Como demostrarlo (en este orden):**
1. Navegador en `http://localhost:8080/api/catalogos`: se ve el JSON con **10 conceptos, 3 monedas (CLP, USD, UF) y 5 estados** (Borrador, Enviada, Aceptada, Rechazada, Facturada). Son los mismos que aparecen en los combo box de la app.
2. App -> **Login** con daniel / 1234 (llama a `POST /api/auth/login`; probar clave `abc` para mostrar el 401 / mensaje de error).
3. **Clientes**: crear uno. Refrescar `http://localhost:8080/api/clientes` en el navegador: aparece el registro nuevo (viene de MySQL).
4. **Nueva cotizacion**: abrir el combo de *concepto* (10 opciones del API), elegir moneda (chips CLP/USD/UF del API), agregar items, guardar. Mostrar `http://localhost:8080/api/cotizaciones`.
5. **Cotizaciones**: cambiar estado con los botones (los 5 estados vienen del API) y borrar una; refrescar el navegador para ver el cambio.
6. Prueba de que es el API y no la cache: apagar el API (`4_DETENER_TODO.bat` o cerrar la ventana de bootRun) y mostrar que la app ya no puede crear/modificar. Volver a encender con `1_INICIAR_TODO.bat`.
7. (Opcional) Dolar y UF del inicio vienen de `mindicador.cl` (API externa).

**Endpoints del microservicio:**
| Metodo | Ruta | Uso |
|---|---|---|
| GET/POST | `/api/clientes` | listar / crear |
| GET/PUT/DELETE | `/api/clientes/{id}` | ver / editar / borrar |
| GET/POST | `/api/cotizaciones` (`?clienteId=`) | listar / crear |
| GET/PUT/DELETE | `/api/cotizaciones/{id}` | ver / editar / borrar |
| GET | `/api/catalogos` | conceptos, monedas, estados (combo box) |
| POST | `/api/auth/login` | validacion de usuario |

**Capas (por si preguntan):** pantalla Compose -> `AppViewModel` (StateFlow) -> `TratoHechoRepository` -> `TratoHechoApi` (Retrofit) + Room (cache) -> Spring Boot (Controller -> Service -> JPA) -> MySQL.

---

## Punto 2 - Las pruebas unitarias corren

**Que decir:** hay 40 pruebas en la app (Kotest + MockK) y 8 en el microservicio (MockMvc + H2). Cobertura: app 83 %, microservicio 98 %. Si el profe pide "5 pruebas", se muestran las 5 clases de prueba: `CalculadoraCotizacionTest`, `ValidadorCamposTest`, `TratoHechoRepositoryTest`, `AppViewModelTest` (app) y `ApiCrudTest` (microservicio).

**Como demostrarlo:** doble clic en `demo\2_CORRER_PRUEBAS.bat`. Imprime cuantas pruebas tiene cada clase y un resumen final con 0 fallos (tarda 1-3 min). Alternativa manual:
- App: `gradlew.bat :app:testDebugUnitTest`
- API: `cd backend\tratohecho-api` y `gradlew.bat test`
- Reportes HTML: `app\build\reports\tests\testDebugUnitTest\index.html`

**Que prueba cada una:**
- `CalculadoraCotizacionTest`: total con IVA 19 %, descuento aplicado antes del impuesto, y total = subtotal sin descuento ni impuesto.
- `ValidadorCamposTest`: nombre (vacio, corto, con numeros) y telefono (letras, largo).
- `TratoHechoRepositoryTest`: el repositorio llama al API, guarda en Room y reacciona a errores de red (MockK).
- `AppViewModelTest`: estados de la UI, login, catalogos y sincronizacion.
- `ApiCrudTest`: CRUD completo de clientes y cotizaciones, catalogos y login (200/401) contra H2.

---

## Punto 3 - Mostrar el APK firmado

**Que decir:** el APK de release esta firmado con un keystore propio (CN=Daniel Castro, OU=DSY1105, Duoc UC), esquema v2, con la configuracion en `signingConfigs` de `app/build.gradle.kts`.

**Como demostrarlo:**
1. Explorador: `release\TratoHecho-release.apk` (11.9 MB).
2. Doble clic en `demo\3_VER_APK_FIRMADO.bat`: ejecuta `apksigner verify --print-certs` y muestra `Verifies`, el certificado y su SHA-256.
3. Mostrar `keystore\tratohecho.jks` y el bloque `signingConfigs { release { ... } }` en `app/build.gradle.kts`.
4. Instalarlo en vivo: `1_INICIAR_TODO.bat` hace `adb install -r` y abre la app.
5. Para regenerarlo: `gradlew.bat :app:assembleRelease`.

---

## Preguntas probables del grupo y respuestas cortas
- **Por que Room si todo viene del API?** Cache para ver datos sin conexion y respuesta rapida; la fuente de verdad es MySQL.
- **Que es remote-first?** Se escribe primero en el API; si responde OK se guarda en Room; si falla se muestra el error y no se guarda.
- **Por que MVVM?** Separa UI de logica; el ViewModel sobrevive a rotaciones y expone StateFlow.
- **Donde se calcula el IVA?** `CalculadoraCotizacion` (probado en test).
- **Como llega el emulador al API?** `10.0.2.2` es el localhost del PC.
- **Que hace el login?** `POST /api/auth/login` valida y responde 200 o 401 (no hay JWT: es validacion basica).
- **Hay mas material?** `docs\GUIA-DEFENSA.md` (guia y banco de preguntas), `presentacion\` (PDF y video de 90 s).

## Si algo falla en vivo
| Sintoma | Solucion rapida |
|---|---|
| La API no arranca | MySQL apagado -> iniciar en XAMPP; puerto 8080 ocupado -> `4_DETENER_TODO.bat` y reintentar |
| App dice error de conexion | API apagado o emulador sin red; revisar `http://localhost:8080/api/catalogos` |
| Instalacion rechazada (firma distinta) | El script desinstala y reinstala solo; o `adb uninstall com.example.tratohecho` |
| Emulador lento | Esperar 1 min tras el arranque; si no, usar celular por USB |
| Gradle se queda sin internet | Usar el modo sin conexion (`--offline`) con la cache ya descargada |
| Ultimo recurso | Mostrar el video `presentacion\video\TratoHecho_Daniel_Castro.mp4` y el PDF, y explicar el codigo |
