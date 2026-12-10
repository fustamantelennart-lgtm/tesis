"""Diferencias máximas de puntuación de CP04 en el Samsung, por fase y cultivo.

Solo lee la evidencia existente en evidencia/cp04_4_samsung_pasa/; no la
modifica. Sirve para citar en la tesis las cifras con su origen:

- Fase A: tensores generados en Colab introducidos directamente en los dos
  ejecutores de la app (Motor y MotorDiagnostico).
- Fase B: fotografías originales preparadas por la app (preprocesamiento
  móvil completo).

Uso: py -3 -I scripts/cp_telefono/maximos_cp04.py
"""
import json
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
CP04 = RAIZ / 'evidencia' / 'cp04_4_samsung_pasa'


def fase_a():
    archivo = next((CP04 / 'salidas_fase_a').glob('completa_tensores_*.json'))
    datos = json.loads(archivo.read_text(encoding='utf-8'))
    salida = {}
    for r in datos['resultados']:
        c = salida.setdefault(r['cultivo'], {'n': 0, 'max': 0.0, 'particion': set(),
                                             'fuera': 0, 'categoria': 0})
        c['n'] += 1
        c['particion'].add(r['particion'])
        for ejecutor in ('motor', 'motor_diagnostico'):
            e = r[ejecutor]
            c['max'] = max(c['max'], abs(e['error_abs']))
            c['fuera'] += not e['score_cumple']
            c['categoria'] += not e['categoria_coincide']
    return archivo, salida


def fase_b():
    archivo = CP04 / 'resumen_por_cultivo.json'
    datos = json.loads(archivo.read_text(encoding='utf-8-sig'))
    return archivo, {d['cultivo']: d for d in datos}


def main():
    archivo_a, a = fase_a()
    archivo_b, b = fase_b()
    print(f'Fase A (tensores de Colab): {archivo_a.relative_to(RAIZ).as_posix()}')
    for cultivo, c in a.items():
        print(f"  {cultivo}: {c['n']} imágenes ({', '.join(sorted(c['particion']))}), "
              f"diferencia máxima {c['max']:.7e}, fuera de tolerancia {c['fuera']}, "
              f"categoría distinta {c['categoria']}")
    print(f"  global: {sum(c['n'] for c in a.values())} imágenes, "
          f"diferencia máxima {max(c['max'] for c in a.values()):.7e}")
    print(f'Fase B (fotografías originales): {archivo_b.relative_to(RAIZ).as_posix()}')
    for cultivo, d in b.items():
        print(f"  {cultivo}: {d['fotografias']} imágenes, diferencia máxima "
              f"{d['score_error_max_abs']:.7e}, fuera de tolerancia {d['score_fuera_tolerancia']}, "
              f"categoría distinta {d['categoria_distinta']}")


if __name__ == '__main__':
    main()
