# Guía para validar CP01–CP18 en tu celular

Vas a comprobar en un celular Android real que la app cumple los 18 casos de prueba de la Tabla IX de la tesis. Para cada CP, esta guía dice **qué valida**, **qué haces tú** y **qué debes ver** para que cumpla.

Un script de la PC (`scripts/ejecutar_cp.ps1`) te acompaña. Instala la app, te dice qué tocar, toma las capturas y guarda los registros que sirven de evidencia. Tú tocas el celular y presionas **Enter en la PC** al terminar cada acción.

- Tiempo total: alrededor de 1 h 30 (preparación 20 min y sesión 50–70 min).
- Se usa la app **«Campo CNN PRUEBA»**. Es la misma app con los plazos acelerados: **1 día = 1 minuto**. El aviso de arroz (72 h) llega a los **3 min**, y los de caña (7 días) e inactividad (7 días) a los **7 min**. Las reglas del agente no cambian; solo la unidad de tiempo.
- Detalle técnico: [protocolo_cp_telefono.md](protocolo_cp_telefono.md).

---

## Parte 1. Preparación

### 1.1 Lo que necesitas

**PC con Windows:** Flutter 3.44.6, Android Studio (para el SDK de Android), Python 3 y Git.

**Celular:**

- Android **13 o superior** (Ajustes → Acerca del teléfono).
- Batería por encima del 50 % y un cable USB **de datos**.
- **Depuración USB:** Ajustes → Acerca del teléfono → tocar 7 veces «Número de compilación». Luego, en Opciones de desarrollador, activar **Depuración USB**.
- Xiaomi/Redmi/POCO: activar también **Instalar vía USB** y **Depuración USB (ajustes de seguridad)**.
- Xiaomi, Huawei, Oppo, Vivo o Realme: después de instalar la app, en Ajustes → Aplicaciones → «Campo CNN PRUEBA» permitir **Inicio automático** y poner la batería en **Sin restricciones**. Si no, el celular bloquea los avisos y fallan CP07, CP11 y CP15.

### 1.2 Descargar e instalar

```powershell
git clone https://github.com/fustamantelennart-lgtm/tesis
cd tesis\campo_cnn_app
flutter pub get
cd ..
```

Conecta el celular por USB y acepta «¿Permitir depuración USB?» (marca «Permitir siempre»). Después:

```powershell
adb devices                                  # tu celular debe aparecer como "device"
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\ejecutar_cp.ps1 -Preparar          # cuando pregunte si borra datos de prueba: s
```

Tarda unos 15 minutos, porque compila la app. Instala «Campo CNN PRUEBA» y copia al celular las fotos de prueba:

| Foto (carpeta *CampoCNN* de la galería) | Resultado esperado | Puntuación esperada |
|---|---|---|
| `cana_sana.jpg` | Sano | ≈ 0,000000053 |
| `arroz_positiva_1.jpg` | Piricularia | ≈ 0,99957 |
| `arroz_positiva_2.jpg` | Piricularia | ≈ 0,99951 |
| `arroz_sana.jpg` | Sano | ≈ 0,00143 |
| `cana_positiva.jpg` | Roya | ≈ 1,0 |

También copia dos archivos dañados a la carpeta *CampoCNN_CP17*, para CP17.

### 1.3 Iniciar la sesión

```powershell
.\scripts\ejecutar_cp.ps1 -Sesion
```

El script te pide los CP en un orden fijo, no del 1 al 18, porque varios usan el mismo caso y las mismas esperas. Cada CP de la Parte 2 indica en qué **paso de la sesión** ocurre.

Reglas durante la sesión:

1. Haz solo lo que pide el script y presiona **Enter** en la PC al terminar.
2. **En las esperas, no toques el celular.** No abras la app ni bajes el panel de notificaciones: el script lo hace por ti. Si abres la app durante una espera, reinicias el plazo de inactividad y CP11, CP12 y CP15 salen mal.
3. Cuando la app pida permisos, toca **Permitir**. Solo en CP18 se elige «No permitir», y el script te lo indica.
4. Si algo no se ve como dice esta guía, **no lo arregles a mano**: anota el número de CP y lo que viste, y sigue.

---

## Parte 2. Los 18 casos de prueba

### CP01 · La app usa el modelo del cultivo elegido

- **Valida (RF01, RF03):** al elegir un cultivo y analizar una foto, la app ejecuta el modelo de **ese** cultivo (arroz o caña).
- **Paso de la sesión:** 2 y 3 (junto con CP06 y CP05).
- **Qué haces:**
  1. En Inicio elige **Caña** → «Abrir diagnóstico» → «Galería» → `cana_sana.jpg`.
  2. Luego Inicio → **Arroz** → «Abrir diagnóstico» → «Galería» → `arroz_positiva_1.jpg`.
- **Cumple si ves:**
  - En caña, «Sano» y una «Puntuación del modelo» de alrededor de 0,000000053.
  - En arroz, «Piricularia» y una puntuación de alrededor de 0,99957.
  - Cada resultado corresponde al cultivo elegido.
  - En el registro, `modelo_ejecutado` muestra `assets/cana.tflite` para caña y `assets/arroz.tflite` para arroz.

### CP02 · Incorporar una foto con la cámara o desde la galería

- **Valida (RF02):** la app acepta una foto **tomada con la cámara** o **elegida de la galería** y la analiza.
- **Paso de la sesión:** galería en los pasos 2 y 3; cámara en el paso 13.
- **Qué haces:** en el paso 13, «Diagnóstico» → **«Cámara»** → toma la foto de cualquier hoja → acepta.
- **Cumple si ves:** la foto tomada se analiza y aparece un resultado («Sano» o la enfermedad, con su puntuación). Las fotos de galería de los pasos 2 y 3 también dieron resultado.

### CP03 · Diagnóstico sin internet

- **Valida (RF03, RF04):** la app clasifica y guarda la consulta **sin conexión**; todo ocurre dentro del celular.
- **Paso de la sesión:** 1 a 3 (el script activa el modo avión antes de CP06 y CP05 y lo quita después).
- **Qué haces:** nada especial. Si el script no puede activar el modo avión, te pedirá hacerlo a mano desde el panel rápido.
- **Cumple si ves:**
  - El ícono del avión está activo mientras analizas las fotos de CP06 y CP05.
  - Igual aparecen los resultados.
  - Las dos consultas quedan en «Ver consultas y seguimientos».

### CP04 · Concordancia con el modelo de referencia

- **No se hace.** Ya se cumplió en un Samsung SM-A166M: 629 de 629 imágenes dieron la misma categoría que Colab.

### CP05 · Un resultado positivo crea una revisión pendiente

- **Valida (RF04, RF05):** al salir enfermo, la app guarda la consulta, abre un seguimiento y programa una revisión.
- **Paso de la sesión:** 3.
- **Qué haces:**
  1. Inicio → **Arroz** → «Abrir diagnóstico» → «Galería» → `arroz_positiva_1.jpg`.
  2. Toca «Ver consultas y seguimientos» y luego **la revisión pendiente**.
- **Cumple si ves:**
  - Resultado «Piricularia».
  - En Consultas, una **revisión pendiente** con fecha de vencimiento y el plazo «72 h (modo prueba: 3 min)».
  - Un seguimiento **activo**.

### CP06 · Un resultado sano no crea revisión

- **Valida (RF04, RF05):** si la primera consulta sale sana, se guarda en el historial **sin** crear revisión ni seguimiento.
- **Paso de la sesión:** 2.
- **Qué haces:**
  1. Inicio → **Caña** → «Abrir diagnóstico» → «Galería» → `cana_sana.jpg`.
  2. Toca «Ver consultas y seguimientos».
- **Cumple si ves:** resultado «Sano». La consulta aparece en «Historial de consultas» y **no** hay revisiones pendientes por ella.

### CP07 · Llega el aviso cuando vence la revisión

- **Valida (RF06):** al cumplirse el plazo (72 h en arroz, 3 min en prueba), Android muestra la notificación de revisión.
- **Paso de la sesión:** 5 (después de CP05).
- **Qué haces:** **nada, no toques el celular.** El script deja la app en segundo plano, espera y abre el panel de notificaciones él mismo.
- **Cumple si ves:**
  - En el panel, la notificación «Campo CNN · MODO PRUEBA — Tienes una revisión pendiente.», a los 3 minutos o algo después (Android puede retrasarla unos minutos).
  - El script lo confirma con `dumpsys notification`.

### CP08 · No hay aviso antes del plazo

- **Valida (RF06):** mientras el plazo no vence, la revisión sigue pendiente y **no** llega ningún aviso anticipado.
- **Paso de la sesión:** 4 (justo después de CP05, antes de los 3 min).
- **Qué haces:** ve a «Consultas»: debe verse el aviso programado con su **cuenta regresiva**.
- **Cumple si ves:** la cuenta regresiva corre y **no** hay ninguna notificación de la app en el panel antes de que llegue a cero. El aviso de CP07 llega en el plazo o después, nunca antes.

### CP09 · Atender una revisión con otra foto positiva

- **Valida (RF07, RF08):** al atender una revisión y salir otra vez enfermo, la revisión anterior queda atendida y se programa la siguiente.
- **Paso de la sesión:** 8.
- **Qué haces:**
  1. Consultas → abre el seguimiento de arroz.
  2. Toca **«Atender revisión»** → «Galería» → `arroz_positiva_2.jpg`.
  3. Vuelve a «Ver consultas y seguimientos» y abre el mismo seguimiento.
- **Cumple si ves:**
  - Resultado «Piricularia».
  - En el seguimiento, la revisión anterior «atendida» y **una nueva revisión pendiente** a 3 min, en el **mismo** caso.
- **Ojo:** pasa **enseguida** a CP10, porque esa nueva revisión vence en 3 minutos.

### CP10 · Atender una revisión con una foto sana cierra el seguimiento

- **Valida (RF07, RF08):** si la revisión sale sana, el seguimiento se cierra y el historial se conserva.
- **Paso de la sesión:** 9.
- **Qué haces:**
  1. En el mismo seguimiento, **«Atender revisión»** → «Galería» → `arroz_sana.jpg`.
  2. Vuelve a abrir el seguimiento.
- **Cumple si ves:**
  - Resultado «Sano».
  - El seguimiento dice **«Seguimiento cerrado»**.
  - El historial sigue mostrando las tres consultas del caso (positiva, positiva y sana).

### CP11 · Aviso de inactividad cuando hay revisiones pendientes

- **Valida (RF09):** si pasan 7 días sin abrir la app (7 min en prueba) y hay revisiones pendientes, llega un aviso de inactividad.
- **Paso de la sesión:** 6 (sigue la espera de CP07).
- **Qué haces:** **nada, no abras la app.**
- **Cumple si ves:** en el panel, una segunda notificación «Tienes revisiones pendientes en Campo CNN.», unos 7 minutos después de la consulta de arroz.

### CP12 · Sin revisiones pendientes no hay aviso de inactividad

- **Valida (RF09):** si no hay nada pendiente, la app **no** molesta con avisos de inactividad.
- **Paso de la sesión:** 11 (después de cerrar todo en CP10 y CP14).
- **Qué haces:** **nada durante 10 minutos.** El script deja la app en segundo plano y espera.
- **Cumple si ves:** al terminar la espera, el panel **no** tiene ningún aviso nuevo de la app.

### CP13 · Abrir la app sin atender reinicia la inactividad

- **Valida (RF07, RF09):** abrir la app (por ejemplo, desde el aviso) cuenta como actividad y reinicia el plazo de inactividad, pero **no** da por atendida la revisión.
- **Paso de la sesión:** 7.
- **Qué haces:**
  1. En el panel, **toca el aviso** «Tienes una revisión pendiente.».
  2. **No** atiendas la revisión: solo ve a «Consultas».
- **Cumple si ves:**
  - La app se abre en el seguimiento.
  - La revisión **sigue pendiente** (vencida).
  - El aviso de inactividad muestra una **fecha nueva**, más tarde que la anterior.

### CP14 · Atender todo cancela los avisos

- **Valida (RF09, RF10):** cuando ya no quedan revisiones pendientes, la app cancela el aviso de inactividad y los demás avisos pendientes.
- **Paso de la sesión:** 10 (después de CP10).
- **Qué haces:** «Consultas» → desliza hasta **«Avisos registrados»**.
- **Cumple si ves:** los avisos aparecen como **«Aviso cancelado»**, y durante la espera de CP12 no llega ninguno de ellos.

### CP15 · Un solo aviso cuando coinciden la revisión y la inactividad

- **Valida (RF09, RF10):** si la revisión y la inactividad vencen a la vez (en caña las dos son a 7 días), la app manda **una sola** notificación y no dos.
- **Paso de la sesión:** 12.
- **Qué haces:**
  1. Inicio → **Caña** → «Abrir diagnóstico» → «Galería» → `cana_positiva.jpg`.
  2. «Ver consultas y seguimientos» → «Avisos registrados».
  3. **No toques el celular** mientras el script espera unos 7 minutos.
  4. Cuando el script lo pida, **toca el aviso** del panel.
- **Cumple si ves:**
  - Resultado «Roya».
  - En Avisos registrados, **un solo «Aviso agrupado»**.
  - En el panel, **una sola** notificación de la app.
  - Al tocarla, se abre el seguimiento de caña.

### CP16 · Los datos se conservan al cerrar y reabrir

- **Valida (RF10, RF11):** al cerrar la app por completo y volver a abrirla, el historial y los estados siguen iguales, sin duplicados.
- **Paso de la sesión:** 14.
- **Qué haces:**
  1. Abre «Consultas» con el resumen y el historial a la vista.
  2. El script **cierra la app a la fuerza** y la vuelve a abrir.
  3. Abre «Consultas» otra vez, con la misma vista.
- **Cumple si ves:** las mismas consultas, seguimientos (activos y cerrados) y revisiones que antes, **sin** consultas repetidas. El script también compara la base de datos antes y después.

### CP17 · Una foto dañada muestra un error y no se guarda

- **Valida (RF12):** si el archivo está dañado o no es una imagen, la app lo informa y **no** guarda un diagnóstico.
- **Paso de la sesión:** 15.
- **Qué haces:**
  1. «Diagnóstico» → «Galería» → carpeta *CampoCNN_CP17* → `cp17_jpeg_truncado.jpg`. Si el álbum no lo muestra, usa «Explorar» o «Archivos».
  2. Repite con `cp17_no_es_imagen.jpg`.
  3. Abre «Consultas».
- **Cumple si ves:**
  - En los dos casos, el mensaje «No se pudo leer la fotografía: el archivo está dañado o no es una imagen compatible. No se guardó ningún diagnóstico.».
  - En Consultas, el historial **no aumentó**.

### CP18 · Negar un permiso muestra el aviso correcto

- **Valida (RF12):** si se niega un permiso necesario, la app lo explica y **no** registra como enviado algo que no se pudo enviar.
- **Paso de la sesión:** 16 (el último).
- **Qué haces:**
  1. El script quita el permiso de notificaciones y abre la app. Cuando aparezca el cuadro de Android, **no lo toques todavía**: presiona Enter.
  2. Toca **«No permitir»** y abre «Consultas».
  3. Si vuelve el cuadro de notificaciones, toca «No permitir» otra vez.
  4. Ve a «Diagnóstico» → «Cámara» y, en el cuadro de permiso de cámara, toca **«No permitir»**.
- **Cumple si ves:**
  - El mensaje «Los avisos están desactivados en Ajustes de Android.».
  - En Avisos registrados, «Permiso de notificaciones denegado», y no «programado».
  - En cámara, «Se denegó el permiso de cámara. Actívalo en Ajustes de Android o usa Galería. No se registró ninguna consulta.».
  - Al final, el script devuelve los permisos.

---

## Parte 3. Orden de la sesión (resumen)

| Paso | CP | Qué haces |
|---|---|---|
| 1 | CP03 | Nada (modo avión) |
| 2 | CP06, CP01 | Caña → `cana_sana.jpg` → Consultas |
| 3 | CP05, CP01 | Arroz → `arroz_positiva_1.jpg` → Consultas → revisión |
| 4 | CP08 | Ver la cuenta regresiva en Consultas |
| 5 | CP07 | **Esperar sin tocar** (aviso a los 3 min) |
| 6 | CP11 | **Esperar sin tocar** (aviso a los 7 min) |
| 7 | CP13 | Tocar el aviso, sin atender → Consultas |
| 8 | CP09 | Atender revisión → `arroz_positiva_2.jpg` |
| 9 | CP10 | Atender revisión → `arroz_sana.jpg` |
| 10 | CP14 | Consultas → Avisos registrados |
| 11 | CP12 | **Esperar 10 min sin tocar** |
| 12 | CP15 | Caña → `cana_positiva.jpg` → esperar → tocar el aviso |
| 13 | CP02 | Diagnóstico → Cámara → foto de una hoja |
| 14 | CP16 | Consultas → el script cierra y reabre → Consultas |
| 15 | CP17 | Los dos archivos de *CampoCNN_CP17* |
| 16 | CP18 | «No permitir» notificaciones y cámara |

Si esta guía y el texto del script no coinciden, sigue el del script.

## Parte 4. Al terminar

```powershell
.\scripts\ejecutar_cp.ps1 -Restaurar
.\scripts\ejecutar_cp.ps1 -Integracion    # opcional, unos 10 min
```

Para devolver la evidencia:

1. Comprime la carpeta **`tesis\evidencia\cp_telefono\`** completa, sin borrar ni editar nada.
2. Envíala junto con tus notas: para cada CP que no se vio como dice esta guía, el número de CP y lo que viste.

La calificación final «Cumple / No cumple» de cada CP se hace sobre esa evidencia.

## Parte 5. Si algo falla

| Problema | Qué hacer |
|---|---|
| `adb devices` no muestra el celular o dice `unauthorized` | Cambia el cable o el puerto, revoca las autorizaciones de depuración USB en el celular y acepta otra vez |
| `INSTALL_FAILED_USER_RESTRICTED` (Xiaomi) | Activa «Instalar vía USB» y repite `-Preparar` |
| No llega un aviso en 15 min | El script marca `[REVISAR]` y sigue. Anótalo y revisa la batería de la app (Parte 1) |
| Se cortó la sesión | Repite `-Preparar` (responde **s**) y `-Sesion` desde el inicio. Lo anterior se conserva como `CPxx_anterior_<fecha>` |
| Repetir solo un caso | `.\scripts\ejecutar_cp.ps1 -Cp CP17` (también sirve con CP16 y CP18) |
| El script parece detenido | Lee la última línea: probablemente espera que presiones Enter |

No ejecutes `flutter test integration_test/...` por tu cuenta en el celular: usa siempre `-Integracion`, que impide que se desinstale la app normal.
