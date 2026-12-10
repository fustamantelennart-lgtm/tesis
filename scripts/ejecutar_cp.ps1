<#
.SYNOPSIS
  Ejecuta CP01–CP18 en un celular Android 13 o superior y guarda la evidencia en
  evidencia/cp_telefono/CPxx/.

.DESCRIPTION
  Usa la variante de prueba com.example.campo_cnn.prueba (compilada con
  --dart-define=MODO_PRUEBA=true: 1 día de regla = 1 minuto). Nunca instala,
  borra ni modifica la aplicación normal com.example.campo_cnn ni la de CP04.

  Por cada CP guarda: datos del teléfono y fecha, logcat filtrado por
  CAMPO_CNN_CP, eventos del sistema notification_enqueue/cancel/clicked,
  capturas CPxx_paso_NN_*.png, video si es un recorrido, dumpsys de
  notificaciones y alarmas, y verificacion_preliminar.txt. La decisión final
  «Cumple / No cumple» se toma revisando esa evidencia
  (ver docs/protocolo_cp_telefono.md).

.EXAMPLE
  .\scripts\ejecutar_cp.ps1 -Preparar      # compila, instala, copia fotos
  .\scripts\ejecutar_cp.ps1 -Sesion        # CP01–CP18 en el orden recomendado
  .\scripts\ejecutar_cp.ps1 -Cp CP17,CP18  # casos sueltos
  .\scripts\ejecutar_cp.ps1 -Integracion   # prueba de integración opcional
  .\scripts\ejecutar_cp.ps1 -Restaurar     # modo avión, pantalla y permisos
  .\scripts\ejecutar_cp.ps1 -Ensayo -Serial emulator-5554 -Sesion
                                           # ensayo en emulador (no es evidencia)
#>
[CmdletBinding()]
param(
  [string[]]$Cp = @(),
  [switch]$Preparar,
  [switch]$Sesion,
  [switch]$Integracion,
  [switch]$Restaurar,
  [switch]$SinCompilar,
  [string]$Serial = '',
  # Ensayo en emulador: guarda en evidencia\ensayo_emulador (fuera de git),
  # nunca en evidencia\cp_telefono. No es evidencia de la tesis.
  [switch]$Ensayo
)

$ErrorActionPreference = 'Continue'
Set-StrictMode -Version 2.0
# adb y git escriben UTF-8 (textos de avisos con tildes).
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$Raiz = Split-Path -Parent $PSScriptRoot
$App = Join-Path $Raiz 'campo_cnn_app'
$Fotos = Join-Path $Raiz 'evidencia\cp_telefono\fotos_prueba'
$Salida = if ($Ensayo) { Join-Path $Raiz 'evidencia\ensayo_emulador' } else { Join-Path $Raiz 'evidencia\cp_telefono' }
$ManifiestoFotos = Join-Path $PSScriptRoot 'cp_telefono\fotos_prueba.csv'
$ContarSqlite = Join-Path $PSScriptRoot 'cp_telefono\contar_sqlite.py'
$Paquete = 'com.example.campo_cnn.prueba'
$PaqueteNormal = 'com.example.campo_cnn'
$Actividad = "$Paquete/com.example.campo_cnn.MainActivity"
$Etiqueta = 'CAMPO_CNN_CP'
$DirFotosTel = '/sdcard/Pictures/CampoCNN'
$DirCp17Tel = '/sdcard/Pictures/CampoCNN_CP17'
$LogAppTel = "/sdcard/Android/data/$Paquete/files/evidencia_cp.log"
$Apk = Join-Path $App 'build\app\outputs\flutter-apk\app-debug.apk'

# SDK de Android en cualquier PC: ANDROID_HOME, ANDROID_SDK_ROOT o la ruta
# por defecto de Android Studio. adb se toma de platform-tools si no está en PATH.
$SdkAndroid = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, (Join-Path $env:LOCALAPPDATA 'Android\Sdk')) |
  Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
if (-not (Get-Command adb -ErrorAction SilentlyContinue) -and $SdkAndroid) {
  $env:PATH = (Join-Path $SdkAndroid 'platform-tools') + ';' + $env:PATH
}
if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
  throw 'No se encontró adb. Instala Android SDK Platform-Tools o define ANDROID_HOME.'
}

$script:SesionDir = $null
$script:ProcLog = $null
$script:ProcEventos = $null
$script:ProcVideo = $null
$script:VideoTel = $null
$script:VideoCp = $null
$script:AdbCodigo = 0
$script:Cps = @{}
$script:TelefonoAnunciado = $false

# ---------------------------------------------------------------- adb ------

function Invoke-Adb {
  $a = @()
  if ($script:Serial) { $a += '-s'; $a += $script:Serial }
  $a += $args
  $out = & adb @a 2>&1 | ForEach-Object { "$_" }
  $script:AdbCodigo = $LASTEXITCODE
  return $out
}

function Get-ArgsAdb([string[]]$resto) {
  $a = @()
  if ($script:Serial) { $a += '-s'; $a += $script:Serial }
  return $a + $resto
}

function Get-HoraTelefono {
  # Formato de logcat threadtime: MM-dd HH:mm:ss
  $t = (Invoke-Adb shell 'date +%m-%d_%H:%M:%S') | Select-Object -First 1
  return ($t -replace '_', ' ').Trim()
}

function Test-Telefono {
  $estado = (Invoke-Adb get-state) | Select-Object -First 1
  if ($estado -ne 'device') {
    throw "No hay un teléfono autorizado por adb (estado: '$estado'). Conecta el celular por USB y acepta la depuración."
  }
  $modelo = ((Invoke-Adb shell getprop ro.product.model) | Select-Object -First 1).Trim()
  $version = ((Invoke-Adb shell getprop ro.build.version.release) | Select-Object -First 1).Trim()
  $sdk = 0
  [void][int]::TryParse(((Invoke-Adb shell getprop ro.build.version.sdk) | Select-Object -First 1).Trim(), [ref]$sdk)
  if ($Ensayo) {
    Write-Host "ENSAYO en '$modelo': la salida va a $Salida y no es evidencia de la tesis." -ForegroundColor Yellow
  }
  if (-not $script:TelefonoAnunciado) {
    Write-Host "Celular: $modelo, Android $version (API $sdk)"
    $script:TelefonoAnunciado = $true
    # CP18 revoca POST_NOTIFICATIONS, que existe desde Android 13 (API 33);
    # el modo avión por adb (cmd connectivity) existe desde Android 11 (API 30).
    if ($sdk -lt 33) {
      Write-Warning "Android $version es anterior a Android 13: CP18 no se puede probar (no existe el permiso de notificaciones) y la prueba de la tesis exige Android 13 o superior."
      if ((Read-Host '¿Continuar de todos modos? [s/N]') -ne 's') { throw 'Cancelado.' }
    }
  }
  return $modelo
}

# ------------------------------------------------------------ carpetas -----

function New-Carpeta([string]$ruta) {
  if (Test-Path -LiteralPath $ruta) {
    $hay = Get-ChildItem -LiteralPath $ruta -Force | Select-Object -First 1
    if ($hay) {
      # Nunca se borra evidencia anterior: se aparta con fecha.
      $anterior = "${ruta}_anterior_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
      Move-Item -LiteralPath $ruta -Destination $anterior
      Write-Host "  evidencia anterior conservada en $anterior"
    }
  }
  New-Item -ItemType Directory -Force -Path $ruta | Out-Null
}

function Save-Dispositivo([string]$carpeta) {
  $f = Join-Path $carpeta 'dispositivo.txt'
  $l = @()
  if ($Ensayo) { $l += 'ENSAYO=si (emulador; no es evidencia de la tesis)' }
  $l += "fecha_pc=$(Get-Date -Format o)"
  $l += "fecha_telefono=$((Invoke-Adb shell date) -join ' ')"
  $l += "zona_horaria=$((Invoke-Adb shell getprop persist.sys.timezone) -join ' ')"
  foreach ($p in 'ro.product.manufacturer', 'ro.product.model', 'ro.product.device',
                 'ro.build.version.release', 'ro.build.version.sdk',
                 'ro.build.display.id', 'ro.build.fingerprint') {
    $l += "$p=$((Invoke-Adb shell getprop $p) -join ' ')"
  }
  $l += "modo_avion=$((Invoke-Adb shell settings get global airplane_mode_on) -join ' ')"
  $l += "commit_app=$((& git -C $Raiz rev-parse HEAD) -join ' ')"
  $sucio = (& git -C $Raiz status --porcelain -- campo_cnn_app/lib campo_cnn_app/android) -join ' '
  $l += "cambios_sin_commit_en_app=$(if ($sucio) { $sucio } else { 'ninguno' })"
  $l += '--- paquete de prueba ---'
  $l += (Invoke-Adb shell dumpsys package $Paquete) |
    Select-String -Pattern 'versionName|versionCode|firstInstallTime|lastUpdateTime|pkgFlags|POST_NOTIFICATIONS|android.permission.CAMERA' |
    ForEach-Object { $_.Line.Trim() }
  $l | Out-File -LiteralPath $f -Encoding utf8
}

# -------------------------------------------------------------- sesión -----

function Start-Sesion {
  if ($script:SesionDir) { return }
  Test-Telefono | Out-Null
  New-Item -ItemType Directory -Force -Path $Salida | Out-Null
  $script:SesionDir = Join-Path $Salida "sesion_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
  New-Item -ItemType Directory -Force -Path $script:SesionDir | Out-Null
  Save-Dispositivo $script:SesionDir
  Write-Host "Sesión: $($script:SesionDir)"
  # Limpia logcat y lo captura de forma continua; cada CP extrae su ventana.
  Invoke-Adb logcat -b all -c | Out-Null
  $script:ProcLog = Start-Process adb -NoNewWindow -PassThru `
    -ArgumentList (Get-ArgsAdb @('logcat', '-v', 'threadtime', '-s', $Etiqueta)) `
    -RedirectStandardOutput (Join-Path $script:SesionDir 'logcat_CAMPO_CNN_CP.txt') `
    -RedirectStandardError (Join-Path $script:SesionDir 'logcat_err.txt')
  $script:ProcEventos = Start-Process adb -NoNewWindow -PassThru `
    -ArgumentList (Get-ArgsAdb @('logcat', '-b', 'events', '-v', 'threadtime',
      'notification_enqueue:I', 'notification_cancel:I', 'notification_clicked:I',
      'notification_canceled:I', '*:S')) `
    -RedirectStandardOutput (Join-Path $script:SesionDir 'logcat_eventos_notificacion.txt') `
    -RedirectStandardError (Join-Path $script:SesionDir 'logcat_eventos_err.txt')
  Start-Sleep -Seconds 1
}

function Stop-Sesion {
  foreach ($p in @($script:ProcLog, $script:ProcEventos)) {
    if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
  }
  if ($script:SesionDir) {
    Invoke-Adb pull $LogAppTel (Join-Path $script:SesionDir 'evidencia_cp_app.log') | Out-Null
    Write-Host "Logs de la sesión en $($script:SesionDir)"
  }
}

# ----------------------------------------------------------------- CP ------

function Start-Cp([string]$id, [string]$desde = '') {
  Start-Sesion
  $carpeta = Join-Path $Salida $id
  New-Carpeta $carpeta
  Save-Dispositivo $carpeta
  $inicio = Get-HoraTelefono
  if ($desde -and $script:Cps.ContainsKey($desde)) { $inicio = $script:Cps[$desde].Inicio }
  $script:Cps[$id] = [pscustomobject]@{
    Id = $id; Carpeta = $carpeta; Inicio = $inicio; Fin = $null; Paso = 0
    Verif = New-Object System.Collections.ArrayList
  }
  Write-Host ''
  Write-Host "================= $id =================" -ForegroundColor Cyan
}

function Get-LineasVentana([string]$archivo, [string]$inicio, [string]$fin) {
  if (-not (Test-Path -LiteralPath $archivo)) { return @() }
  # Copia para leer aunque adb siga escribiendo.
  $tmp = "$archivo.lectura"
  Copy-Item -LiteralPath $archivo -Destination $tmp -Force
  $r = Get-Content -LiteralPath $tmp -Encoding UTF8 | Where-Object {
    $_.Length -ge 14 -and $_ -match '^\d\d-\d\d ' -and
    $_.Substring(0, 14) -ge $inicio -and (-not $fin -or $_.Substring(0, 14) -le $fin)
  }
  Remove-Item -LiteralPath $tmp -Force
  return @($r)
}

function Get-LogCp([string]$id) {
  $c = $script:Cps[$id]
  return Get-LineasVentana (Join-Path $script:SesionDir 'logcat_CAMPO_CNN_CP.txt') $c.Inicio $c.Fin
}

function Get-EventosCp([string]$id) {
  $c = $script:Cps[$id]
  return @(Get-LineasVentana (Join-Path $script:SesionDir 'logcat_eventos_notificacion.txt') $c.Inicio $c.Fin |
    Where-Object { $_ -like "*,$Paquete,*" })
}

function Stop-Cp([string]$id) {
  $c = $script:Cps[$id]
  Start-Sleep -Seconds 2
  $c.Fin = Get-HoraTelefono
  Get-LogCp $id | Out-File -LiteralPath (Join-Path $c.Carpeta 'logcat_CAMPO_CNN_CP.txt') -Encoding utf8
  Get-EventosCp $id | Out-File -LiteralPath (Join-Path $c.Carpeta 'logcat_eventos_notificacion.txt') -Encoding utf8
  Save-Dumpsys $id 'final'
  Invoke-Adb pull $LogAppTel (Join-Path $c.Carpeta 'evidencia_cp_app.log') | Out-Null
  $v = @("$id · ventana del teléfono $($c.Inicio) → $($c.Fin)",
         'Verificación preliminar automática. La decisión Cumple/No cumple se toma revisando capturas, video, logcat y dumpsys.', '')
  $v += $c.Verif
  $v | Out-File -LiteralPath (Join-Path $c.Carpeta 'verificacion_preliminar.txt') -Encoding utf8
  Write-Host "  $id terminado. Evidencia en $($c.Carpeta)" -ForegroundColor Green
  $c.Verif | ForEach-Object { Write-Host "   $_" }
}

function Add-Verif([string]$id, [bool]$ok, [string]$texto) {
  $marca = if ($ok) { '[OK]     ' } else { '[REVISAR]' }
  [void]$script:Cps[$id].Verif.Add("$marca $texto")
}

function Test-Evento([string]$id, [string]$patron, [string]$texto, [int]$minimo = 1) {
  $n = @(Get-LogCp $id | Where-Object { $_ -match $patron }).Count
  Add-Verif $id ($n -ge $minimo) "$texto (líneas: $n)"
  return $n
}

function Get-Campo([string]$linea, [string]$campo) {
  if ($linea -match "(?:^|\| )$([regex]::Escape($campo))=([^|]*)") { return $Matches[1].Trim() }
  return $null
}

function Get-UltimaLinea([string]$id, [string]$patron) {
  return Get-LogCp $id | Where-Object { $_ -match $patron } | Select-Object -Last 1
}

# --------------------------------------------- capturas, video, dumpsys ----

function Save-Captura([string]$id, [string]$descripcion, [string[]]$copiarA = @()) {
  $c = $script:Cps[$id]
  $c.Paso++
  $nombre = '{0}_paso_{1:00}_{2}.png' -f $id, $c.Paso, $descripcion
  $tmp = '/sdcard/cp_captura_tmp.png'
  Invoke-Adb shell screencap -p $tmp | Out-Null
  $destino = Join-Path $c.Carpeta $nombre
  Invoke-Adb pull $tmp $destino | Out-Null
  Invoke-Adb shell rm -f $tmp | Out-Null
  Write-Host "  captura: $nombre"
  foreach ($otro in $copiarA) {
    if ($script:Cps.ContainsKey($otro)) {
      Copy-Item -LiteralPath $destino -Destination (Join-Path $script:Cps[$otro].Carpeta $nombre)
    }
  }
}

function Start-Video([string]$id) {
  Stop-Video
  $script:VideoTel = "/sdcard/${id}_recorrido.mp4"
  $script:VideoCp = $id
  $script:ProcVideo = Start-Process adb -NoNewWindow -PassThru `
    -ArgumentList (Get-ArgsAdb @('shell', 'screenrecord', '--time-limit', '180', $script:VideoTel))
  Write-Host '  grabando video (máximo 3 min)…'
}

function Stop-Video {
  if (-not $script:VideoTel) { return }
  Invoke-Adb shell pkill -INT screenrecord | Out-Null
  Start-Sleep -Seconds 3
  if ($script:ProcVideo -and -not $script:ProcVideo.HasExited) {
    Stop-Process -Id $script:ProcVideo.Id -Force -ErrorAction SilentlyContinue
  }
  $destino = Join-Path $script:Cps[$script:VideoCp].Carpeta "$($script:VideoCp)_recorrido.mp4"
  Invoke-Adb pull $script:VideoTel $destino | Out-Null
  Invoke-Adb shell rm -f $script:VideoTel | Out-Null
  Write-Host "  video: $destino"
  $script:VideoTel = $null
}

function Get-NotificacionesApp {
  return @((Invoke-Adb shell dumpsys notification --noredact) |
    Where-Object { $_ -match 'NotificationRecord\(' -and $_ -match "pkg=$([regex]::Escape($Paquete))\s" })
}

function Save-Dumpsys([string]$id, [string]$momento) {
  $c = $script:Cps[$id]
  $n = Invoke-Adb shell dumpsys notification --noredact
  $n | Out-File -LiteralPath (Join-Path $c.Carpeta "dumpsys_notification_$momento.txt") -Encoding utf8
  $app = @($n | Select-String -Pattern "pkg=$([regex]::Escape($Paquete))\s" -Context 0, 12 |
    ForEach-Object { $_.Line; $_.Context.PostContext; '' })
  $app | Out-File -LiteralPath (Join-Path $c.Carpeta "dumpsys_notification_${momento}_app.txt") -Encoding utf8
  $alarmas = @((Invoke-Adb shell dumpsys alarm) |
    Select-String -Pattern ([regex]::Escape($Paquete)) -Context 1, 4 |
    ForEach-Object { $_.Context.PreContext; $_.Line; $_.Context.PostContext; '' })
  $alarmas | Out-File -LiteralPath (Join-Path $c.Carpeta "dumpsys_alarm_${momento}_app.txt") -Encoding utf8
}

function Wait-Operador([string]$accion) {
  Write-Host ''
  Write-Host ">>> ACCIÓN MANUAL: $accion" -ForegroundColor Yellow
  [void](Read-Host '    Presiona Enter cuando termines')
}

function Open-App { Invoke-Adb shell am start -n $Actividad | Out-Null; Start-Sleep -Seconds 3 }
function Send-Inicio { Invoke-Adb shell input keyevent KEYCODE_HOME | Out-Null; Start-Sleep -Seconds 1 }
function Show-Panel { Invoke-Adb shell cmd statusbar expand-notifications | Out-Null; Start-Sleep -Seconds 2 }
function Hide-Panel { Invoke-Adb shell cmd statusbar collapse | Out-Null; Start-Sleep -Seconds 1 }

function Wait-Notificacion([int]$base, [datetime]$limite, [string]$motivo) {
  # Requiere la app en segundo plano: bajar el panel con la app en pantalla
  # cambia el foco y Flutter lo registra como reanudación (actividad).
  while ((Get-Date) -lt $limite) {
    $n = (Get-NotificacionesApp).Count
    if ($n -gt $base) { Write-Host ''; return $n }
    $resta = $limite - (Get-Date)
    Write-Host ("`r  esperando {0} · margen {1:mm\:ss} · avisos de la app en el panel: {2}   " -f $motivo, $resta, $n) -NoNewline
    Start-Sleep -Seconds 10
  }
  Write-Host ''
  return -1
}

function ConvertTo-HoraLog([string]$iso) {
  # vence_local (ISO del teléfono) → MM-dd HH:mm:ss, como logcat.
  if (-not $iso -or $iso -eq '-') { return $null }
  $d = [datetime]::Parse($iso.Substring(0, [Math]::Min(19, $iso.Length)))
  return $d.ToString('MM-dd HH:mm:ss')
}

function Get-SegundosEntre([string]$a, [string]$b) {
  $anio = (Get-Date).Year
  $da = [datetime]::ParseExact("$anio-$a", 'yyyy-MM-dd HH:mm:ss', $null)
  $db = [datetime]::ParseExact("$anio-$b", 'yyyy-MM-dd HH:mm:ss', $null)
  return [int]($db - $da).TotalSeconds
}

function Get-LimiteEspera([string]$venceIso, [int]$margenMin) {
  # Hora del teléfono → hora del PC, para esperar con Get-Date.
  $tel = [datetime]::ParseExact("$((Get-Date).Year)-$(Get-HoraTelefono)", 'yyyy-MM-dd HH:mm:ss', $null)
  $desfase = (Get-Date) - $tel
  $vence = [datetime]::Parse($venceIso.Substring(0, 19))
  return $vence.Add($desfase).AddMinutes($margenMin)
}

function Save-BaseDatos([string]$id, [string]$etiqueta) {
  $c = $script:Cps[$id]
  $dir = Join-Path $c.Carpeta "sqlite_$etiqueta"
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $archivos = (Invoke-Adb shell run-as $Paquete ls databases) | Where-Object { $_ -like 'campo_cnn.sqlite*' }
  foreach ($a in $archivos) {
    $a = $a.Trim()
    Invoke-Adb shell "run-as $Paquete cat databases/$a > /sdcard/cp_db_tmp" | Out-Null
    Invoke-Adb pull /sdcard/cp_db_tmp (Join-Path $dir $a) | Out-Null
    Invoke-Adb shell rm -f /sdcard/cp_db_tmp | Out-Null
  }
  $conteo = Join-Path $c.Carpeta "conteo_sqlite_$etiqueta.txt"
  $db = Join-Path $dir 'campo_cnn.sqlite'
  if (Test-Path -LiteralPath $db) {
    (& py -3 -I $ContarSqlite $db) | Out-File -LiteralPath $conteo -Encoding utf8
    Write-Host "  conteo SQLite ($etiqueta): $conteo"
  } else {
    "No se pudo extraer la base con run-as (¿variante no depurable?)." |
      Out-File -LiteralPath $conteo -Encoding utf8
  }
  return $conteo
}

# ----------------------------------------------------------- preparar ------

function Invoke-Preparar {
  $modelo = Test-Telefono
  Write-Host "Teléfono: $modelo"
  if (-not $SinCompilar) {
    Push-Location $App
    try {
      & flutter build apk --debug --dart-define=MODO_PRUEBA=true
      if ($LASTEXITCODE -ne 0) { throw 'Falló la compilación de la variante de prueba.' }
    } finally { Pop-Location }
  }
  $aapt = Get-ChildItem (Join-Path $SdkAndroid 'build-tools') -Directory |
    Sort-Object { try { [version]$_.Name } catch { [version]'0.0' } } | Select-Object -Last 1
  $badging = & (Join-Path $aapt.FullName 'aapt.exe') dump badging $Apk | Select-Object -First 1
  if ($badging -notmatch "name='$([regex]::Escape($Paquete))'") {
    throw "El APK no es la variante de prueba ($badging). No se instala."
  }
  New-Item -ItemType Directory -Force -Path $Salida | Out-Null
  "apk=$Apk`nsha256=$((Get-FileHash -LiteralPath $Apk -Algorithm SHA256).Hash.ToLowerInvariant())`n$badging`ncommit=$((& git -C $Raiz rev-parse HEAD))" |
    Out-File -LiteralPath (Join-Path $Salida 'apk_prueba.txt') -Encoding utf8
  Invoke-Adb install -r $Apk | Write-Host
  if (((Invoke-Adb shell pm list packages $Paquete) -join ' ') -notmatch [regex]::Escape($Paquete)) {
    throw 'La instalación no se completó.'
  }
  $normal = ((Invoke-Adb shell pm list packages $PaqueteNormal) -join ' ')
  Write-Host "App normal ($PaqueteNormal): $(if ($normal -match "package:$([regex]::Escape($PaqueteNormal))(\s|$)") { 'instalada, no se toca' } else { 'no instalada' })"

  if ($Ensayo -or (Read-Host "¿Borrar los datos SOLO de la app de prueba ($Paquete) para empezar de cero? [s/N]") -eq 's') {
    Invoke-Adb shell pm clear $Paquete | Write-Host
  }

  # Fotografías de validación (no se versionan): se verifican por SHA-256.
  $filas = Import-Csv -LiteralPath $ManifiestoFotos
  $faltan = @()
  foreach ($f in $filas) {
    $local = Join-Path $Fotos $f.nombre
    if (-not (Test-Path -LiteralPath $local)) { $faltan += "$($f.nombre)  ←  $($f.ruta_cp04)"; continue }
    $sha = (Get-FileHash -LiteralPath $local -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($sha -ne $f.sha256) { throw "$($f.nombre) no coincide con $($f.ruta_cp04) (SHA distinto)." }
  }
  if ($faltan) {
    Write-Warning "Copia estas fotografías de validación (las mismas de CP04) a $Fotos con estos nombres:"
    $faltan | ForEach-Object { Write-Host "   $_" }
    throw 'Faltan fotografías de prueba.'
  }
  Invoke-Adb shell mkdir -p $DirFotosTel $DirCp17Tel | Out-Null
  foreach ($f in $filas) {
    Invoke-Adb push (Join-Path $Fotos $f.nombre) "$DirFotosTel/$($f.nombre)" | Out-Null
    Invoke-Adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file://$DirFotosTel/$($f.nombre)" | Out-Null
  }
  foreach ($n in 'cp17_jpeg_truncado.jpg', 'cp17_no_es_imagen.jpg') {
    Invoke-Adb push (Join-Path $App "test\fixtures_cp\$n") "$DirCp17Tel/$n" | Out-Null
    Invoke-Adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file://$DirCp17Tel/$n" | Out-Null
  }
  Write-Host "Fotos copiadas a $DirFotosTel y archivos CP17 a $DirCp17Tel."

  # Condición de prueba: pantalla encendida mientras carga por USB, para que
  # Android no entre en reposo (Doze) durante las esperas de minutos.
  Invoke-Adb shell svc power stayon usb | Out-Null
  Write-Host 'Pantalla siempre encendida mientras carga por USB (se restaura con -Restaurar).'
  Write-Host 'Listo. Siguiente paso: .\scripts\ejecutar_cp.ps1 -Sesion'
}

function Invoke-Restaurar {
  Test-Telefono | Out-Null
  Invoke-Adb shell cmd connectivity airplane-mode disable | Out-Null
  Invoke-Adb shell svc power stayon false | Out-Null
  Invoke-Adb shell pm grant $Paquete android.permission.POST_NOTIFICATIONS | Out-Null
  Invoke-Adb shell pm grant $Paquete android.permission.CAMERA | Out-Null
  Write-Host 'Modo avión desactivado, pantalla normal y permisos de la app de prueba concedidos.'
}

# ------------------------------------------------------- casos de prueba ---

function Invoke-CP03Inicio {
  Start-Cp 'CP03'
  Invoke-Adb shell cmd connectivity airplane-mode enable | Out-Null
  Start-Sleep -Seconds 3
  $avion = ((Invoke-Adb shell settings get global airplane_mode_on) -join '').Trim()
  if ($avion -ne '1') {
    # Algunos celulares no aceptan el modo avión por adb.
    Wait-Operador 'Activa el MODO AVIÓN a mano desde el panel rápido del celular.'
    $avion = ((Invoke-Adb shell settings get global airplane_mode_on) -join '').Trim()
  }
  "airplane_mode_on=$avion`nfecha_telefono=$((Invoke-Adb shell date) -join ' ')" |
    Out-File -LiteralPath (Join-Path $script:Cps['CP03'].Carpeta 'modo_avion.txt') -Encoding utf8
  Add-Verif 'CP03' ($avion -eq '1') "Modo avión activo antes de las consultas (airplane_mode_on=$avion)"
  Invoke-Adb shell cmd statusbar expand-settings | Out-Null
  Start-Sleep -Seconds 2
  Save-Captura 'CP03' 'modo_avion_activo'
  Hide-Panel
}

function Invoke-CP03Fin {
  $avion = ((Invoke-Adb shell settings get global airplane_mode_on) -join '').Trim()
  Add-Verif 'CP03' ($avion -eq '1') "Modo avión seguía activo al terminar las consultas (airplane_mode_on=$avion)"
  Test-Evento 'CP03' 'evento=modelo_ejecutado .*ejecucion=local_tflite_cpu' 'Inferencia local sin conexión' 2 | Out-Null
  Test-Evento 'CP03' 'evento=consulta_guardada .*almacenamiento=sqlite_local' 'Consulta registrada en SQLite local' 2 | Out-Null
  Stop-Cp 'CP03'
  Invoke-Adb shell cmd connectivity airplane-mode disable | Out-Null
  Start-Sleep -Seconds 2
  if (((Invoke-Adb shell settings get global airplane_mode_on) -join '').Trim() -eq '1') {
    Wait-Operador 'Desactiva el modo avión a mano desde el panel rápido del celular.'
  }
}

function Invoke-CP06 {
  # También abre CP01 (cultivo caña) y CP02 (galería, que sigue abierto hasta
  # la foto de cámara al final de la sesión).
  if (-not $script:Cps.ContainsKey('CP01')) { Start-Cp 'CP01' }
  if (-not $script:Cps.ContainsKey('CP02')) { Start-Cp 'CP02' }
  Start-Cp 'CP06'
  Open-App
  Wait-Operador 'Si Android pide permiso de notificaciones, toca «Permitir». En Inicio elige «Caña» y toca «Abrir diagnóstico».'
  Save-Captura 'CP01' 'cultivo_cana_elegido' @('CP06')
  Start-Video 'CP06'
  Wait-Operador "Toca «Galería» y elige Pictures/CampoCNN/cana_sana.jpg. Espera el resultado (debe decir «Sano»)."
  Save-Captura 'CP06' 'resultado_sano' @('CP01', 'CP02')
  Wait-Operador 'Toca «Ver consultas y seguimientos». Desliza hasta ver «Revisiones pendientes» y el «Historial de consultas».'
  Save-Captura 'CP06' 'consultas_sin_revision'
  Stop-Video
  Test-Evento 'CP06' 'cp=CP03,CP06 \| evento=consulta_guardada' 'Consulta sana guardada (CP06)' | Out-Null
  Add-Verif 'CP06' (@(Get-LogCp 'CP06' | Where-Object { $_ -match 'evento=revision_creada' }).Count -eq 0) 'No se creó revisión'
  Add-Verif 'CP06' (@(Get-LogCp 'CP06' | Where-Object { $_ -match 'evento=caso_abierto' }).Count -eq 0) 'No se abrió caso'
  Stop-Cp 'CP06'
}

function Invoke-CP05 {
  if (-not $script:Cps.ContainsKey('CP01')) { Start-Cp 'CP01' }
  Start-Cp 'CP05'
  Wait-Operador 'Ve a «Inicio», elige «Arroz» y toca «Abrir diagnóstico».'
  Save-Captura 'CP01' 'cultivo_arroz_elegido' @('CP05')
  Start-Video 'CP05'
  Wait-Operador 'Toca «Galería» y elige Pictures/CampoCNN/arroz_positiva_1.jpg. Espera el resultado (debe decir «Piricularia»).'
  Save-Captura 'CP05' 'resultado_positivo' @('CP01', 'CP02', 'CP03')
  Wait-Operador 'Toca «Ver consultas y seguimientos» (revisión pendiente y aviso programado visibles).'
  Save-Captura 'CP05' 'revision_pendiente_creada'
  Wait-Operador 'Toca la revisión pendiente para abrir el detalle del seguimiento (plazo 72 h, modo prueba 3 min).'
  Save-Captura 'CP05' 'detalle_plazo_arroz'
  Stop-Video
  Test-Evento 'CP05' 'evento=consulta_guardada .*estado=positivo' 'Consulta positiva guardada' | Out-Null
  Test-Evento 'CP05' 'evento=caso_abierto' 'Caso abierto' | Out-Null
  Test-Evento 'CP05' 'evento=revision_creada .*regla=72 h \| plazo_aplicado=3 min' 'Revisión pendiente con regla 72 h (3 min en prueba)' | Out-Null
  Test-Evento 'CP05' 'evento=aviso_programado .*tipo=revision' 'Aviso de revisión programado' | Out-Null
  Stop-Cp 'CP05'
  # CP01: los dos modelos se ejecutaron según el cultivo elegido.
  Test-Evento 'CP01' 'evento=modelo_ejecutado .*cultivo_elegido=cana \| modelo=assets/cana.tflite' 'Cultivo caña → modelo cana.tflite' | Out-Null
  Test-Evento 'CP01' 'evento=modelo_ejecutado .*cultivo_elegido=arroz \| modelo=assets/arroz.tflite' 'Cultivo arroz → modelo arroz.tflite' | Out-Null
  Stop-Cp 'CP01'
}

function Invoke-CP08 {
  Start-Cp 'CP08' 'CP05'
  Save-Dumpsys 'CP08' 'antes_del_plazo'
  $n = (Get-NotificacionesApp).Count
  Add-Verif 'CP08' ($n -eq 0) "Sin avisos de la app publicados antes del plazo (en panel: $n)"
  $alarmas = @(Get-Content -LiteralPath (Join-Path $script:Cps['CP08'].Carpeta 'dumpsys_alarm_antes_del_plazo_app.txt') | Where-Object { $_.Trim() })
  Add-Verif 'CP08' ($alarmas.Count -gt 0) 'Alarmas de la app registradas en AlarmManager (dumpsys alarm)'
  Wait-Operador 'Ve a «Consultas»: deben verse los avisos programados con la cuenta regresiva.'
  Save-Captura 'CP08' 'aviso_programado_con_cuenta_regresiva'
  Send-Inicio
  Write-Host '  App en segundo plano. CP08 queda abierto hasta que CP07 observe la publicación.'
}

function Invoke-CP07 {
  Start-Cp 'CP07' 'CP05'
  Send-Inicio
  $linea = Get-UltimaLinea 'CP07' 'evento=revision_creada'
  $vence = Get-Campo $linea 'vence_local'
  if (-not $vence) { throw 'No encontré la revisión creada en el log (¿se hizo CP05 en esta sesión?).' }
  Write-Host "  Revisión de arroz vence (hora del teléfono): $vence"
  $base = (Get-NotificacionesApp).Count
  $limite = Get-LimiteEspera $vence 15
  $n = Wait-Notificacion $base $limite 'aviso de revisión (CP07)'
  Show-Panel
  Save-Captura 'CP07' 'panel_notificaciones' @('CP08')
  Save-Dumpsys 'CP07' 'publicado'
  Hide-Panel
  $ev = @(Get-EventosCp 'CP07' | Where-Object { $_ -match 'notification_enqueue' })
  Add-Verif 'CP07' ($n -gt 0) "Aviso de la app visible en el panel (dumpsys: $n)"
  Add-Verif 'CP07' ($ev.Count -ge 1) "Android registró notification_enqueue del paquete ($($ev.Count))"
  if ($ev.Count -ge 1) {
    $pub = $ev[0].Substring(0, 14)
    $esperado = ConvertTo-HoraLog $vence
    $retraso = Get-SegundosEntre $esperado $pub
    Add-Verif 'CP07' ($retraso -ge 0) "Publicado $pub; plazo $esperado; retraso $retraso s (alarma inexacta de Android)"
    if ($script:Cps.ContainsKey('CP08')) {
      Add-Verif 'CP08' ($retraso -ge 0) "Primera publicación ($pub) no anterior al plazo ($esperado)"
      Stop-Cp 'CP08'
    }
  } elseif ($script:Cps.ContainsKey('CP08')) { Stop-Cp 'CP08' }
  Stop-Cp 'CP07'
}

function Invoke-CP11 {
  Start-Cp 'CP11' 'CP05'
  Send-Inicio
  $linea = Get-UltimaLinea 'CP11' 'evento=aviso_programado .*tipo=inactividad'
  $vence = Get-Campo $linea 'vence_local'
  if (-not $vence) { throw 'No encontré el aviso de inactividad programado.' }
  Write-Host "  Aviso de inactividad (7 d → 7 min) vence: $vence"
  $base = (Get-NotificacionesApp).Count
  $n = Wait-Notificacion $base (Get-LimiteEspera $vence 15) 'aviso de inactividad (CP11)'
  Show-Panel
  Save-Captura 'CP11' 'panel_aviso_inactividad'
  Save-Dumpsys 'CP11' 'publicado'
  Hide-Panel
  $texto = Get-Content -LiteralPath (Join-Path $script:Cps['CP11'].Carpeta 'dumpsys_notification_publicado.txt') -Raw
  Add-Verif 'CP11' ($n -gt $base) "Nuevo aviso de la app en el panel ($base → $n)"
  Add-Verif 'CP11' ($texto -match 'Tienes revisiones pendientes en Campo CNN') 'Texto del aviso de inactividad presente en dumpsys'
  $ev = @(Get-EventosCp 'CP11' | Where-Object { $_ -match 'notification_enqueue' })
  if ($ev.Count -ge 2) {
    $pub = $ev[$ev.Count - 1].Substring(0, 14)
    $retraso = Get-SegundosEntre (ConvertTo-HoraLog $vence) $pub
    Add-Verif 'CP11' ($retraso -ge 0) "Publicado $pub; plazo $(ConvertTo-HoraLog $vence); retraso $retraso s"
  } else { Add-Verif 'CP11' $false "Eventos notification_enqueue del paquete: $($ev.Count) (se esperaban 2: revisión e inactividad)" }
  Stop-Cp 'CP11'
}

function Invoke-CP13 {
  Start-Cp 'CP13'
  Show-Panel
  Wait-Operador 'En el panel, toca el aviso «Tienes una revisión pendiente.» (no atiendas la revisión).'
  Save-Captura 'CP13' 'detalle_abierto_desde_aviso'
  Wait-Operador 'Ve a «Consultas»: la revisión sigue pendiente (vencida) y el aviso de inactividad tiene nueva fecha.'
  Save-Captura 'CP13' 'revision_sigue_pendiente'
  Save-Dumpsys 'CP13' 'tras_abrir'
  $act = Get-UltimaLinea 'CP13' 'evento=actividad_registrada'
  Add-Verif 'CP13' ([bool]$act) "Actividad registrada al abrir: $(Get-Campo $act 'estado')"
  Add-Verif 'CP13' ((Get-Campo $act 'revisiones_pendientes') -eq '1') "Revisión sigue pendiente (pendientes=$(Get-Campo $act 'revisiones_pendientes'))"
  Add-Verif 'CP13' ([bool](Get-Campo $act 'inactividad_reiniciada_hasta')) "Inactividad reiniciada hasta $(Get-Campo $act 'inactividad_reiniciada_hasta')"
  Test-Evento 'CP13' 'evento=aviso_programado .*tipo=inactividad' 'Aviso de inactividad reprogramado' | Out-Null
  Add-Verif 'CP13' (@(Get-LogCp 'CP13' | Where-Object { $_ -match 'evento=revision_atendida' }).Count -eq 0) 'Abrir no atendió la revisión'
  Stop-Cp 'CP13'
}

function Invoke-CP09 {
  Start-Cp 'CP09'
  Wait-Operador 'Abre el seguimiento de arroz (Consultas → la revisión pendiente).'
  Save-Captura 'CP09' 'antes_revision_pendiente'
  Start-Video 'CP09'
  Wait-Operador 'Toca «Atender revisión» → «Galería» → arroz_positiva_2.jpg. Espera el resultado («Piricularia»).'
  Save-Captura 'CP09' 'resultado_positivo_seguimiento'
  Wait-Operador 'Toca «Ver consultas y seguimientos» y abre el mismo seguimiento: revisión anterior atendida y una nueva pendiente.'
  Save-Captura 'CP09' 'despues_siguiente_revision'
  Stop-Video
  Test-Evento 'CP09' 'evento=revision_atendida' 'Revisión anterior atendida' | Out-Null
  Test-Evento 'CP09' 'cp=CP09,CP08 \| evento=revision_creada' 'Siguiente revisión creada en el mismo caso' | Out-Null
  Stop-Cp 'CP09'
  Write-Host '  La nueva revisión vence en 3 min: continúa con CP10 enseguida.' -ForegroundColor Yellow
}

function Invoke-CP10 {
  Start-Cp 'CP10'
  Start-Video 'CP10'
  Wait-Operador 'En el mismo seguimiento toca «Atender revisión» → «Galería» → arroz_sana.jpg. Espera «Sano».'
  Save-Captura 'CP10' 'resultado_sano_seguimiento'
  Wait-Operador 'Toca «Ver consultas y seguimientos» y abre el seguimiento: debe decir «Seguimiento cerrado» con el historial completo.'
  Save-Captura 'CP10' 'seguimiento_cerrado_historial'
  Stop-Video
  Test-Evento 'CP10' 'evento=caso_cerrado' 'Caso cerrado' | Out-Null
  Test-Evento 'CP10' 'cp=CP03,CP10 \| evento=consulta_guardada' 'Consulta sana de seguimiento guardada' | Out-Null
  Stop-Cp 'CP10'
}

function Invoke-CP14yCP12 {
  Start-Cp 'CP14' 'CP10'
  Wait-Operador 'Ve a «Consultas» y desliza hasta «Avisos registrados»: los avisos deben figurar como «Aviso cancelado».'
  Save-Captura 'CP14' 'avisos_cancelados'
  Save-Dumpsys 'CP14' 'tras_atender_todo'
  $alarmas = @(Get-Content -LiteralPath (Join-Path $script:Cps['CP14'].Carpeta 'dumpsys_alarm_tras_atender_todo_app.txt') | Where-Object { $_.Trim() })
  Add-Verif 'CP14' ($alarmas.Count -eq 0) "Sin alarmas de la app en AlarmManager (líneas: $($alarmas.Count))"
  Test-Evento 'CP14' 'evento=aviso_cancelado .*tipo=inactividad' 'Aviso de inactividad cancelado' | Out-Null
  # CP12 y el resto de CP14: esperar el plazo de inactividad sin pendientes.
  Start-Cp 'CP12'
  Send-Inicio
  $rec = Get-UltimaLinea 'CP14' 'evento=reconciliacion'
  Add-Verif 'CP12' ((Get-Campo $rec 'revisiones_pendientes') -eq '0') "Sin revisiones pendientes ($(Get-Campo $rec 'revisiones_pendientes'))"
  Add-Verif 'CP12' ((Get-Campo $rec 'inactividad_programada_para') -eq 'no_corresponde') 'El agente no programó aviso de inactividad'
  $base = (Get-NotificacionesApp).Count
  $limite = (Get-Date).AddMinutes(10)
  Write-Host '  Esperando 10 min (7 min de inactividad acelerada + margen) sin interacción…'
  $n = Wait-Notificacion $base $limite 'que NO llegue ningún aviso (CP12/CP14)'
  Show-Panel
  Save-Captura 'CP12' 'panel_sin_aviso_nuevo' @('CP14')
  Save-Dumpsys 'CP12' 'tras_espera'
  Hide-Panel
  Add-Verif 'CP12' ($n -lt 0) 'Ningún aviso nuevo de la app durante la espera'
  Add-Verif 'CP14' ($n -lt 0) 'El aviso de inactividad cancelado no se publicó'
  $nuevos = @(Get-EventosCp 'CP12' | Where-Object { $_ -match 'notification_enqueue' })
  Add-Verif 'CP12' ($nuevos.Count -eq 0) "notification_enqueue del paquete durante la espera: $($nuevos.Count)"
  Stop-Cp 'CP12'
  Stop-Cp 'CP14'
}

function Invoke-CP15 {
  Start-Cp 'CP15'
  Open-App
  Start-Video 'CP15'
  Wait-Operador 'Inicio → «Caña» → «Abrir diagnóstico» → «Galería» → cana_positiva.jpg. Espera «Roya».'
  Save-Captura 'CP15' 'resultado_cana_positivo'
  Wait-Operador 'Toca «Ver consultas y seguimientos» y desliza hasta «Avisos registrados» (un solo «Aviso agrupado»).'
  Save-Captura 'CP15' 'un_aviso_agrupado'
  Stop-Video
  Send-Inicio
  $prog = @(Get-LogCp 'CP15' | Where-Object { $_ -match 'evento=aviso_programado' })
  Add-Verif 'CP15' ($prog.Count -eq 1 -and $prog[0] -match 'tipo=grupo') "Un solo aviso programado, de tipo grupo (programados: $($prog.Count))"
  Add-Verif 'CP15' ($prog.Count -ge 1 -and $prog[0] -match 'motivos=.*revision:.*inactividad:|motivos=.*inactividad:.*revision:') 'El aviso agrupa los motivos revisión e inactividad'
  $vence = Get-Campo ($prog | Select-Object -First 1) 'vence_local'
  if (-not $vence) { throw 'No encontré el aviso agrupado en el log.' }
  Write-Host "  Aviso combinado (7 d → 7 min) vence: $vence"
  $base = (Get-NotificacionesApp).Count
  $n = Wait-Notificacion $base (Get-LimiteEspera $vence 15) 'aviso combinado (CP15)'
  Write-Host '  Espero 90 s más para comprobar que no llega un segundo aviso…'
  Start-Sleep -Seconds 90
  Show-Panel
  Save-Captura 'CP15' 'panel_un_solo_aviso'
  Save-Dumpsys 'CP15' 'publicado'
  $ev = @(Get-EventosCp 'CP15' | Where-Object { $_ -match 'notification_enqueue' })
  Add-Verif 'CP15' ($ev.Count -eq 1) "notification_enqueue del paquete tras la consulta: $($ev.Count) (se espera 1)"
  if ($ev.Count -ge 1) {
    $retraso = Get-SegundosEntre (ConvertTo-HoraLog $vence) $ev[0].Substring(0, 14)
    Add-Verif 'CP15' ($retraso -ge 0) "Publicado $($ev[0].Substring(0, 14)); plazo $(ConvertTo-HoraLog $vence); retraso $retraso s"
  }
  Wait-Operador 'Toca el aviso «Tienes una revisión pendiente.» del panel: debe abrir el seguimiento de caña.'
  Save-Captura 'CP15' 'destino_al_tocar'
  Test-Evento 'CP15' 'evento=aviso_abierto .*destino=caso:' 'El aviso abrió el seguimiento pendiente' | Out-Null
  Stop-Cp 'CP15'
}

function Invoke-CP02Camara {
  if (-not $script:Cps.ContainsKey('CP02')) { Start-Cp 'CP02' }
  Start-Video 'CP02'
  Wait-Operador '«Diagnóstico» → «Cámara» → toma una foto de una hoja → acepta. Espera el resultado.'
  Save-Captura 'CP02' 'resultado_desde_camara'
  Stop-Video
  Test-Evento 'CP02' 'evento=imagen_incorporada .*origen=galeria' 'Imagen incorporada desde galería' | Out-Null
  Test-Evento 'CP02' 'evento=imagen_incorporada .*origen=camara' 'Imagen incorporada desde cámara' | Out-Null
  Test-Evento 'CP02' 'evento=modelo_ejecutado .*origen=camara' 'Análisis de la foto de cámara' | Out-Null
  Stop-Cp 'CP02'
}

function Invoke-CP16 {
  Start-Cp 'CP16'
  Wait-Operador 'Abre «Consultas» y deja visible el resumen (Pendientes, Casos, Avisos) y el historial.'
  Save-Captura 'CP16' 'antes_de_cerrar'
  $antes = Save-BaseDatos 'CP16' 'antes'
  Invoke-Adb shell am force-stop $Paquete | Out-Null
  Start-Sleep -Seconds 2
  $vivo = ((Invoke-Adb shell pidof $Paquete) -join '').Trim()
  Add-Verif 'CP16' (-not $vivo) "Proceso detenido con force-stop (pidof: '$vivo')"
  Open-App
  Wait-Operador 'Cuando la app termine de iniciar, abre «Consultas» con la misma vista que antes.'
  Save-Captura 'CP16' 'despues_de_reabrir'
  $despues = Save-BaseDatos 'CP16' 'despues'
  $claves = 'consultas', 'consultas_positivas', 'consultas_sanas', 'casos_activos', 'casos_cerrados',
            'revisiones_pendientes', 'revisiones_atendidas', 'consultas_intento_duplicado', 'consultas_id_duplicado'
  $a = @{}; $d = @{}
  Get-Content $antes | ForEach-Object { $p = $_ -split '=', 2; if ($p.Count -eq 2) { $a[$p[0]] = $p[1] } }
  Get-Content $despues | ForEach-Object { $p = $_ -split '=', 2; if ($p.Count -eq 2) { $d[$p[0]] = $p[1] } }
  foreach ($k in $claves) {
    $va = if ($a.ContainsKey($k)) { $a[$k] } else { '?' }
    $vd = if ($d.ContainsKey($k)) { $d[$k] } else { '?' }
    Add-Verif 'CP16' ($va -eq $vd -and $va -ne '?') "$k antes=$va después=$vd"
  }
  Add-Verif 'CP16' ($d['consultas_intento_duplicado'] -eq '0' -and $d['consultas_id_duplicado'] -eq '0') 'Sin consultas duplicadas'
  Test-Evento 'CP16' 'evento=inicio_app' 'Estado recuperado de SQLite al reabrir (inicio_app)' | Out-Null
  Stop-Cp 'CP16'
}

function Invoke-CP17 {
  Start-Cp 'CP17'
  Open-App
  Start-Video 'CP17'
  Wait-Operador '«Diagnóstico» → «Galería» → Pictures/CampoCNN_CP17/cp17_jpeg_truncado.jpg (si no aparece en el álbum, usa «Explorar»/Archivos).'
  Save-Captura 'CP17' 'error_jpeg_truncado'
  Wait-Operador 'Repite con Pictures/CampoCNN_CP17/cp17_no_es_imagen.jpg.'
  Save-Captura 'CP17' 'error_no_es_imagen'
  Wait-Operador 'Abre «Consultas»: el historial no debe haber aumentado.'
  Save-Captura 'CP17' 'historial_sin_consulta_nueva'
  Stop-Video
  $err = @(Get-LogCp 'CP17' | Where-Object { $_ -match 'evento=error_archivo' })
  Add-Verif 'CP17' ($err.Count -ge 1) "Error de archivo informado ($($err.Count))"
  foreach ($e in $err) {
    $a = Get-Campo $e 'consultas_antes'; $d = Get-Campo $e 'consultas_despues'
    Add-Verif 'CP17' ($a -eq $d -and $a -ne '-') "Consultas antes=$a después=$d"
  }
  Add-Verif 'CP17' (@(Get-LogCp 'CP17' | Where-Object { $_ -match 'evento=consulta_guardada' }).Count -eq 0) 'No se guardó ningún diagnóstico'
  Stop-Cp 'CP17'
}

function Invoke-CP18 {
  Start-Cp 'CP18'
  # a) Notificaciones denegadas
  Invoke-Adb shell pm revoke $Paquete android.permission.POST_NOTIFICATIONS | Out-Null
  (Invoke-Adb shell dumpsys package $Paquete) | Select-String 'POST_NOTIFICATIONS|android.permission.CAMERA' |
    ForEach-Object { $_.Line.Trim() } | Out-File -LiteralPath (Join-Path $script:Cps['CP18'].Carpeta 'permisos_revocados.txt') -Encoding utf8
  Open-App
  Wait-Operador 'Cuando aparezca el cuadro de Android para permitir notificaciones, NO lo toques todavía y presiona Enter.'
  Save-Captura 'CP18' 'dialogo_permiso_notificaciones'
  Wait-Operador 'Toca «No permitir». Presiona Enter apenas veas el mensaje inferior de la app.'
  Save-Captura 'CP18' 'mensaje_avisos_desactivados'
  Wait-Operador 'Abre «Consultas»: los avisos deben figurar como «Permiso de notificaciones denegado».'
  Save-Captura 'CP18' 'avisos_permiso_denegado'
  Save-Dumpsys 'CP18' 'notificaciones_denegadas'
  Test-Evento 'CP18' 'evento=permiso_notificaciones .*estado=denegado' 'Permiso de notificaciones denegado registrado' | Out-Null
  Test-Evento 'CP18' 'evento=aviso_no_programado .*estado=permiso_denegado' 'Avisos registrados como no programados por permiso' | Out-Null
  Add-Verif 'CP18' (@(Get-LogCp 'CP18' | Where-Object { $_ -match 'evento=aviso_programado' }).Count -eq 0) 'Ningún aviso marcado como programado o entregado'
  # b) Cámara denegada
  Invoke-Adb shell pm revoke $Paquete android.permission.CAMERA | Out-Null
  Open-App
  Wait-Operador 'Si reaparece el cuadro de notificaciones, toca «No permitir». Luego «Diagnóstico» → «Cámara» y en el cuadro de cámara toca «No permitir». Presiona Enter cuando veas el mensaje de la app.'
  Save-Captura 'CP18' 'mensaje_permiso_camara_denegado'
  Test-Evento 'CP18' 'evento=permiso_camara_denegado' 'Permiso de cámara denegado informado' | Out-Null
  Add-Verif 'CP18' (@(Get-LogCp 'CP18' | Where-Object { $_ -match 'evento=consulta_guardada' }).Count -eq 0) 'No se registró ninguna consulta'
  Stop-Cp 'CP18'
  Invoke-Adb shell pm grant $Paquete android.permission.POST_NOTIFICATIONS | Out-Null
  Invoke-Adb shell pm grant $Paquete android.permission.CAMERA | Out-Null
  Write-Host '  Permisos restaurados.'
}

function Invoke-Integracion {
  Test-Telefono | Out-Null
  $carpeta = Join-Path $Salida 'integracion'
  New-Carpeta $carpeta
  Save-Dispositivo $carpeta
  $dispositivo = if ($script:Serial) { $script:Serial } else { ((Invoke-Adb get-serialno) -join '').Trim() }
  $patronNormal = "package:$([regex]::Escape($PaqueteNormal))(\s|$)"
  $normalAntes = ((Invoke-Adb shell pm list packages $PaqueteNormal) -join "`n") -match $patronNormal
  Push-Location $App
  try {
    # --no-uninstall es obligatorio: al terminar, flutter test desinstala el
    # paquete que calcula sin el sufijo .prueba, es decir, la app normal
    # com.example.campo_cnn con sus datos (ocurrió en el ensayo en LDPlayer).
    & flutter test integration_test/agente_cp_test.dart -d $dispositivo --dart-define=MODO_PRUEBA=true --no-uninstall 2>&1 |
      ForEach-Object { "$_" } | Tee-Object -FilePath (Join-Path $carpeta 'flutter_test_integracion.txt')
  } finally { Pop-Location }
  (Invoke-Adb logcat -d -s $Etiqueta) | Out-File -LiteralPath (Join-Path $carpeta 'logcat_CAMPO_CNN_CP.txt') -Encoding utf8
  $normalDespues = ((Invoke-Adb shell pm list packages $PaqueteNormal) -join "`n") -match $patronNormal
  if ($normalAntes -and -not $normalDespues) {
    Write-Warning "La app normal $PaqueteNormal ya no está instalada después de la prueba de integración."
  } elseif ($normalAntes) {
    Write-Host "App normal ${PaqueteNormal}: sigue instalada."
  }
}

# ------------------------------------------------------------- sesión ------

function Invoke-SesionCompleta {
  Write-Host 'Orden: CP03 (modo avión) → CP06 → CP05 → CP08 → CP07 → CP11 → CP13 → CP09 → CP10 → CP14+CP12 → CP15 → CP02 (cámara) → CP16 → CP17 → CP18'
  Write-Host 'Duración aproximada: 50–70 min (las esperas de avisos son de 3 a 15 min).'
  Write-Host 'Durante las esperas no abras la app ni bajes el panel con la app en pantalla.'
  Invoke-CP03Inicio
  Invoke-CP06
  Invoke-CP05
  Invoke-CP03Fin
  Invoke-CP08
  Invoke-CP07
  Invoke-CP11
  Invoke-CP13
  Invoke-CP09
  Invoke-CP10
  Invoke-CP14yCP12
  Invoke-CP15
  Invoke-CP02Camara
  Invoke-CP16
  Invoke-CP17
  Invoke-CP18
}

$mapa = @{
  'CP01' = { Invoke-CP06; Invoke-CP05 }   # CP01 se evidencia con ambos cultivos
  'CP02' = { Invoke-CP06; Invoke-CP02Camara }
  'CP03' = { Invoke-CP03Inicio; Invoke-CP06; Invoke-CP05; Invoke-CP03Fin }
  'CP05' = { Invoke-CP05 }
  'CP06' = { Invoke-CP06 }
  'CP07' = { Invoke-CP07 }
  'CP08' = { Invoke-CP08 }
  'CP09' = { Invoke-CP09 }
  'CP10' = { Invoke-CP10 }
  'CP11' = { Invoke-CP11 }
  'CP12' = { Invoke-CP14yCP12 }
  'CP13' = { Invoke-CP13 }
  'CP14' = { Invoke-CP14yCP12 }
  'CP15' = { Invoke-CP15 }
  'CP16' = { Invoke-CP16 }
  'CP17' = { Invoke-CP17 }
  'CP18' = { Invoke-CP18 }
}

try {
  if ($Preparar) { Invoke-Preparar }
  if ($Restaurar) { Invoke-Restaurar }
  if ($Integracion) { Invoke-Integracion }
  if ($Sesion) { Invoke-SesionCompleta }
  foreach ($c in $Cp) {
    $k = $c.ToUpperInvariant()
    if ($k -eq 'CP04') { Write-Host 'CP04 ya tiene evidencia completa en evidencia/cp04_4_samsung_pasa/. No se repite.'; continue }
    if (-not $mapa.ContainsKey($k)) { Write-Warning "CP desconocido: $c"; continue }
    & $mapa[$k]
  }
  if (-not ($Preparar -or $Restaurar -or $Integracion -or $Sesion -or $Cp)) { Get-Help $PSCommandPath -Detailed }
} finally {
  Stop-Video
  Stop-Sesion
}
