# Protocolo de ejecución de CP01–CP18 en un teléfono Android

Este protocolo ejecuta en un teléfono físico los casos de prueba de la Tabla IX y guarda evidencia verificable de cada uno en `evidencia/cp_telefono/CPxx/`. Lo automatiza [`scripts/ejecutar_cp.ps1`](../scripts/ejecutar_cp.ps1): el script prepara el teléfono, toma capturas, graba video, guarda logcat y `dumpsys`, y se detiene cada vez que hace falta tocar la pantalla.

CP04 no se repite. Su evidencia completa, obtenida en un Samsung SM-A166M con Android 15, está en [`evidencia/cp04_4_samsung_pasa/`](../evidencia/cp04_4_samsung_pasa/INFORME_CP04_SAMSUNG.md). Si los demás CP se ejecutan en otro teléfono, la tesis debe nombrar los dos dispositivos; `generar_resumen.py` lo hace automáticamente.

## Reglas de la evidencia

1. Un CP se califica «Cumple» solo con evidencia generada en el teléfono: captura, video, logcat o `dumpsys`. Si algo falla, se registra «No cumple» con su causa.
2. Programar un aviso no es recibirlo. CP07, CP11 y CP15 se demuestran con la captura del panel de notificaciones **y** con `dumpsys notification --noredact`, que muestra el aviso publicado por el paquete. El evento del sistema `notification_enqueue` (`logcat -b events`) da la hora exacta de publicación.
3. La evidencia no se edita ni se borra. Si un CP se repite, el script aparta la carpeta anterior como `CPxx_anterior_<fecha>`.
4. `verificacion_preliminar.txt` es una comprobación automática de apoyo. La calificación final se decide revisando la evidencia contra el resultado esperado de la Tabla IX.

## Condiciones de la prueba

| Condición | Valor |
|---|---|
| Teléfono | Cualquier Android **13 o superior** (el permiso de notificaciones de CP18 existe desde Android 13). El script muestra modelo y versión al conectar y advierte si la versión es menor. Modelo, versión y compilación quedan en cada `dispositivo.txt`. |
| Aplicación | Variante de prueba `com.example.campo_cnn.prueba` («Campo CNN PRUEBA»), compilación debug con `--dart-define=MODO_PRUEBA=true`. Se instala aparte: no toca la app normal `com.example.campo_cnn` ni la de CP04. |
| Plazos | **Acelerados**: 1 día de la regla = 1 minuto. Arroz 72 h → 3 min, caña 7 d → 7 min, inactividad 7 d → 7 min. Las reglas del agente no cambian; sin el flag los plazos son 72 h, 7 d y 7 d (prueba automatizada en `test/modo_prueba_test.dart`). Toda pantalla muestra la franja roja «MODO PRUEBA» y los avisos llevan el título «Campo CNN · MODO PRUEBA». |
| Alarmas | Inexactas (`inexactAllowWhileIdle`), igual que en producción. Android puede publicar el aviso algunos minutos después del plazo; el script mide y registra ese retraso. |
| Pantalla | Siempre encendida mientras carga por USB (`svc power stayon usb`), para que Doze no difiera las alarmas durante esperas de minutos. Se restaura al final. |
| Sin conexión (CP03) | Modo avión activado por adb durante las primeras consultas. Si el teléfono no acepta el comando, el script pide activarlo a mano y comprueba `airplane_mode_on=1`. La compilación debug incluye el permiso `INTERNET` (Flutter lo usa para depurar; la release no lo tiene); la evidencia de CP03 es el modo avión activo (`airplane_mode_on=1`). |
| Fotografías | Cinco fotografías de validación de CP04, verificadas por SHA-256 ([`scripts/cp_telefono/fotos_prueba.csv`](../scripts/cp_telefono/fotos_prueba.csv)). |
| Registro | Cada evento del agente escribe una línea en logcat con la etiqueta `CAMPO_CNN_CP` (fecha UTC y local, CP, evento, caso, estado y datos). En modo prueba se copia en `Android/data/com.example.campo_cnn.prueba/files/evidencia_cp.log`. |

### Eventos `CAMPO_CNN_CP`

| Evento | CP | Qué registra |
|---|---|---|
| `imagen_incorporada`, `seleccion_cancelada` | CP02 | Origen (cámara o galería) y archivo elegido |
| `modelo_ejecutado` | CP01, CP03 | Cultivo elegido, modelo `.tflite`, SHA-256, puntuación, umbral, ejecución local |
| `consulta_guardada` | CP03 y CP05/06/09/10 | Consulta en SQLite, clase, revisión atendida |
| `caso_abierto`, `revision_creada`, `revision_atendida`, `caso_cerrado` | CP05, CP08, CP09, CP10 | Caso, revisión, vencimiento, regla y plazo aplicado |
| `aviso_programado`, `aviso_cancelado`, `aviso_vencido`, `aviso_no_programado` | CP07, CP08, CP10–CP15, CP18 | Aviso, número Android, tipo, vencimiento, texto, destino, motivos |
| `reconciliacion` | CP08, CP12–CP14 | Revisiones pendientes, inactividad programada, avisos visibles en la bandeja |
| `actividad_registrada` | CP13 | Apertura o reanudación y nueva fecha de inactividad |
| `aviso_abierto` | CP13, CP15 | Destino al tocar el aviso |
| `inicio_app` | CP16 | Conteos recuperados de SQLite al abrir |
| `error_archivo` | CP17 | Archivo ilegible, consultas antes y después |
| `permiso_notificaciones`, `permiso_camara_denegado` | CP18 | Permiso concedido o denegado |

La app no puede observar por sí misma que Android mostró un aviso. La publicación la acreditan `dumpsys notification` y `notification_enqueue`, que genera el sistema.

## Preparación (una vez)

1. En la PC con Windows: Flutter 3.44.6, Android SDK con Platform-Tools y Build-Tools (el script los busca en `ANDROID_HOME`, `ANDROID_SDK_ROOT` o `%LOCALAPPDATA%\Android\Sdk`) y Python 3 (`py -3`). Clonar o actualizar el repositorio (`git pull`), ejecutar `flutter pub get` dentro de `campo_cnn_app` y no dejar cambios pendientes en `campo_cnn_app/lib`. Si PowerShell bloquea el script, ejecutar antes `Set-ExecutionPolicy -Scope Process Bypass`.
2. Las cinco fotografías de validación están versionadas en `evidencia/cp_telefono/fotos_prueba/` con estos nombres. `-Preparar` verifica su SHA-256 antes de copiarlas al teléfono:

   | Nombre | Fotografía de validación | Resultado esperado (CP04 en Samsung) | Uso |
   |---|---|---|---|
   | `arroz_positiva_1.jpg` | `arroz/val/piricularia/val_arroz_piricularia_0133.jpg` | Piricularia, 0,99957 | CP01, CP03, CP05, CP07, CP08, CP11 |
   | `arroz_positiva_2.jpg` | `arroz/val/piricularia/val_arroz_piricularia_0129.jpg` | Piricularia, 0,99951 | CP09 |
   | `arroz_sana.jpg` | `arroz/val/sano/val_arroz_sano_0011.jpg` | Sano, 0,00143 | CP10, CP14 |
   | `cana_positiva.jpg` | `cana/val/roya/test_cana_roya_0019.jpg` | Roya, 1,0 | CP15 |
   | `cana_sana.jpg` | `cana/val/sano/train_cana_sano_0559.JPG` | Sano, 5,3 × 10⁻⁸ | CP01, CP06 |

   La puntuación que muestra la app debe coincidir con la de CP04, con la misma categoría. En otro teléfono puede variar en los últimos decimales (CP04 midió diferencias del orden de 10⁻⁷). Sirve además de control cruzado de CP01.
3. Teléfono conectado por USB con depuración activada y autorizada (`adb devices` muestra `device`). Batería por encima del 50 %.
4. Desde la raíz del repositorio:

   ```powershell
   .\scripts\ejecutar_cp.ps1 -Preparar
   ```

   El script compila la variante de prueba y comprueba con `aapt` que el APK es `com.example.campo_cnn.prueba` antes de instalarlo con `adb install -r`. Después verifica el SHA-256 de las fotos y las copia a `/sdcard/Pictures/CampoCNN/`, copia los dos archivos de CP17 a `/sdcard/Pictures/CampoCNN_CP17/` y deja la pantalla encendida. Ofrece borrar los datos **solo** de la app de prueba; conviene aceptar para empezar sin consultas previas, porque CP12 exige cero revisiones pendientes.

## Sesión completa

```powershell
.\scripts\ejecutar_cp.ps1 -Sesion
```

Duración aproximada: 50 a 70 minutos. El orden encadena el mismo caso de arroz desde CP05 hasta CP14, para que cada espera sirva a varios CP:

```
CP03 (modo avión) ─┬─ CP06 caña sana ─ CP05 arroz positiva ─┐
                   └────────── CP01 ambos modelos ──────────┘
CP08 sin aviso anticipado → CP07 aviso a los 3 min → CP11 inactividad a los 7 min
→ CP13 tocar el aviso sin atender → CP09 revisión positiva → CP10 revisión sana
→ CP14 + CP12 espera de 10 min sin pendientes → CP15 caña: un solo aviso combinado
→ CP02 cámara → CP16 cierre y reapertura → CP17 archivo dañado → CP18 permisos denegados
```

**Durante las esperas, no abras la app ni bajes el panel con la app en pantalla.** Bajar el panel con la app visible le quita el foco, y Flutter lo registra como reanudación (actividad), lo que reprograma la inactividad. Por eso el script envía la app a segundo plano (botón Inicio) antes de cada espera y abre el panel por adb.

Para repetir un caso suelto: `.\scripts\ejecutar_cp.ps1 -Cp CP17` (también funciona con CP16 y CP18). CP07, CP08, CP11 y CP13 dependen del caso creado en CP05 y se ejecutan dentro de `-Sesion`.

## Paso a paso y criterio de cada CP

Cada carpeta `CPxx/` contiene `dispositivo.txt` (modelo, Android, fecha y hora, commit), `logcat_CAMPO_CNN_CP.txt`, `logcat_eventos_notificacion.txt`, `dumpsys_notification_*.txt`, `dumpsys_alarm_*_app.txt`, las capturas `CPxx_paso_NN_*.png`, el video `CPxx_recorrido.mp4` cuando es un recorrido, y `verificacion_preliminar.txt`.

| CP | Acción en el teléfono | Cumple si |
|---|---|---|
| CP03 | El script activa el modo avión y captura los ajustes rápidos. Las consultas de CP06 y CP05 se hacen sin conexión. | `airplane_mode_on=1` antes y después; las dos consultas tienen `modelo_ejecutado` con `ejecucion=local_tflite_cpu` y `consulta_guardada` en SQLite, y aparecen en Consultas. |
| CP06 | Inicio → Caña → Abrir diagnóstico → Galería → `cana_sana.jpg` → Ver consultas. | Resultado «Sano», consulta en el historial, `consulta_guardada` con `cp=CP03,CP06` y ningún `caso_abierto` ni `revision_creada`. |
| CP05 | Inicio → Arroz → Galería → `arroz_positiva_1.jpg` → Ver consultas → abrir la revisión. | Resultado «Piricularia»; `caso_abierto` y `revision_creada` con `regla=72 h`, `plazo_aplicado=3 min`; revisión pendiente visible con su fecha. |
| CP01 | Se evidencia con CP06 y CP05. | `modelo_ejecutado` con `cultivo_elegido=cana`/`modelo=assets/cana.tflite` y `cultivo_elegido=arroz`/`modelo=assets/arroz.tflite`, con el SHA-256 de cada modelo; puntuaciones iguales a las de CP04. |
| CP08 | Justo después de CP05, en Consultas se ve la cuenta regresiva; el script guarda `dumpsys`. | Ningún aviso del paquete en `dumpsys notification` antes del plazo; alarma presente en `dumpsys alarm`; la primera publicación (CP07) no es anterior al plazo. |
| CP07 | App en segundo plano. El script espera el aviso de revisión (3 min más el retraso de Android), abre el panel y captura. | Panel con «Campo CNN · MODO PRUEBA — Tienes una revisión pendiente.»; `dumpsys` con el aviso del paquete; `notification_enqueue` en el plazo o después. Se informa el retraso. |
| CP11 | Sin abrir la app, el script espera el aviso de inactividad (7 min desde la consulta). | Segundo aviso «Tienes revisiones pendientes en Campo CNN.» en el panel y en `dumpsys`, publicado en su plazo o después. |
| CP13 | Tocar el aviso de revisión del panel, sin atender. Ir a Consultas. | `aviso_abierto` y `actividad_registrada` con `revisiones_pendientes=1` y nueva `inactividad_reiniciada_hasta`; aviso de inactividad reprogramado; la revisión sigue pendiente (vencida) y no hay `revision_atendida`. |
| CP09 | En el seguimiento: Atender revisión → Galería → `arroz_positiva_2.jpg` → abrir el seguimiento. | Revisión anterior «atendida» y una nueva pendiente a 3 min en el mismo caso (`revision_atendida` y `revision_creada` con `cp=CP09,CP08`). **Pasar enseguida a CP10**: la nueva revisión vence en 3 minutos. |
| CP10 | Atender la nueva revisión → Galería → `arroz_sana.jpg` → abrir el seguimiento. | Resultado «Sano», «Seguimiento cerrado», historial con las tres consultas y las revisiones atendidas; `caso_cerrado`. |
| CP14 | Consultas → Avisos registrados. | Avisos «cancelados»; `aviso_cancelado` con `tipo=inactividad`; sin alarmas del paquete en `dumpsys alarm`; durante la espera de CP12 no se publica el aviso cancelado. |
| CP12 | App en segundo plano 10 minutos (7 min de inactividad acelerada y margen), sin revisiones pendientes. | `reconciliacion` con `revisiones_pendientes=0` e `inactividad_programada_para=no_corresponde`; ningún `notification_enqueue` del paquete durante la espera; panel sin aviso nuevo. |
| CP15 | Inicio → Caña → Galería → `cana_positiva.jpg` → Consultas. App en segundo plano; el script espera, captura el panel y luego se toca el aviso. | Un solo `aviso_programado`, de `tipo=grupo`, con motivos revisión e inactividad; exactamente un `notification_enqueue` del paquete; al tocarlo abre el seguimiento pendiente (`aviso_abierto` con `destino=caso:`). |
| CP02 | Diagnóstico → Cámara → foto de una hoja → aceptar. La galería ya se usó en CP06/CP05. | `imagen_incorporada` con `origen=galeria` y con `origen=camara`, cada una seguida de `modelo_ejecutado`; capturas de ambos resultados. |
| CP16 | El script captura Consultas y extrae SQLite (`run-as`), ejecuta `am force-stop`, reabre y repite. | Mismos conteos de consultas, casos y revisiones por estado antes y después; 0 duplicados; `inicio_app` con los conteos; capturas iguales. |
| CP17 | Diagnóstico → Galería → `CampoCNN_CP17/cp17_jpeg_truncado.jpg` y luego `cp17_no_es_imagen.jpg` (si el álbum no los muestra, usar Explorar/Archivos). | Mensaje «No se pudo leer la fotografía… No se guardó ningún diagnóstico.»; `error_archivo` con `consultas_antes` igual a `consultas_despues`; ningún `consulta_guardada`. |
| CP18 | El script revoca `POST_NOTIFICATIONS` y abre la app → «No permitir» → Consultas. Después revoca `CAMERA` → Diagnóstico → Cámara → «No permitir». Al final restaura ambos permisos. | Mensaje «Los avisos están desactivados en Ajustes de Android.» y avisos «Permiso de notificaciones denegado» (`aviso_no_programado`, ningún `aviso_programado`). Cámara: «Se denegó el permiso de cámara… No se registró ninguna consulta.» (`permiso_camara_denegado`). |

### Comandos equivalentes (si se hace a mano)

```powershell
$p = 'com.example.campo_cnn.prueba'
adb logcat -b all -c
adb logcat -v threadtime -s CAMPO_CNN_CP > logcat_CAMPO_CNN_CP.txt
adb logcat -b events -v threadtime notification_enqueue:I notification_cancel:I notification_clicked:I '*:S'
adb shell getprop ro.product.model; adb shell getprop ro.build.version.release; adb shell date
adb shell screencap -p /sdcard/c.png; adb pull /sdcard/c.png CPxx_paso_01.png
adb shell screenrecord --time-limit 180 /sdcard/CPxx.mp4
adb shell cmd connectivity airplane-mode enable          # CP03
adb shell cmd statusbar expand-notifications            # CP07, CP11, CP15
adb shell dumpsys notification --noredact > dumpsys_notification.txt
adb shell dumpsys alarm | Select-String $p -Context 1,4  # CP08, CP14
adb shell am force-stop $p                              # CP16
adb shell "run-as $p cat databases/campo_cnn.sqlite > /sdcard/db"; adb pull /sdcard/db
adb shell pm revoke $p android.permission.POST_NOTIFICATIONS   # CP18
adb shell pm revoke $p android.permission.CAMERA
```

## Prueba de integración (opcional, al final)

```powershell
.\scripts\ejecutar_cp.ps1 -Integracion
```

Ejecuta `integration_test/agente_cp_test.dart` en el teléfono con SQLite real del dispositivo, en una base temporal propia, y un programador de avisos falso. Cubre CP05, CP06, CP09, CP10, CP13, CP16 y CP17 y deja la salida en `evidencia/cp_telefono/integracion/`. Complementa la evidencia visual; no la reemplaza. Va al final porque `flutter test` reinstala la variante de prueba. El script le pasa `--no-uninstall`: sin esa opción, al terminar, `flutter test` desinstala la app normal `com.example.campo_cnn` y borra sus datos (ver [hallazgos.md](hallazgos.md)). No ejecutes `flutter test integration_test/...` a mano en el teléfono sin `--no-uninstall`.

## Al terminar

```powershell
.\scripts\ejecutar_cp.ps1 -Restaurar
```

Desactiva el modo avión, devuelve la pantalla a su comportamiento normal y concede de nuevo los permisos de la app de prueba.

Después:

1. Revisar cada carpeta `CPxx/` contra la columna «Cumple si» y anotar el veredicto en `evidencia/cp_telefono/veredictos.csv`:

   ```csv
   cp,resultado,observacion
   CP04,Cumple,Evidencia previa: 629/629 en Samsung
   CP07,Cumple,Publicado 74 s después del plazo acelerado
   ```

   `resultado` es `Cumple`, `No cumple` o `No ejecutado`. Un CP sin fila queda «Pendiente de revisión».
2. Generar el resumen:

   ```powershell
   py -3 -I scripts\cp_telefono\generar_resumen.py
   ```

   Escribe `evidencia/cp_telefono/RESUMEN_CP.md` con la tabla de los 18 CP, las rutas de la evidencia, la condición de la prueba (teléfono, Android, fechas, commit, SHA del APK, plazos acelerados), el cumplimiento funcional (ecuación 11: cumplidos / ejecutados × 100), el retraso observado de los avisos y el párrafo para Resultados. También escribe `tabla_trazabilidad.md` para [`trazabilidad_cp.md`](trazabilidad_cp.md). El generador rechaza un «Cumple» sin carpeta de evidencia y no calcula el porcentaje mientras queden CP pendientes.
3. Elegir las figuras de [figuras_cp_telefono.md](figuras_cp_telefono.md).

## Ensayo en emulador (sin el teléfono)

Sirve para encontrar fallos de la app o del script antes de la sesión real. **No produce evidencia de la tesis.** Con `-Ensayo`, todo se guarda en `evidencia/ensayo_emulador/` (fuera de git) y cada `dispositivo.txt` lleva la marca `ENSAYO=si`. No se escribe nada en `evidencia/cp_telefono/`, y `generar_resumen.py` no lee esa carpeta. Además, `-Preparar` borra sin preguntar los datos de la app de prueba en el emulador.

```powershell
adb devices                                   # p. ej. emulator-5554 (LDPlayer)
.\scripts\ejecutar_cp.ps1 -Ensayo -Serial emulator-5554 -Preparar
.\scripts\ejecutar_cp.ps1 -Ensayo -Serial emulator-5554 -Sesion
.\scripts\ejecutar_cp.ps1 -Ensayo -Serial emulator-5554 -Integracion
.\scripts\ejecutar_cp.ps1 -Ensayo -Serial emulator-5554 -Restaurar
```

El emulador no reproduce la gestión de batería ni el retraso de las alarmas de un teléfono real, y su cámara es virtual.

## Si algo falla

- **No llega un aviso en el margen de 15 minutos:** el script registra `[REVISAR]` y continúa. Antes de concluir, revisar en Ajustes → Aplicaciones → Campo CNN PRUEBA → Batería que no esté en «Restringida», y `dumpsys alarm`. Si la causa es del agente, el CP es «No cumple»; si es del sistema, se documenta la causa y se puede repetir. En Xiaomi, Huawei, Oppo o Vivo, antes de la sesión hay que permitir el **inicio automático** de «Campo CNN PRUEBA» y poner su batería en «Sin restricciones»: esas capas de fabricante detienen las alarmas de las apps en segundo plano.
- **El selector no muestra los archivos de CP17:** usar Explorar/Archivos en el selector de Android, o volver a ejecutar `-Preparar`, que pide a Android indexar las imágenes.
- **Se interrumpió la sesión:** los CP terminados ya tienen su carpeta. Para los encadenados (CP07–CP14), repetir la sesión desde el principio con `-Preparar` (aceptando borrar los datos de la app de prueba) y `-Sesion`. La evidencia anterior se conserva con sufijo `_anterior_`.
