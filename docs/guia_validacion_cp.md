# Guía para validar CP01–CP18 en tu celular

Vas a ejecutar los 18 casos de prueba de la Tabla IX en un celular Android real y a devolver la evidencia. Un script de la PC hace casi todo: instala la app, toma capturas, guarda registros y te dice qué tocar en cada paso. Tú tocas el celular y presionas Enter en la PC.

- Tiempo total: alrededor de 1 h 30 (preparación 20 min y sesión 50–70 min).
- CP04 no se repite: ya tiene evidencia en un Samsung SM-A166M.
- Detalle técnico y criterio de cada CP: [protocolo_cp_telefono.md](protocolo_cp_telefono.md).

## 1. Lo que necesitas

**PC con Windows**

- Flutter 3.44.6 (`flutter --version`).
- Android SDK con Platform-Tools y Build-Tools (los instala Android Studio).
- Python 3 (`py -3 --version`).
- Git.

**Celular**

- Android **13 o superior** (Ajustes → Acerca del teléfono).
- Batería por encima del 50 % y un cable USB **de datos**.
- Opciones de desarrollador activadas: tocar 7 veces «Número de compilación». Dentro, activar **Depuración USB**.
- Xiaomi/Redmi/POCO: en Opciones de desarrollador activar también **Instalar vía USB** y **Depuración USB (ajustes de seguridad)**.
- Xiaomi, Huawei, Oppo, Vivo o Realme: después de instalar la app (paso 3), en Ajustes → Aplicaciones → «Campo CNN PRUEBA» permitir **Inicio automático** y poner la batería en **Sin restricciones**. Si no, el celular bloquea los avisos y fallan CP07, CP11 y CP15.
- Bloqueo de pantalla con tiempo largo o sin bloqueo durante la prueba.

## 2. Descargar el proyecto

```powershell
git clone https://github.com/fustamantelennart-lgtm/tesis
cd tesis\campo_cnn_app
flutter pub get
cd ..
```

Si ya lo tenías, ejecuta `git pull` en la carpeta `tesis`.

## 3. Preparar el celular (una vez, unos 20 min)

1. Conecta el celular por USB. En el celular, acepta «¿Permitir depuración USB?» y marca «Permitir siempre».
2. En PowerShell, dentro de la carpeta `tesis`:

   ```powershell
   adb devices                       # debe aparecer tu celular como "device"
   Set-ExecutionPolicy -Scope Process Bypass
   .\scripts\ejecutar_cp.ps1 -Preparar
   ```

3. El script compila la app de prueba y la instala como «Campo CNN PRUEBA». La primera compilación tarda unos 10 minutos. Después copia las fotos de prueba al celular.
4. Cuando pregunte si quieres borrar los datos de la app de prueba, responde **s**.

Al terminar debe decir `Listo. Siguiente paso: .\scripts\ejecutar_cp.ps1 -Sesion`.

## 4. Ejecutar la sesión (50–70 min)

```powershell
.\scripts\ejecutar_cp.ps1 -Sesion
```

Reglas durante la sesión:

- **Haz solo lo que pide el script** y, al terminar cada acción, presiona **Enter en la PC**.
- **En las esperas, no toques el celular**: no abras la app ni bajes el panel de notificaciones. El script deja la app en segundo plano y abre el panel por su cuenta. Si abres la app durante una espera, reinicias el plazo de inactividad y CP11, CP12 y CP15 salen mal.
- No desconectes el cable ni cierres la ventana de PowerShell.
- La primera vez que se abra la app pedirá permiso de notificaciones: **Permitir**. Cuando pida la cámara (CP02): **Permitir**. Solo en CP18 se elige «No permitir», y el script te lo indica.
- En la app de prueba, los plazos van rápido: 1 día = 1 minuto. El aviso de arroz llega a los 3 minutos y el de caña y el de inactividad a los 7. Android puede retrasarlos algunos minutos, y el script espera hasta 15.

Este es el orden que verás y lo que debe aparecer en pantalla:

| Paso | Qué haces | Qué debes ver | CP |
|---|---|---|---|
| 1 | Nada: el script activa el modo avión | Modo avión encendido | CP03 |
| 2 | Inicio → **Caña** → Abrir diagnóstico → Galería → carpeta *CampoCNN* → `cana_sana.jpg` → Ver consultas | Resultado «Sano». Aparece en Consultas sin revisión | CP06, CP01, CP03 |
| 3 | Inicio → **Arroz** → Galería → `arroz_positiva_1.jpg` → Ver consultas → abrir la revisión | Resultado «Piricularia». Revisión pendiente con cuenta regresiva de 3 min | CP05, CP01, CP03 |
| 4 | Ir a **Consultas** (el script quita el modo avión y revisa que todavía no haya aviso) | Avisos programados con cuenta regresiva | CP08 |
| 5 | Nada: espera (app en segundo plano) | Aviso «Tienes una revisión pendiente.» en el panel | CP07 |
| 6 | Nada: sigue esperando | Segundo aviso «Tienes revisiones pendientes en Campo CNN.» | CP11 |
| 7 | **Tocar el aviso de revisión** en el panel, sin atenderla. Ir a Consultas | Se abre el seguimiento y la revisión sigue pendiente | CP13 |
| 8 | En el seguimiento: **Atender revisión** → Galería → `arroz_positiva_2.jpg` → abrir el seguimiento | Revisión atendida y una nueva pendiente. **Pasa enseguida al paso 9** | CP09 |
| 9 | **Atender** la nueva revisión → Galería → `arroz_sana.jpg` → abrir el seguimiento | «Sano» y «Seguimiento cerrado», con el historial completo | CP10 |
| 10 | Consultas → **Avisos registrados** | Avisos en estado «cancelado» | CP14 |
| 11 | Nada: espera de 10 min (app en segundo plano) | **Ningún** aviso nuevo | CP12 |
| 12 | Inicio → **Caña** → Abrir diagnóstico → Galería → `cana_positiva.jpg` (resultado «Roya») → Consultas → Avisos registrados. Esperar sin tocar. Cuando el script lo diga, **tocar el aviso** | Un solo «Aviso agrupado». En el panel, **un solo** aviso, que abre el seguimiento de caña | CP15 |
| 13 | Diagnóstico → **Cámara** → foto de cualquier hoja → aceptar | Resultado del diagnóstico de la foto tomada | CP02 |
| 14 | Abrir **Consultas** con el resumen y el historial visibles. El script cierra la app a la fuerza y la reabre; abrir **Consultas** otra vez, con la misma vista | Las mismas consultas y seguimientos que antes | CP16 |
| 15 | Diagnóstico → Galería → carpeta *CampoCNN_CP17* → `cp17_jpeg_truncado.jpg`; después repetir con `cp17_no_es_imagen.jpg` (si no aparecen, usar Explorar/Archivos). Al final, abrir Consultas | «No se pudo leer la fotografía… No se guardó ningún diagnóstico.» El historial no aumenta | CP17 |
| 16 | Cuando aparezca el cuadro de permiso de notificaciones, **no lo toques**: presiona Enter. Luego toca **No permitir** → Consultas. Después Diagnóstico → Cámara → **No permitir** | «Los avisos están desactivados…», avisos «Permiso de notificaciones denegado» y «Se denegó el permiso de cámara…» | CP18 |

Si esta tabla y el texto del script no coinciden, sigue el del script.

Si algo en pantalla no coincide con la columna «Qué debes ver», no lo corrijas a mano: sigue con el script y anótalo, con el número de paso y lo que viste.

## 5. Al terminar

```powershell
.\scripts\ejecutar_cp.ps1 -Restaurar
.\scripts\ejecutar_cp.ps1 -Integracion    # opcional, unos 10 min
```

`-Restaurar` quita el modo avión, devuelve la pantalla a su comportamiento normal y vuelve a dar los permisos a la app de prueba.

**Devuelve la evidencia:** comprime la carpeta `tesis\evidencia\cp_telefono\` completa y envíala junto con tus notas. Incluye las carpetas `CP01`…`CP18`, `sesion_*` y `apk_prueba.txt`. No borres ni edites ningún archivo de esa carpeta. La revisión y la calificación «Cumple / No cumple» de cada CP se hacen después, sobre esa evidencia.

## 6. Si algo falla

| Problema | Qué hacer |
|---|---|
| `adb devices` no muestra el celular o dice `unauthorized` | Cambia el cable o el puerto, revoca las autorizaciones de depuración USB en el celular y acepta otra vez |
| `INSTALL_FAILED_USER_RESTRICTED` (Xiaomi) | Activa «Instalar vía USB» y vuelve a ejecutar `-Preparar` |
| No llega un aviso en 15 min | El script marca `[REVISAR]` y sigue. Anota la marca del celular y revisa la batería de la app (sección 1) |
| Se cortó la sesión (cable, PC) | Vuelve a ejecutar `-Preparar`, responde **s** y después `-Sesion` desde el inicio. Lo anterior no se borra: se guarda como `CPxx_anterior_<fecha>` |
| Repetir solo un caso | `.\scripts\ejecutar_cp.ps1 -Cp CP17` (también CP16 y CP18) |
| El script se queda «esperando» y ya hiciste la acción | Presiona Enter en la ventana de PowerShell |

No ejecutes `flutter test integration_test/...` por tu cuenta en el celular: usa siempre `-Integracion`, que protege la app normal de ser desinstalada.
