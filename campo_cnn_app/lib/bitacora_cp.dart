import 'dart:io';

import 'package:flutter/services.dart';

import 'modo_prueba.dart';

/// Registro de evidencia de los casos de prueba CP01–CP18.
///
/// Cada evento del agente escribe una línea en logcat con la etiqueta fija
/// [etiqueta] (canal nativo en `MainActivity.kt`) y, en modo prueba, también
/// en un archivo del almacenamiento externo propio de la app. El registro es
/// solo de observación: nunca cambia el resultado de la operación que lo
/// produce y sus fallos se ignoran.
class BitacoraCp {
  static const String etiqueta = 'CAMPO_CNN_CP';
  static const MethodChannel _canal = MethodChannel('campo_cnn/evidencia');

  /// Destino alternativo (pruebas automatizadas). Si se define, recibe cada
  /// línea y no se usa logcat.
  static void Function(String linea)? salida;

  /// Copia en archivo (modo prueba). Se asigna al iniciar la app.
  static File? archivo;

  static DateTime Function() reloj = DateTime.now;

  /// Indica si vale la pena calcular datos adicionales para el registro.
  static bool get habilitada => salida != null || Platform.isAndroid;

  static String formatear({
    required List<String> cps,
    required String evento,
    String? caso,
    String? estado,
    Map<String, Object?> datos = const {},
    DateTime? fecha,
  }) {
    final f = fecha ?? reloj();
    String limpio(Object? v) => '${v ?? '-'}'
        .replaceAll('|', '/')
        .replaceAll('\n', ' ')
        .replaceAll('\r', ' ');
    return [
      'fecha_utc=${f.toUtc().toIso8601String()}',
      'fecha_local=${f.toLocal().toIso8601String()}',
      'cp=${cps.isEmpty ? '-' : cps.join(',')}',
      'evento=$evento',
      'caso=${limpio(caso)}',
      'estado=${limpio(estado)}',
      'modo=${modoPrueba ? 'prueba' : 'normal'}',
      for (final e in datos.entries) '${e.key}=${limpio(e.value)}',
    ].join(' | ');
  }

  static void registrar({
    required List<String> cps,
    required String evento,
    String? caso,
    String? estado,
    Map<String, Object?> datos = const {},
  }) {
    final String linea;
    try {
      linea = formatear(
          cps: cps, evento: evento, caso: caso, estado: estado, datos: datos);
    } catch (_) {
      return;
    }
    final destino = salida;
    if (destino != null) {
      destino(linea);
      return;
    }
    if (!Platform.isAndroid) return;
    try {
      _canal.invokeMethod<void>('log', linea).catchError((Object _) {});
    } catch (_) {
      // Sin canal nativo (por ejemplo, en una prueba de integración aislada).
    }
    try {
      archivo?.writeAsStringSync('$linea\n', mode: FileMode.append, flush: true);
    } catch (_) {
      // La copia en archivo es auxiliar; logcat sigue siendo la fuente.
    }
  }
}
