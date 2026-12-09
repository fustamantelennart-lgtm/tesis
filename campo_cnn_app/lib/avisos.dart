import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'bitacora_cp.dart';
import 'modo_prueba.dart';
import 'registro.dart';
import 'reglas.dart';

/// Título de las notificaciones; en modo prueba lo identifica en el panel.
const String tituloAviso = modoPrueba ? 'Campo CNN · MODO PRUEBA' : 'Campo CNN';

class AvisoPendienteAndroid {
  const AvisoPendienteAndroid(this.id, this.texto, this.payload);
  final int id;
  final String? texto;
  final String? payload;
}

abstract class ProgramadorAvisos {
  Future<void> iniciar(void Function(String) onTap);
  Future<String?> lanzamiento();
  Future<bool?> solicitarPermiso();
  Future<bool?> permisoActual();
  Future<List<AvisoPendienteAndroid>> pendientes();
  Future<void> programar(int id, DateTime vence, String texto, String payload);
  Future<void> cancelar(int id);
}

/// Programador capaz de informar qué avisos están visibles en la bandeja de
/// Android. Solo se usa para registrar evidencia; no cambia ningún estado.
abstract class ObservadorBandeja {
  Future<List<int>> activos();
}

class ProgramadorAndroid implements ProgramadorAvisos, ObservadorBandeja {
  final FlutterLocalNotificationsPlugin plugin = FlutterLocalNotificationsPlugin();

  @override
  Future<void> iniciar(void Function(String) onTap) async {
    tzdata.initializeTimeZones();
    await plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      onDidReceiveNotificationResponse: (r) {
        if (r.payload != null) onTap(r.payload!);
      });
  }

  @override
  Future<String?> lanzamiento() async {
    final details = await plugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp == true
      ? details?.notificationResponse?.payload : null;
  }

  AndroidFlutterLocalNotificationsPlugin? get android => plugin
    .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<bool?> solicitarPermiso() async => android?.requestNotificationsPermission();
  @override
  Future<bool?> permisoActual() async => android?.areNotificationsEnabled();

  @override
  Future<List<AvisoPendienteAndroid>> pendientes() async =>
    (await plugin.pendingNotificationRequests()).map((n) =>
      AvisoPendienteAndroid(n.id, n.body, n.payload)).toList();

  @override
  Future<void> programar(int id, DateTime vence, String texto, String payload) async {
    await plugin.zonedSchedule(id, tituloAviso, texto,
      tz.TZDateTime.from(vence.toUtc(), tz.UTC),
      const NotificationDetails(android: AndroidNotificationDetails(
        'seguimientos', 'Seguimientos',
        channelDescription: 'Recordatorios de revisiones pendientes')),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload);
  }

  @override
  Future<void> cancelar(int id) => plugin.cancel(id);

  @override
  Future<List<int>> activos() async =>
      (await plugin.getActiveNotifications())
          .map((n) => n.id)
          .whereType<int>()
          .toList();
}

class ResumenAvisos {
  const ResumenAvisos({this.programados = 0, this.denegados = 0,
    this.fallidos = 0, this.vencidos = 0});
  final int programados;
  final int denegados;
  final int fallidos;
  final int vencidos;
  bool get requiereAtencion => denegados > 0 || fallidos > 0 || vencidos > 0;
  String get mensaje {
    if (fallidos > 0) return 'Hay avisos que no pudieron programarse. Revisa el seguimiento.';
    if (denegados > 0) return 'Los avisos están desactivados en Ajustes de Android.';
    if (vencidos > 0) return 'Hay revisiones vencidas. Comprueba los seguimientos.';
    return '$programados avisos programados; su entrega aún no está verificada.';
  }
}

class _Deseado {
  const _Deseado(this.id, this.revisionId, this.tipo, this.vence,
    this.texto, this.payload, this.relaciones);
  final String id;
  final String? revisionId;
  final String tipo;
  final DateTime vence;
  final String texto;
  final String payload;
  final List<(String revisionId, String motivo)> relaciones;
}

class Avisos {
  Avisos(this.registro, this.abrirDestino, {ProgramadorAvisos? programador})
    : programador = programador ?? ProgramadorAndroid();
  final Registro registro;
  final void Function(String payload) abrirDestino;
  final ProgramadorAvisos programador;
  bool? permiso;
  Future<void> _cola = Future<void>.value();

  Future<void> iniciar() async {
    await programador.iniciar(abrirDestino);
    final payload = await programador.lanzamiento();
    if (payload != null) abrirDestino(payload);
    permiso = await programador.solicitarPermiso();
    _registrarPermiso('solicitud_al_iniciar');
  }

  Future<void> refrescarPermiso() async {
    final anterior = permiso;
    permiso = await programador.permisoActual();
    if (anterior != permiso) _registrarPermiso('cambio_al_reanudar');
  }

  void _registrarPermiso(String origen) {
    BitacoraCp.registrar(
      cps: const ['CP18'],
      evento: 'permiso_notificaciones',
      estado: permiso == true ? 'concedido' : 'denegado',
      datos: {'origen': origen},
    );
  }

  static List<String> _cpsAviso(String tipo, List<(String, String)> relaciones) {
    final motivos = relaciones.map((r) => r.$2).toSet();
    return switch (tipo) {
      'revision' => const ['CP07', 'CP08'],
      'inactividad' => const ['CP11', 'CP13'],
      _ => [
          'CP15',
          if (motivos.contains('revision')) 'CP07',
          if (motivos.contains('inactividad')) 'CP11',
        ],
    };
  }

  void _registrarAviso(String evento, _Deseado item, int numero,
      {String? estado, Map<String, Object?> extra = const {}}) {
    BitacoraCp.registrar(
      cps: _cpsAviso(item.tipo, item.relaciones),
      evento: evento,
      caso: item.payload.startsWith('caso:') ? item.payload.substring(5) : null,
      estado: estado,
      datos: {
        'aviso': item.id,
        'android_id': numero,
        'tipo': item.tipo,
        'vence_utc': item.vence.toUtc().toIso8601String(),
        'vence_local': item.vence.toLocal().toIso8601String(),
        'texto': item.texto,
        'destino': item.payload,
        'motivos': item.relaciones.map((r) => '${r.$2}:${r.$1}').join(','),
        ...extra,
      },
    );
  }

  Future<ResumenAvisos> reconciliar() {
    final result = _cola.then((_) => _reconciliar());
    _cola = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  List<_Deseado> _plan(List<Map<String, Object?>> revisiones, DateTime? actividad) {
    final porFecha = <String, List<Map<String, Object?>>>{};
    for (final r in revisiones) {
      final key = DateTime.parse(r['vence_utc'] as String).toUtc().toIso8601String();
      porFecha.putIfAbsent(key, () => []).add(r);
    }
    final inactividad = ReglasSeguimiento.avisoInactividad(
      actividad, revisiones.length, registro.escala);
    final inactivityKey = inactividad?.toUtc().toIso8601String();
    final motivosInactividad = <(String, String)>[
      for (final r in revisiones) (r['id'] as String, 'inactividad')];
    String destino(List<Map<String, Object?>> afectadas) {
      final casos = afectadas.map((r) => r['caso_id'] as String).toSet();
      return casos.length == 1 ? 'caso:${casos.single}' : 'pendientes';
    }
    final result = <_Deseado>[];
    for (final entry in porFecha.entries) {
      final same = entry.value;
      final vence = DateTime.parse(entry.key);
      final coincideInactividad = entry.key == inactivityKey;
      final grouped = same.length > 1 || coincideInactividad;
      if (grouped) {
        final afectadas = coincideInactividad ? revisiones : same;
        final unSoloCaso = afectadas.map((r) => r['caso_id']).toSet().length == 1;
        result.add(_Deseado('grupo:${entry.key}',
          same.length == 1 && unSoloCaso ? same.single['id'] as String : null,
          'grupo', vence,
          afectadas.length == 1 ? 'Tienes una revisión pendiente.' :
            'Tienes ${afectadas.length} revisiones pendientes.',
          destino(afectadas), [
            for (final r in same) (r['id'] as String, 'revision'),
            if (coincideInactividad) ...motivosInactividad,
          ]));
      } else {
        final r = same.single;
        result.add(_Deseado('revision:${r['id']}', r['id'] as String,
          'revision', vence, 'Tienes una revisión pendiente.',
          'caso:${r['caso_id']}', [(r['id'] as String, 'revision')]));
      }
    }
    if (inactividad != null && !porFecha.containsKey(inactivityKey)) {
      result.add(_Deseado('inactividad', null, 'inactividad', inactividad,
        'Tienes revisiones pendientes en Campo CNN.',
        destino(revisiones), motivosInactividad));
    }
    return result;
  }

  Future<ResumenAvisos> _reconciliar() async {
    final revisiones = await registro.pendientes();
    final ultimaActividad = await registro.ultimaActividad();
    final desired = _plan(revisiones, ultimaActividad);
    final now = registro.ahora().toUtc();
    final android = {for (final n in await programador.pendientes()) n.id: n};
    final Object observador = programador;
    Set<int>? enBandeja;
    if (BitacoraCp.habilitada && observador is ObservadorBandeja) {
      try {
        enBandeja = (await observador.activos()).toSet();
      } catch (_) {/* solo registro */}
    }
    final wanted = <int, _Deseado>{};
    for (final item in desired) {
      wanted[await registro.numeroAviso(item.id)] = item;
    }
    for (final old in await registro.avisos()) {
      final number = old['android_id'] as int?;
      if (!desired.any((v) => v.id == old['id']) && old['estado'] != 'cancelado') {
        if (number != null && android.containsKey(number)) {
          await programador.cancelar(number);
          android.remove(number);
        }
        await registro.estadoAviso(old['id'] as String, old['revision_id'] as String?,
          old['tipo'] as String, DateTime.parse(old['vence_utc'] as String),
          'cancelado', androidId: number);
        final tipo = old['tipo'] as String;
        BitacoraCp.registrar(
          cps: tipo == 'inactividad' ? const ['CP14', 'CP12']
            : const ['CP10', 'CP14'],
          evento: 'aviso_cancelado',
          estado: 'cancelado',
          datos: {
            'aviso': old['id'],
            'android_id': number,
            'tipo': tipo,
            'vence_utc': old['vence_utc'],
            'motivo': revisiones.isEmpty ? 'sin_revisiones_pendientes'
              : 'ya_no_corresponde',
          },
        );
      }
    }
    for (final id in android.keys.toList()) {
      if (!wanted.containsKey(id)) {
        await programador.cancelar(id);
        android.remove(id);
      }
    }
    var scheduledCount = 0, denied = 0, failed = 0, overdue = 0;
    for (final entry in wanted.entries) {
      final number = entry.key;
      final item = entry.value;
      final stored = await registro.aviso(item.id);
      if (permiso != true) {
        if (android.containsKey(number)) await programador.cancelar(number);
        await registro.estadoAviso(item.id, item.revisionId, item.tipo,
          item.vence, 'permiso_denegado', androidId: number,
          payload: item.payload, texto: item.texto,
          relaciones: item.relaciones);
        _registrarAviso('aviso_no_programado', item, number,
          estado: 'permiso_denegado',
          extra: {'cp18': 'sin_entrega_registrada'});
        denied++;
        continue;
      }
      final pending = android[number];
      if (!item.vence.isAfter(now)) {
        // An inexact Android alarm may still be queued after its due time.
        // Keep a matching request; surface the overdue review in the app.
        // If the request is absent, do not schedule a duplicate in the past.
        final matching = pending?.texto == item.texto &&
          pending?.payload == item.payload;
        final estado = matching ? 'vencido_pendiente_android'
          : 'vencido_sin_entrega_verificada';
        if (pending != null && !matching) await programador.cancelar(number);
        if (stored?['estado'] != estado ||
            stored?['vence_utc'] != item.vence.toUtc().toIso8601String() ||
            stored?['texto'] != item.texto || stored?['payload'] != item.payload ||
            stored?['revision_id'] != item.revisionId ||
            stored?['tipo'] != item.tipo) {
          await registro.estadoAviso(item.id, item.revisionId, item.tipo,
            item.vence, estado, androidId: number,
            payload: item.payload, texto: item.texto,
            relaciones: item.relaciones);
          _registrarAviso('aviso_vencido', item, number, estado: estado, extra: {
            'visible_en_bandeja': enBandeja == null ? 'no_consultado'
              : enBandeja.contains(number) ? 'si' : 'no',
          });
        } else {
          await registro.sincronizarRelacionesAviso(item.id, item.relaciones);
        }
        overdue++;
        continue;
      }
      final consistent = stored?['estado'] == 'programado' &&
        stored?['vence_utc'] == item.vence.toUtc().toIso8601String() &&
        stored?['revision_id'] == item.revisionId &&
        stored?['tipo'] == item.tipo &&
        stored?['android_id'] == number && stored?['texto'] == item.texto &&
        stored?['payload'] == item.payload && pending?.texto == item.texto &&
        pending?.payload == item.payload;
      if (consistent) {
        await registro.sincronizarRelacionesAviso(item.id, item.relaciones);
        scheduledCount++;
        continue;
      }
      if (pending != null) await programador.cancelar(number);
      await registro.estadoAviso(item.id, item.revisionId, item.tipo,
        item.vence, 'solicitado', androidId: number, payload: item.payload,
        texto: item.texto, relaciones: item.relaciones);
      try {
        await programador.programar(number, item.vence, item.texto, item.payload);
      } catch (e) {
        await registro.estadoAviso(item.id, item.revisionId, item.tipo,
          item.vence, 'fallo_programacion', error: '$e', androidId: number,
          payload: item.payload, texto: item.texto,
          relaciones: item.relaciones);
        _registrarAviso('aviso_fallo_programacion', item, number,
          estado: 'fallo_programacion', extra: {'error': '$e'});
        failed++;
        continue;
      }
      // If this write fails, the next reconciliation sees 'solicitado' and
      // cancels/recreates the Android request before recording 'programado'.
      await registro.estadoAviso(item.id, item.revisionId, item.tipo,
        item.vence, 'programado', androidId: number, payload: item.payload,
        texto: item.texto, relaciones: item.relaciones);
      _registrarAviso('aviso_programado', item, number, estado: 'programado',
        extra: {'programado_utc': now.toIso8601String()});
      scheduledCount++;
    }
    final inactividad = ReglasSeguimiento.avisoInactividad(
      ultimaActividad, revisiones.length, registro.escala);
    BitacoraCp.registrar(
      cps: revisiones.isEmpty ? const ['CP12', 'CP14'] : const ['CP08', 'CP13'],
      evento: 'reconciliacion',
      estado: permiso == true ? 'permiso_concedido' : 'permiso_denegado',
      datos: {
        'revisiones_pendientes': revisiones.length,
        'ultima_actividad_utc': ultimaActividad?.toUtc().toIso8601String(),
        'inactividad_programada_para':
          inactividad?.toUtc().toIso8601String() ?? 'no_corresponde',
        'avisos_deseados': desired.length,
        'programados': scheduledCount,
        'vencidos': overdue,
        'denegados': denied,
        'fallidos': failed,
        'en_bandeja_android': enBandeja == null ? 'no_consultado'
          : enBandeja.isEmpty ? 'ninguno' : enBandeja.join(','),
        'escala': registro.escala.descripcion,
      },
    );
    return ResumenAvisos(programados: scheduledCount, denegados: denied,
      fallidos: failed, vencidos: overdue);
  }
}
