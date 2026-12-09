// Prueba de integración del agente en el teléfono (complementa, no reemplaza,
// la evidencia visual de docs/protocolo_cp_telefono.md).
//
// Ejecutar siempre con el flag de modo prueba para instalar la variante
// com.example.campo_cnn.prueba y no la aplicación normal:
//   flutter test integration_test/agente_cp_test.dart -d <id> \
//     --dart-define=MODO_PRUEBA=true
//
// Usa SQLite real del teléfono en una base temporal propia (no toca la base de
// la app) y un programador de avisos falso (no publica notificaciones). Cada
// paso deja una línea CAMPO_CNN_CP en logcat.
import 'dart:io';
import 'dart:typed_data';

import 'package:campo_cnn/avisos.dart';
import 'package:campo_cnn/bitacora_cp.dart';
import 'package:campo_cnn/domain.dart';
import 'package:campo_cnn/modo_prueba.dart';
import 'package:campo_cnn/registro.dart';
import 'package:campo_cnn/validacion_imagen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

class _Programador implements ProgramadorAvisos {
  final solicitudes = <int, (DateTime, String, String)>{};
  @override
  Future<void> iniciar(void Function(String) onTap) async {}
  @override
  Future<String?> lanzamiento() async => null;
  @override
  Future<bool?> solicitarPermiso() async => true;
  @override
  Future<bool?> permisoActual() async => true;
  @override
  Future<List<AvisoPendienteAndroid>> pendientes() async => solicitudes.entries
      .map((e) => AvisoPendienteAndroid(e.key, e.value.$2, e.value.$3))
      .toList();
  @override
  Future<void> programar(
      int id, DateTime vence, String texto, String payload) async {
    solicitudes[id] = (vence, texto, payload);
  }

  @override
  Future<void> cancelar(int id) async => solicitudes.remove(id);
}

void _marca(String cp, String resultado) => BitacoraCp.registrar(
    cps: [cp],
    evento: 'integracion_resultado',
    estado: resultado,
    datos: {'prueba': 'integration_test/agente_cp_test.dart'});

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late File foto;
  late String dbPath;
  var ahora = DateTime.now().toUtc();

  Registro abrir() => Registro(
      reloj: () => ahora,
      dbPath: dbPath,
      documentsDirectory: dir,
      escala: EscalaTiempo.prueba);

  setUpAll(() async {
    final base = await getTemporaryDirectory();
    dir = await Directory('${base.path}/agente_cp_integracion')
        .create(recursive: true);
    for (final f in dir.listSync()) {
      f.deleteSync(recursive: true);
    }
    dbPath = '${dir.path}/agente_cp.sqlite';
    foto = File('${dir.path}/foto.jpg')
      ..writeAsBytesSync(img.encodeJpg(img.Image(width: 32, height: 32)));
  });

  testWidgets('CP05, CP06, CP09, CP10, CP13 y CP16 con SQLite del teléfono',
      (tester) async {
    var registro = abrir();
    final fake = _Programador();
    final avisos = Avisos(registro, (_) {}, programador: fake);
    await avisos.iniciar();

    // CP06: sano inicial sin revisión.
    await registro.guardar(cultivo: Cultivo.arroz, origen: foto, score: 0.1);
    expect(await registro.casos(), isEmpty);
    expect(await registro.pendientes(), isEmpty);
    _marca('CP06', 'cumple');

    // CP05: positivo inicial crea caso y revisión a 3 min (72 h aceleradas).
    final inicio = ahora;
    await registro.guardar(cultivo: Cultivo.arroz, origen: foto, score: 0.9);
    final r1 = (await registro.pendientes()).single;
    expect(DateTime.parse(r1['vence_utc'] as String),
        inicio.add(const Duration(minutes: 3)));
    await avisos.reconciliar();
    expect(fake.solicitudes.length, 2);
    _marca('CP05', 'cumple');

    // CP13: abrir sin atender reinicia la inactividad y conserva la revisión.
    ahora = ahora.add(const Duration(minutes: 1));
    await registro.actividad('apertura');
    await avisos.reconciliar();
    final inactividad = await registro.numeroAviso('inactividad');
    expect(fake.solicitudes[inactividad]!.$1,
        ahora.add(const Duration(minutes: 7)));
    expect((await registro.pendientes()).single['id'], r1['id']);
    _marca('CP13', 'cumple');

    // CP16: cerrar y reabrir conserva historial y estados sin duplicar.
    final antes = await registro.conteos();
    await registro.cerrar();
    registro = abrir();
    expect(await registro.conteos(), antes);
    expect(antes['consultas_intento_duplicado'], 0);
    _marca('CP16', 'cumple');

    // CP09: revisión con foto positiva atiende la anterior y crea la siguiente.
    final avisos2 = Avisos(registro, (_) {}, programador: fake);
    await avisos2.iniciar();
    await registro.guardar(
        cultivo: Cultivo.arroz,
        origen: foto,
        score: 0.95,
        casoId: r1['caso_id'] as String,
        revisionId: r1['id'] as String);
    final r2 = (await registro.pendientes()).single;
    expect(r2['id'], isNot(r1['id']));
    expect(r2['caso_id'], r1['caso_id']);
    _marca('CP09', 'cumple');

    // CP10: revisión con foto sana cierra el caso y conserva el historial.
    await registro.guardar(
        cultivo: Cultivo.arroz,
        origen: foto,
        score: 0.05,
        casoId: r2['caso_id'] as String,
        revisionId: r2['id'] as String);
    expect(await registro.pendientes(), isEmpty);
    expect((await registro.casos()).single['estado'], 'cerrado');
    expect((await registro.consultasCaso(r1['caso_id'] as String)).length, 3);
    await avisos2.reconciliar();
    expect(fake.solicitudes, isEmpty);
    _marca('CP10', 'cumple');
    await registro.cerrar();
  });

  testWidgets('CP17: archivos dañados no producen tensor ni consulta',
      (tester) async {
    final registro = abrir();
    final antes = (await registro.conteos())['consultas'];
    final completo = img.encodeJpg(img.Image(width: 64, height: 64));
    final truncado = Uint8List.sublistView(completo, 0, completo.length ~/ 2);
    final noImagen = Uint8List.fromList('no es una imagen'.codeUnits);
    for (final bytes in [truncado, noImagen]) {
      expect(() => prepararImagenVerificada(bytes), throwsA(anything));
    }
    expect((await registro.conteos())['consultas'], antes);
    _marca('CP17', 'cumple');
    await registro.cerrar();
  });
}
