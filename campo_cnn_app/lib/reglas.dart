import 'domain.dart';
import 'modo_prueba.dart';

class ReglasSeguimiento {
  /// Reglas operativas del agente. No cambian en modo prueba.
  static const Duration reglaArroz = Duration(hours: 72);
  static const Duration reglaCana = Duration(days: 7);
  static const Duration reglaInactividad = Duration(days: 7);

  static Duration regla(Cultivo cultivo) =>
      cultivo == Cultivo.arroz ? reglaArroz : reglaCana;

  /// Plazo aplicado: la regla en la unidad de tiempo de [escala].
  static Duration plazo(Cultivo cultivo,
          [EscalaTiempo escala = EscalaTiempo.actual]) =>
      escala.aplicar(regla(cultivo));

  static Duration inactividad([EscalaTiempo escala = EscalaTiempo.actual]) =>
      escala.aplicar(reglaInactividad);

  static DateTime vencer(Cultivo cultivo, DateTime consulta,
          [EscalaTiempo escala = EscalaTiempo.actual]) =>
      consulta.toUtc().add(plazo(cultivo, escala));

  static DateTime? avisoInactividad(DateTime? ultimaActividad, int pendientes,
          [EscalaTiempo escala = EscalaTiempo.actual]) =>
      ultimaActividad == null || pendientes == 0
          ? null
          : ultimaActividad.toUtc().add(inactividad(escala));

  static bool coinciden(DateTime a, DateTime b) => a.toUtc() == b.toUtc();
}
