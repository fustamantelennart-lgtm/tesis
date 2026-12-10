"""Pruebas del generador de RESUMEN_CP.md.

Uso: py -3 -I -m unittest discover -s scripts/cp_telefono -p "test_*.py" -v
"""
import importlib.util
import tempfile
import unittest
from pathlib import Path

_spec = importlib.util.spec_from_file_location(
    'generar_resumen', Path(__file__).with_name('generar_resumen.py'))
gr = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(gr)


class GeneradorResumen(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.raiz = Path(self._tmp.name)
        self.ev = self.raiz / 'evidencia' / 'cp_telefono'
        self.ev.mkdir(parents=True)

    def tearDown(self):
        self._tmp.cleanup()

    def carpeta(self, cp, retraso=None):
        c = self.ev / cp
        c.mkdir()
        (c / f'{cp}_paso_01_x.png').write_bytes(b'png')
        (c / 'logcat_CAMPO_CNN_CP.txt').write_text('linea\n', encoding='utf-8')
        lineas = ['CPxx', '', '[OK]      algo', '[REVISAR] otra']
        if retraso is not None:
            lineas.append(f'[OK]      Publicado 12-09 18:44:30; plazo 12-09 18:43:01; retraso {retraso} s')
        (c / 'verificacion_preliminar.txt').write_text('\n'.join(lineas), encoding='utf-8')
        (c / 'dispositivo.txt').write_text(
            'fecha_pc=2026-12-10T10:00:00\nro.product.model=SM-A166M\n'
            'ro.build.version.release=15\ncommit_app=abcdef1234\n', encoding='utf-8')

    def veredictos(self, filas):
        texto = 'cp,resultado,observacion\n' + '\n'.join(','.join(f) for f in filas)
        (self.ev / 'veredictos.csv').write_text(texto, encoding='utf-8')

    def test_sin_veredictos_todo_pendiente_y_sin_porcentaje(self):
        self.carpeta('CP05')
        filas, porcentaje = gr.generar(self.ev, self.raiz)
        self.assertIsNone(porcentaje)
        self.assertTrue(all(f['resultado'] == gr.PENDIENTE for f in filas))
        resumen = (self.ev / 'RESUMEN_CP.md').read_text(encoding='utf-8')
        self.assertIn('Pendientes de revisión: 18', resumen)
        self.assertIn('no se calcula', resumen)
        self.assertIn('1 OK / 1 revisar', resumen)

    def test_ecuacion_11_con_todos_los_veredictos(self):
        for cp, *_ in gr.TABLA_IX:
            if cp != 'CP04':
                self.carpeta(cp, retraso=89 if cp in ('CP07', 'CP15') else None)
        filas = [(cp, 'Cumple', '') for cp, *_ in gr.TABLA_IX]
        filas[6] = ('CP07', 'No cumple', 'aviso no publicado')
        filas[17] = ('CP18', 'No ejecutado', '')
        self.veredictos(filas)
        _, porcentaje = gr.generar(self.ev, self.raiz)
        self.assertAlmostEqual(porcentaje, 16 / 17 * 100)
        resumen = (self.ev / 'RESUMEN_CP.md').read_text(encoding='utf-8')
        self.assertIn('16 / 17 × 100 = **94,1 %**', resumen)
        self.assertIn('No cumplieron CP07', resumen)
        self.assertIn('CP07: 89 s', resumen)
        self.assertIn('SM-A166M con Android 15', resumen)
        self.assertIn('evidencia/cp04_4_samsung_pasa/INFORME_CP04_SAMSUNG.md', resumen)
        self.assertIn('CP04 se tomó de la ejecución previa en el mismo teléfono', resumen)

    def test_otro_telefono_atribuye_cp04_al_samsung(self):
        for cp, *_ in gr.TABLA_IX:
            if cp != 'CP04':
                self.carpeta(cp)
                (self.ev / cp / 'dispositivo.txt').write_text(
                    'fecha_pc=2026-12-20T10:00:00\nro.product.model=Pixel 7\n'
                    'ro.build.version.release=14\ncommit_app=abcdef1234\n', encoding='utf-8')
        self.veredictos([(cp, 'Cumple', '') for cp, *_ in gr.TABLA_IX])
        gr.generar(self.ev, self.raiz)
        resumen = (self.ev / 'RESUMEN_CP.md').read_text(encoding='utf-8')
        self.assertIn('Pixel 7 con Android 14', resumen)
        self.assertIn('CP04 se tomó de la ejecución previa en un Samsung SM-A166M', resumen)
        self.assertNotIn('mismo teléfono', resumen)

    def test_cumple_sin_evidencia_se_rechaza(self):
        self.veredictos([('CP05', 'Cumple', '')])
        with self.assertRaises(SystemExit):
            gr.generar(self.ev, self.raiz)

    def test_resultado_no_valido_se_rechaza(self):
        self.veredictos([('CP05', 'Aprobado', '')])
        with self.assertRaises(SystemExit):
            gr.generar(self.ev, self.raiz)


if __name__ == '__main__':
    unittest.main()
