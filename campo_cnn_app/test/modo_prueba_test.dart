import 'dart:io';

import 'package:campo_cnn/avisos.dart';
import 'package:campo_cnn/bitacora_cp.dart';
import 'package:campo_cnn/domain.dart';
import 'package:campo_cnn/modo_prueba.dart';
import 'package:campo_cnn/registro.dart';
import 'package:campo_cnn/reglas.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Programador implements ProgramadorAvisos {
  bool autorizado = true;
  final solicitudes = <int, (DateTime, String, String)>{};
  @override
  Future<void> iniciar(void Function(String) onTap) async {}
  @override
  Future<String?> lanzamiento() async => null;
  @override
  Future<bool?> solicitarPermiso() async => autorizado;
  @override
  Future<bool?> permisoActual() async => autorizado;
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final inicio = DateTime.utc(2026, 12, 1, 10);

  group('sin MODO_PRUEBA los plazos son los reales', () {
    test('la compilación de pruebas no tiene el flag activo', () {
      expect(modoPrueba, isFalse);
      expect(EscalaTiempo.actual, same(EscalaTiempo.real));
      expect(EscalaTiempo.actual.acelerada, isFalse);
    });

    test('72 h en arroz, 7 días en caña y 7 días de inactividad', () {
      expect(ReglasSeguimiento.plazo(Cultivo.arroz), const Duration(hours: 72));
      expect(ReglasSeguimiento.plazo(Cultivo.cana), const Duration(days: 7));
      expect(ReglasSeguimiento.inactividad(), const Duration(days: 7));
      expect(ReglasSeguimiento.vencer(Cultivo.arroz, inicio),
          DateTime.utc(2026, 12, 4, 10));
      expect(ReglasSeguimiento.avisoInactividad(inicio, 1),
          DateTime.utc(2026, 12, 8, 10));
      expect(Registro().escala, same(EscalaTiempo.real));
    });
  });

  group('modo prueba: 1 día de la regla = 1 minuto', () {
    test('las reglas no cambian; solo la unidad de tiempo', () {
      const e = EscalaTiempo.prueba;
      expect(ReglasSeguimiento.reglaArroz, const Duration(hours: 72));
      expect(ReglasSeguimiento.reglaCana, const Duration(days: 7));
      expect(ReglasSeguimiento.reglaInactividad, const Duration(days: 7));
      expect(ReglasSeguimiento.plazo(Cultivo.arroz, e),
          const Duration(minutes: 3));
      expect(ReglasSeguimiento.plazo(Cultivo.cana, e),
          const Duration(minutes: 7));
      expect(ReglasSeguimiento.inactividad(e), const Duration(minutes: 7));
      expect(e.describir(ReglasSeguimiento.reglaArroz), '72 h → 3 min');
      expect(e.describir(ReglasSeguimiento.reglaCana), '7 d → 7 min');
    });

    test('arroz: aviso de revisión a 3 min y de inactividad a 7 min', () async {
      final dir = await Directory.systemTemp.createTemp('campo_prueba_arroz_');
      final foto = File('${dir.path}/foto')..writeAsBytesSync([1]);
      final db = Registro(
          reloj: () => inicio,
          dbPath: '${dir.path}/db.sqlite',
          documentsDirectory: dir,
          escala: EscalaTiempo.prueba);
      await db.guardar(cultivo: Cultivo.arroz, origen: foto, score: 0.9);
      expect((await db.pendientes()).single['vence_utc'],
          inicio.add(const Duration(minutes: 3)).toIso8601String());
      final fake = _Programador();
      final avisos = Avisos(db, (_) {}, programador: fake);
      await avisos.iniciar();
      await avisos.reconciliar();
      final fechas = fake.solicitudes.values.map((v) => v.$1).toList()..sort();
      expect(fechas, [
        inicio.add(const Duration(minutes: 3)),
        inicio.add(const Duration(minutes: 7)),
      ]);
      await db.cerrar();
    });

    test('caña: revisión e inactividad coinciden en un solo aviso (CP15)',
        () async {
      final dir = await Directory.systemTemp.createTemp('campo_prueba_cana_');
      final foto = File('${dir.path}/foto')..writeAsBytesSync([2]);
      final db = Registro(
          reloj: () => inicio,
          dbPath: '${dir.path}/db.sqlite',
          documentsDirectory: dir,
          escala: EscalaTiempo.prueba);
      await db.guardar(cultivo: Cultivo.cana, origen: foto, score: 0.95);
      final fake = _Programador();
      final avisos = Avisos(db, (_) {}, programador: fake);
      await avisos.iniciar();
      await avisos.reconciliar();
      expect(fake.solicitudes.length, 1);
      final unico = fake.solicitudes.values.single;
      expect(unico.$1, inicio.add(const Duration(minutes: 7)));
      expect(unico.$3, startsWith('caso:'));
      final grupo = (await db.avisos()).single;
      expect(grupo['tipo'], 'grupo');
      final motivos = (await db.relacionesAviso(grupo['id'] as String))
          .map((r) => r['motivo'])
          .toSet();
      expect(motivos, {'revision', 'inactividad'});
      await db.cerrar();
    });
  });

  group('bitácora CAMPO_CNN_CP', () {
    final lineas = <String>[];
    setUp(() {
      lineas.clear();
      BitacoraCp.salida = lineas.add;
    });
    tearDown(() => BitacoraCp.salida = null);

    List<String> evento(String nombre) =>
        lineas.where((l) => l.contains('evento=$nombre |')).toList();

    test('formato con fecha, CP, caso, estado y sin separadores inyectados',
        () {
      final l = BitacoraCp.formatear(
          cps: const ['CP05', 'CP08'],
          evento: 'revision_creada',
          caso: 'c1',
          estado: 'pendiente',
          datos: {'texto': 'a|b\nc'},
          fecha: inicio);
      expect(l, startsWith('fecha_utc=2026-12-01T10:00:00.000Z | fecha_local='));
      expect(l, contains('cp=CP05,CP08 | evento=revision_creada | caso=c1 | '
          'estado=pendiente | modo=normal | texto=a/b c'));
    });

    test('recorrido CP05 → CP09 → CP10 → CP14 deja una línea por evento',
        () async {
      final dir = await Directory.systemTemp.createTemp('campo_bitacora_');
      final foto = File('${dir.path}/foto')..writeAsBytesSync([3]);
      var ahora = inicio;
      final db = Registro(
          reloj: () => ahora,
          dbPath: '${dir.path}/db.sqlite',
          documentsDirectory: dir,
          escala: EscalaTiempo.prueba);
      final fake = _Programador();
      final avisos = Avisos(db, (_) {}, programador: fake);
      await avisos.iniciar();
      expect(evento('permiso_notificaciones').single,
          contains('cp=CP18 | evento=permiso_notificaciones | caso=- | '
              'estado=concedido'));

      await db.guardar(cultivo: Cultivo.arroz, origen: foto, score: 0.9);
      await avisos.reconciliar();
      expect(evento('consulta_guardada').single, contains('cp=CP03,CP05'));
      expect(evento('caso_abierto'), hasLength(1));
      final creada = evento('revision_creada').single;
      expect(creada, contains('cp=CP05,CP08'));
      expect(creada, contains('regla=72 h | plazo_aplicado=3 min'));
      expect(evento('aviso_programado').map((l) => l.split(' | ')[2]).toSet(),
          {'cp=CP07,CP08', 'cp=CP11,CP13'});

      ahora = inicio.add(const Duration(minutes: 1));
      await db.actividad('apertura');
      expect(evento('actividad_registrada').single,
          contains('inactividad_reiniciada_hasta=2026-12-01T10:08:00.000Z'));

      final r1 = (await db.pendientes()).single;
      await db.guardar(
          cultivo: Cultivo.arroz,
          origen: foto,
          score: 0.95,
          casoId: r1['caso_id'] as String,
          revisionId: r1['id'] as String);
      expect(evento('consulta_guardada').last, contains('cp=CP03,CP09'));
      expect(evento('revision_atendida').single, contains('cp=CP09'));
      expect(evento('revision_creada').last, contains('cp=CP09,CP08'));

      final r2 = (await db.pendientes()).single;
      await db.guardar(
          cultivo: Cultivo.arroz,
          origen: foto,
          score: 0.1,
          casoId: r2['caso_id'] as String,
          revisionId: r2['id'] as String);
      expect(evento('consulta_guardada').last, contains('cp=CP03,CP10'));
      expect(evento('caso_cerrado').single, contains('estado=cerrado'));
      await avisos.reconciliar();
      expect(fake.solicitudes, isEmpty);
      expect(evento('aviso_cancelado'), isNotEmpty);
      expect(
          evento('aviso_cancelado')
              .any((l) => l.contains('cp=CP14,CP12') && l.contains('tipo=inactividad')),
          isTrue);
      expect(evento('reconciliacion').last,
          contains('revisiones_pendientes=0'));
      expect(evento('reconciliacion').last,
          contains('inactividad_programada_para=no_corresponde'));
      final conteos = await db.conteos();
      expect(conteos['consultas'], 3);
      expect(conteos['consultas_intento_duplicado'], 0);
      expect(conteos['casos_cerrados'], 1);
      expect(conteos['revisiones_pendientes'], 0);
      await db.cerrar();
    });

    test('sano inicial registra CP06 sin crear revisión', () async {
      final dir = await Directory.systemTemp.createTemp('campo_bitacora_sano_');
      final foto = File('${dir.path}/foto')..writeAsBytesSync([4]);
      final db = Registro(
          reloj: () => inicio,
          dbPath: '${dir.path}/db.sqlite',
          documentsDirectory: dir);
      await db.guardar(cultivo: Cultivo.cana, origen: foto, score: 0.1);
      expect(evento('consulta_guardada').single, contains('cp=CP03,CP06'));
      expect(evento('revision_creada'), isEmpty);
      expect(evento('caso_abierto'), isEmpty);
      await db.cerrar();
    });

    test('permiso denegado registra CP18 sin entrega', () async {
      final dir = await Directory.systemTemp.createTemp('campo_bitacora_perm_');
      final foto = File('${dir.path}/foto')..writeAsBytesSync([5]);
      final db = Registro(
          reloj: () => inicio,
          dbPath: '${dir.path}/db.sqlite',
          documentsDirectory: dir);
      await db.guardar(cultivo: Cultivo.arroz, origen: foto, score: 0.9);
      final fake = _Programador()..autorizado = false;
      final avisos = Avisos(db, (_) {}, programador: fake);
      await avisos.iniciar();
      await avisos.reconciliar();
      expect(evento('permiso_notificaciones').single, contains('estado=denegado'));
      expect(evento('aviso_no_programado'), hasLength(2));
      expect(evento('aviso_no_programado').first,
          contains('estado=permiso_denegado'));
      expect(evento('aviso_programado'), isEmpty);
      expect(fake.solicitudes, isEmpty);
      await db.cerrar();
    });
  });
}
