"""Conteos de la base SQLite de Campo CNN extraída del teléfono (CP16).

Uso: py -3 -I contar_sqlite.py <ruta/campo_cnn.sqlite>
Imprime una línea clave=valor por conteo. Si existe campo_cnn.sqlite-wal en
la misma carpeta, SQLite la aplica al abrir la copia.
"""
import sqlite3
import sys

CONSULTAS = {
    'consultas': 'SELECT COUNT(*) FROM consultas',
    'consultas_positivas': 'SELECT COUNT(*) FROM consultas WHERE clase = 1',
    'consultas_sanas': 'SELECT COUNT(*) FROM consultas WHERE clase = 0',
    'consultas_intento_duplicado': (
        'SELECT COUNT(*) FROM (SELECT intento_id FROM consultas '
        'WHERE intento_id IS NOT NULL GROUP BY intento_id HAVING COUNT(*) > 1)'),
    'consultas_id_duplicado': (
        'SELECT COUNT(*) FROM (SELECT id FROM consultas GROUP BY id '
        'HAVING COUNT(*) > 1)'),
    'casos_activos': "SELECT COUNT(*) FROM casos WHERE estado = 'activo'",
    'casos_cerrados': "SELECT COUNT(*) FROM casos WHERE estado = 'cerrado'",
    'revisiones_pendientes':
        "SELECT COUNT(*) FROM revisiones WHERE estado = 'pendiente'",
    'revisiones_atendidas':
        "SELECT COUNT(*) FROM revisiones WHERE estado = 'atendida'",
    'avisos': 'SELECT COUNT(*) FROM avisos',
    'avisos_relaciones': 'SELECT COUNT(*) FROM avisos_relaciones',
    'actividad': 'SELECT COUNT(*) FROM actividad',
}


def main():
    if len(sys.argv) != 2:
        sys.exit('Uso: contar_sqlite.py <campo_cnn.sqlite>')
    con = sqlite3.connect(sys.argv[1])
    try:
        print(f"version_esquema={con.execute('PRAGMA user_version').fetchone()[0]}")
        for clave, sql in CONSULTAS.items():
            print(f'{clave}={con.execute(sql).fetchone()[0]}')
        for estado, n in con.execute(
                'SELECT estado, COUNT(*) FROM avisos GROUP BY estado ORDER BY estado'):
            print(f'avisos_estado_{estado}={n}')
    finally:
        con.close()


if __name__ == '__main__':
    main()
