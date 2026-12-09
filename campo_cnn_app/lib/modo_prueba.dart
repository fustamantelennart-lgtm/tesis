/// Modo de prueba para observar en el teléfono los plazos del agente sin
/// esperar días reales.
///
/// Solo se activa al compilar con `--dart-define=MODO_PRUEBA=true`. Las reglas
/// del agente no cambian (72 horas en arroz, 7 días en caña, 7 días de
/// inactividad y aviso combinado): únicamente cambia la unidad de tiempo con
/// que se aplican. En modo prueba, 1 día de la regla dura 1 minuto, de modo
/// que 72 h → 3 min y 7 días → 7 min. Sin el flag la escala es real.
library;

const bool modoPrueba = bool.fromEnvironment('MODO_PRUEBA');

class EscalaTiempo {
  const EscalaTiempo._(this.divisor, this.descripcion);

  /// Cuántas veces se acorta cada plazo de la regla.
  final int divisor;
  final String descripcion;

  static const EscalaTiempo real = EscalaTiempo._(1, 'tiempo real');

  /// 1 día de la regla = 1 minuto (24 * 60 = 1440).
  static const EscalaTiempo prueba = EscalaTiempo._(1440, '1 día = 1 minuto');

  /// Escala de esta compilación.
  static const EscalaTiempo actual = modoPrueba ? prueba : real;

  bool get acelerada => divisor != 1;

  Duration aplicar(Duration regla) =>
      Duration(microseconds: regla.inMicroseconds ~/ divisor);

  /// Texto como «72 h → 3 min» para mostrar y registrar el plazo aplicado.
  String describir(Duration regla) =>
      '${duracionLegible(regla)} → ${duracionLegible(aplicar(regla))}';
}

String duracionLegible(Duration d) {
  if (d.inSeconds % 86400 == 0 && d.inDays >= 7) return '${d.inDays} d';
  if (d.inSeconds % 3600 == 0 && d.inHours > 0) return '${d.inHours} h';
  if (d.inSeconds % 60 == 0 && d.inMinutes > 0) return '${d.inMinutes} min';
  return '${d.inSeconds} s';
}
