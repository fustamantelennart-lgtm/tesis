"""Genera evidencia/cp_telefono/RESUMEN_CP.md y tabla_trazabilidad.md.

Lee las carpetas CPxx/ que deja scripts/ejecutar_cp.ps1 y el archivo
veredictos.csv, que se completa a mano DESPUÉS de revisar la evidencia de cada
CP contra la Tabla IX:

    cp,resultado,observacion
    CP01,Cumple,Ambos modelos ejecutados según el cultivo elegido
    CP07,No cumple,El aviso no se publicó en 15 min (causa: ...)

resultado ∈ {Cumple, No cumple, No ejecutado}. Un CP sin veredicto queda
«Pendiente de revisión»: este script nunca califica un CP por su cuenta; la
verificación preliminar automática solo se resume como apoyo.

Cumplimiento funcional (ecuación 11) = cumplidos / ejecutados × 100, donde
ejecutados = Cumple + No cumple. Solo se calcula cuando no quedan CP
pendientes de revisión.

Uso: py -3 scripts/cp_telefono/generar_resumen.py [--evidencia RUTA]
"""
import argparse
import csv
import re
from pathlib import Path

TABLA_IX = [
    ('CP01', 'RF01 RF03', 'Seleccionar el cultivo y analizar una imagen',
     'Ejecutar el modelo del cultivo elegido'),
    ('CP02', 'RF02', 'Capturar una foto o seleccionarla de la galería',
     'Incorporar la imagen y permitir el análisis'),
    ('CP03', 'RF03 RF04', 'Ejecutar una consulta sin internet',
     'Obtener y registrar la clasificación localmente'),
    ('CP04', 'RF03 RF04', 'Imagen con salida de referencia registrada',
     'Categoría coincidente con el ejecutor de referencia'),
    ('CP05', 'RF04 RF05', 'Obtener un positivo',
     'Guardar la consulta y crear una revisión pendiente'),
    ('CP06', 'RF04 RF05', 'Obtener sano en una consulta inicial',
     'Guardar la consulta sin crear revisión'),
    ('CP07', 'RF06', 'Alcanzar el plazo de una revisión pendiente',
     'Emitir el recordatorio a las 72 h (arroz) o 7 días (caña)'),
    ('CP08', 'RF06', 'Revisar un caso cuyo plazo no vence',
     'Mantenerlo pendiente sin aviso anticipado'),
    ('CP09', 'RF07 RF08', 'Atender una revisión con nueva foto positiva',
     'Atender la anterior y programar la siguiente'),
    ('CP10', 'RF07 RF08', 'Atender una revisión con nueva foto sana',
     'Cerrar el seguimiento y conservar el historial'),
    ('CP11', 'RF09', '7 días sin interacción con revisiones pendientes',
     'Emitir el aviso de inactividad'),
    ('CP12', 'RF09', '7 días sin interacción y sin revisiones pendientes',
     'No emitir aviso de inactividad'),
    ('CP13', 'RF07 RF09', 'Abrir la app sin atender una revisión',
     'Reiniciar la inactividad y mantener la revisión pendiente'),
    ('CP14', 'RF09 RF10', 'Atender todas las revisiones pendientes',
     'Cancelar el aviso de inactividad'),
    ('CP15', 'RF09 RF10', 'Coincidir seguimiento e inactividad',
     'Emitir una sola notificación dirigida a los pendientes'),
    ('CP16', 'RF10 RF11', 'Cerrar y volver a abrir la app',
     'Recuperar historial y estados sin duplicaciones'),
    ('CP17', 'RF12', 'Ingresar un archivo no decodificable',
     'Informar el error sin guardar un diagnóstico válido'),
    ('CP18', 'RF12', 'Denegar un permiso necesario',
     'Informar la restricción sin registrar una entrega inexistente'),
]

CP04_EVIDENCIA = 'evidencia/cp04_4_samsung_pasa/INFORME_CP04_SAMSUNG.md'
RESULTADOS = {'Cumple', 'No cumple', 'No ejecutado'}
PENDIENTE = 'Pendiente de revisión'


def leer_clave_valor(ruta):
    datos = {}
    if ruta.exists():
        for linea in ruta.read_text(encoding='utf-8-sig', errors='replace').splitlines():
            if '=' in linea:
                k, v = linea.split('=', 1)
                datos.setdefault(k.strip(), v.strip())
    return datos


def leer_veredictos(ruta):
    veredictos = {}
    if not ruta.exists():
        return veredictos
    with ruta.open(encoding='utf-8-sig', newline='') as f:
        for fila in csv.DictReader(f):
            cp = (fila.get('cp') or '').strip().upper()
            resultado = (fila.get('resultado') or '').strip()
            if not cp:
                continue
            if resultado not in RESULTADOS:
                raise SystemExit(f'{cp}: resultado «{resultado}» no válido; usa {sorted(RESULTADOS)}')
            veredictos[cp] = (resultado, (fila.get('observacion') or '').strip())
    return veredictos


def resumir_carpeta(carpeta, raiz_repo):
    """Archivos de evidencia y verificación preliminar de una carpeta CPxx."""
    if not carpeta.is_dir():
        return None
    archivos = sorted(p for p in carpeta.rglob('*') if p.is_file())
    rel = lambda p: p.relative_to(raiz_repo).as_posix()
    verif = carpeta / 'verificacion_preliminar.txt'
    lineas = verif.read_text(encoding='utf-8-sig', errors='replace').splitlines() if verif.exists() else []
    retrasos = [int(m.group(1)) for l in lineas for m in [re.search(r'retraso (-?\d+) s', l)] if m]
    return {
        'capturas': [rel(p) for p in archivos if p.suffix == '.png'],
        'videos': [rel(p) for p in archivos if p.suffix == '.mp4'],
        'logcat': [rel(p) for p in archivos if p.name.startswith('logcat_CAMPO_CNN_CP')],
        'dumpsys': [rel(p) for p in archivos if p.name.startswith('dumpsys_')],
        'verificacion': rel(verif) if verif.exists() else None,
        'ok': sum(1 for l in lineas if l.startswith('[OK]')),
        'revisar': sum(1 for l in lineas if l.startswith('[REVISAR]')),
        'retrasos': retrasos,
        'dispositivo': leer_clave_valor(carpeta / 'dispositivo.txt'),
    }


def construir(evidencia, raiz_repo):
    veredictos = leer_veredictos(evidencia / 'veredictos.csv')
    filas = []
    for cp, rf, condicion, esperado in TABLA_IX:
        info = resumir_carpeta(evidencia / cp, raiz_repo)
        resultado, obs = veredictos.get(cp, (PENDIENTE, ''))
        if cp == 'CP04':
            enlaces = [CP04_EVIDENCIA]
        elif info:
            enlaces = info['logcat'][:1] + info['capturas'] + info['videos']
        else:
            enlaces = []
        if cp != 'CP04' and not info and resultado in ('Cumple', 'No cumple'):
            raise SystemExit(f'{cp} tiene veredicto «{resultado}» pero no hay carpeta de evidencia.')
        if cp != 'CP04' and info and resultado == 'Cumple' and not (info['capturas'] or info['logcat']):
            raise SystemExit(f'{cp} figura como Cumple sin capturas ni logcat.')
        filas.append({'cp': cp, 'rf': rf, 'condicion': condicion, 'esperado': esperado,
                      'resultado': resultado, 'observacion': obs, 'info': info, 'enlaces': enlaces})
    return filas


def condicion_prueba(filas, evidencia):
    disp = [f['info']['dispositivo'] for f in filas if f['info'] and f['info']['dispositivo']]
    fechas = sorted({d.get('fecha_pc', '')[:10] for d in disp if d.get('fecha_pc')})
    commits = sorted({d.get('commit_app', '') for d in disp if d.get('commit_app')})
    primero = disp[0] if disp else {}
    apk = leer_clave_valor(evidencia / 'apk_prueba.txt')
    return {
        'modelo': primero.get('ro.product.model', 'sin datos'),
        'fabricante': primero.get('ro.product.manufacturer', ''),
        'android': primero.get('ro.build.version.release', 'sin datos'),
        'compilacion': primero.get('ro.build.display.id', ''),
        'fechas': fechas,
        'commits': commits,
        'apk_sha256': apk.get('sha256', 'sin datos'),
    }


def ecuacion_11(filas):
    cumplidos = sum(f['resultado'] == 'Cumple' for f in filas)
    no_cumplidos = sum(f['resultado'] == 'No cumple' for f in filas)
    no_ejecutados = sum(f['resultado'] == 'No ejecutado' for f in filas)
    pendientes = sum(f['resultado'] == PENDIENTE for f in filas)
    ejecutados = cumplidos + no_cumplidos
    porcentaje = None
    if pendientes == 0 and ejecutados:
        porcentaje = cumplidos / ejecutados * 100
    return cumplidos, no_cumplidos, no_ejecutados, pendientes, ejecutados, porcentaje


def coma(x, d=1):
    return f'{x:.{d}f}'.replace('.', ',')


def generar(evidencia, raiz_repo):
    filas = construir(evidencia, raiz_repo)
    cond = condicion_prueba(filas, evidencia)
    cumplidos, no_cumplidos, no_ejecutados, pendientes, ejecutados, porcentaje = ecuacion_11(filas)
    retrasos = {f['cp']: f['info']['retrasos'] for f in filas if f['info'] and f['info']['retrasos']}

    def enlace(ruta):
        return f'[{Path(ruta).name}](../../{ruta})'

    r = ['# Resumen de CP01–CP18 en el teléfono', '']
    r += ['## Condición de la prueba', '',
          '| Elemento | Valor |', '|---|---|',
          f"| Teléfono | {cond['fabricante']} {cond['modelo']}, Android {cond['android']} {cond['compilacion']} |".replace('  ', ' '),
          f"| Fechas | {', '.join(cond['fechas']) or 'sin datos'} |",
          f"| Versión de la app (commit) | {', '.join(c[:7] for c in cond['commits']) or 'sin datos'} |",
          f"| APK de prueba (SHA-256) | `{cond['apk_sha256']}` |",
          '| Variante | `com.example.campo_cnn.prueba`, compilación debug con `--dart-define=MODO_PRUEBA=true` |',
          '| Plazos | Acelerados en modo prueba: 1 día de la regla = 1 minuto (72 h → 3 min, 7 d → 7 min, inactividad 7 d → 7 min). Las reglas del agente no cambiaron; sin el flag los plazos son 72 h, 7 d y 7 d. |',
          '| Avisos | Alarmas inexactas de Android, como en producción; la recepción se acreditó con el panel, `dumpsys notification` y `notification_enqueue`. |',
          '| CP04 | Evidencia previa en Samsung SM-A166M (18–19-11-2026), sin repetir. |', '']
    r += ['## Resultados', '',
          '| CP | RF | Resultado esperado (Tabla IX) | Evidencia en teléfono | Verificación preliminar | Resultado | Observación |',
          '|---|---|---|---|---|---|---|']
    for f in filas:
        ev = '<br>'.join(enlace(e) for e in f['enlaces']) or '—'
        pre = f"{f['info']['ok']} OK / {f['info']['revisar']} revisar" if f['info'] else '—'
        r.append(f"| {f['cp']} | {f['rf']} | {f['esperado']} | {ev} | {pre} | **{f['resultado']}** | {f['observacion']} |")
    r += ['', '## Cumplimiento funcional (ecuación 11)', '']
    r.append(f'Cumplidos: {cumplidos}. No cumplidos: {no_cumplidos}. Ejecutados (cumplidos + no cumplidos): {ejecutados}. '
              f'No ejecutados: {no_ejecutados}. Pendientes de revisión: {pendientes}.')
    r.append('')
    if porcentaje is None:
        r.append('El porcentaje no se calcula mientras haya CP pendientes de revisión o ninguno ejecutado.')
    else:
        r.append(f'Cumplimiento funcional = {cumplidos} / {ejecutados} × 100 = **{coma(porcentaje)} %**.')
    if retrasos:
        r += ['', '## Retraso observado de los avisos', '',
              'Diferencia entre el plazo acelerado y la publicación registrada por Android (`notification_enqueue`):', '']
        for cp, v in retrasos.items():
            r.append(f"- {cp}: {', '.join(f'{s} s' for s in v)}")
    r += ['', '## Párrafo para Resultados', '']
    if porcentaje is None:
        r.append('Se genera cuando todos los CP tengan veredicto.')
    else:
        todos = [s for v in retrasos.values() for s in v]
        frase_retraso = (f' Los avisos se publicaron entre {min(todos)} y {max(todos)} s después del plazo acelerado, '
                         'lo que corresponde al carácter inexacto de las alarmas de Android.') if todos else ''
        no_cumple = [f['cp'] for f in filas if f['resultado'] == 'No cumple']
        frase_falla = (f" No cumplieron {', '.join(no_cumple)}; las causas se detallan en la tabla de resultados.") if no_cumple else ''
        frase_no_ej = (f' {no_ejecutados} escenario(s) no se ejecutaron y no se incluyeron en el cálculo.') if no_ejecutados else ''
        frase_cp04 = ('CP04 se tomó de la ejecución previa en el mismo teléfono. '
                      if 'SM-A166M' in cond['modelo'] else
                      'CP04 se tomó de la ejecución previa en un Samsung SM-A166M con Android 15 (18–19-11-2026). ')
        r.append(
            f"Los casos de prueba CP01–CP03 y CP05–CP18 se ejecutaron en un teléfono {cond['modelo']} con Android {cond['android']} "
            f"({', '.join(cond['fechas'])}), con la versión {', '.join(c[:7] for c in cond['commits'])} de la aplicación. "
            f'{frase_cp04}Para observar los plazos sin esperar días reales, '
            'la aplicación se compiló en un modo de prueba que aplicó las mismas reglas con una unidad de tiempo acelerada '
            '(1 día = 1 minuto). La recepción de los avisos se verificó con el panel de notificaciones y con los registros '
            f'del sistema. Cumplieron {cumplidos} de {ejecutados} escenarios ejecutados, con un cumplimiento funcional de '
            f'{coma(porcentaje)} %.{frase_falla}{frase_no_ej}{frase_retraso} Estos resultados se obtuvieron en un solo '
            'dispositivo y con plazos acelerados; no se observaron esperas reales de 72 horas ni de siete días.')
    (evidencia / 'RESUMEN_CP.md').write_text('\n'.join(r) + '\n', encoding='utf-8')

    t = ['<!-- Tabla para docs/trazabilidad_cp.md: enlaces relativos a docs/. -->', '',
         '| CP | Evidencia en teléfono | Resultado |', '|---|---|---|']
    for f in filas:
        ev = ', '.join(f"[{Path(e).name}](../{e})" for e in f['enlaces'][:4]) or '—'
        t.append(f"| {f['cp']} | {ev} | {f['resultado']} |")
    (evidencia / 'tabla_trazabilidad.md').write_text('\n'.join(t) + '\n', encoding='utf-8')
    return filas, porcentaje


def main():
    raiz = Path(__file__).resolve().parents[2]
    ap = argparse.ArgumentParser()
    ap.add_argument('--evidencia', default=str(raiz / 'evidencia' / 'cp_telefono'))
    a = ap.parse_args()
    evidencia = Path(a.evidencia).resolve()
    if not evidencia.is_dir():
        raise SystemExit(f'No existe {evidencia}. Ejecuta antes scripts/ejecutar_cp.ps1 -Sesion.')
    filas, porcentaje = generar(evidencia, raiz)
    pend = sum(f['resultado'] == PENDIENTE for f in filas)
    print(f"RESUMEN_CP.md generado. Pendientes de revisión: {pend}. "
          f"Cumplimiento: {'sin calcular' if porcentaje is None else coma(porcentaje) + ' %'}")


if __name__ == '__main__':
    main()
