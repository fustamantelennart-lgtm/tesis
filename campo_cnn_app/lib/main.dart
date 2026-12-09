import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'bitacora_cp.dart';
import 'mensajes.dart';
import 'modo_prueba.dart';
import 'reglas.dart';
import 'domain.dart';
import 'medicion.dart';
import 'validacion_imagen.dart';
import 'registro.dart';
import 'avisos.dart';
import 'consultas.dart';
import 'flujo.dart';
import 'diagnostico_motor.dart';

void main() => runApp(const CampoApp());

class CampoApp extends StatelessWidget {
  const CampoApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Campo CNN',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B57)),
          scaffoldBackgroundColor: const Color(0xFFF5F7F2),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFF5F7F2),
            elevation: 0,
            surfaceTintColor: Colors.transparent,
          ),
          cardTheme: const CardThemeData(
            elevation: 0,
            margin: EdgeInsets.zero,
            color: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(20))),
          ),
          navigationBarTheme: NavigationBarThemeData(
            height: 72,
            indicatorColor: const Color(0xFFD7EDE3),
            labelTextStyle: WidgetStateProperty.all(
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ),
          filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          )),
          outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          )),
        ),
        home: const Inicio(),
        builder: modoPrueba
            ? (context, child) => Banner(
                message: 'MODO PRUEBA',
                location: BannerLocation.topEnd,
                color: const Color(0xFFB42318),
                child: child ?? const SizedBox.shrink())
            : null,
      );
}

/// Franja visible en todas las pantallas cuando la app se compiló en modo
/// prueba, para que ninguna captura se confunda con el uso normal.
class FranjaModoPrueba extends StatelessWidget implements PreferredSizeWidget {
  const FranjaModoPrueba({super.key});
  @override
  Size get preferredSize => const Size.fromHeight(40);
  @override
  Widget build(BuildContext context) {
    const escala = EscalaTiempo.prueba;
    return Container(
      width: double.infinity,
      height: 40,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: const Color(0xFFB42318),
      child: Text(
        'MODO PRUEBA · plazos acelerados (${escala.descripcion}): '
        'arroz ${escala.describir(ReglasSeguimiento.reglaArroz)}, '
        'caña ${escala.describir(ReglasSeguimiento.reglaCana)}, '
        'inactividad ${escala.describir(ReglasSeguimiento.reglaInactividad)}',
        textAlign: TextAlign.center,
        maxLines: 2,
        style: const TextStyle(
            color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class Inicio extends StatefulWidget {
  const Inicio(
      {super.key,
      this.registroInicial,
      this.avisosFactory,
      this.recuperarPerdida,
      this.antesIniciar});
  final Registro? registroInicial;
  final Avisos Function(Registro, void Function(String))? avisosFactory;
  final Future<LostDataResponse> Function()? recuperarPerdida;
  final Future<void> Function()? antesIniciar;
  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> with WidgetsBindingObserver {
  final flujo = ControlFlujo();
  int pagina = 0;
  late final registro = widget.registroInicial ?? Registro();
  late final avisos = widget.avisosFactory?.call(registro, _abrirAviso) ??
      Avisos(registro, _abrirAviso);
  bool listo = false;
  bool iniciando = false;
  String? errorInicio;
  LostDataResponse? _perdidaPendiente;
  String? casoAbierto;
  SeleccionPendiente? recuperada;
  String? recuperadaRuta;
  bool avisosIniciados = false;
  void _abrirAviso(String payload) {
    BitacoraCp.registrar(
      cps: const ['CP15', 'CP13'],
      evento: 'aviso_abierto',
      caso: payload.startsWith('caso:') ? payload.substring(5) : null,
      estado: flujo.ocupado || flujo.revision != null ? 'diferido' : 'navega',
      datos: {
        'destino': payload,
        'pantalla': payload.startsWith('caso:')
            ? 'detalle_caso'
            : 'revisiones_pendientes',
      },
    );
    final destino = flujo.abrirDestino(payload);
    if (destino != null && mounted) _navegarAviso(destino);
  }

  void _navegarAviso(String payload) {
    setState(() {
      if (payload.startsWith('caso:')) {
        casoAbierto = payload.substring(5);
        pagina = 5;
      } else if (payload == 'pendientes') {
        casoAbierto = null;
        pagina = 4;
      }
    });
  }

  void _finalizarOperacion() {
    setState(() => flujo.finalizar());
    final destino = flujo.consumirDestino();
    if (destino != null) _navegarAviso(destino);
  }

  void _cancelarRevision() {
    if (flujo.cancelarRevision()) {
      setState(() {
        recuperada = null;
        recuperadaRuta = null;
      });
      final destino = flujo.consumirDestino();
      if (destino != null) _navegarAviso(destino);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _iniciar();
  }

  Future<void> _iniciar() async {
    if (iniciando) return;
    setState(() {
      iniciando = true;
      listo = false;
      errorInicio = null;
    });
    try {
      await widget.antesIniciar?.call();
      await _prepararBitacora();
      await registro.actividad('apertura');
      await registro.recuperarHuerfanos();
      final perdida = _perdidaPendiente ??=
          await (widget.recuperarPerdida?.call() ??
              ImagePicker().retrieveLostData());
      final seleccion = await registro.seleccionPendiente();
      if (perdida.isEmpty || perdida.files == null || perdida.files!.isEmpty) {
        if (seleccion != null) await registro.cerrarSeleccion(seleccion.id);
        if (perdida.exception != null && mounted) {
          _mensaje('No se pudo recuperar la fotografía: ${perdida.exception}');
        }
      } else if (seleccion != null &&
          await registro.consultaPorIntento(seleccion.id) == null) {
        if (mounted) {
          setState(() {
            recuperada = seleccion;
            recuperadaRuta = perdida.files!.first.path;
            if (seleccion.casoId != null && seleccion.revisionId != null) {
              flujo.seleccionarRevision(ContextoRevision(
                  seleccion.casoId!, seleccion.revisionId!, seleccion.cultivo));
            } else {
              flujo.cambiarCultivo(seleccion.cultivo);
            }
            pagina = 1;
          });
        }
      } else {
        if (seleccion != null) await registro.cerrarSeleccion(seleccion.id);
        if (mounted)
          _mensaje(
              'La fotografía recuperada no tiene una revisión pendiente válida.');
      }
      await avisos.iniciar();
      avisosIniciados = true;
      final resumen = await avisos.reconciliar();
      await _registrarInicio();
      if (!mounted) return;
      setState(() {
        listo = true;
        iniciando = false;
        _perdidaPendiente = null;
      });
      if (resumen.requiereAtencion && mounted) _mensaje(resumen.mensaje);
    } catch (e) {
      if (mounted) {
        setState(() {
          iniciando = false;
          errorInicio = 'No se pudo iniciar Campo CNN: $e';
        });
      }
    }
  }

  /// En modo prueba, copia la bitácora CAMPO_CNN_CP en
  /// `Android/data/<paquete>/files/evidencia_cp.log` (se extrae con adb pull).
  Future<void> _prepararBitacora() async {
    if (!modoPrueba || !Platform.isAndroid || BitacoraCp.archivo != null) {
      return;
    }
    try {
      final dir = await getExternalStorageDirectory();
      if (dir != null) BitacoraCp.archivo = File('${dir.path}/evidencia_cp.log');
    } catch (_) {/* logcat sigue disponible */}
  }

  /// Estado recuperado de SQLite al abrir (CP16) y apertura sin atender (CP13).
  Future<void> _registrarInicio() async {
    if (!BitacoraCp.habilitada) return;
    try {
      BitacoraCp.registrar(
        cps: const ['CP16', 'CP13'],
        evento: 'inicio_app',
        estado: 'estado_recuperado_sqlite',
        datos: {
          ...await registro.conteos(),
          'escala': registro.escala.descripcion,
        },
      );
    } catch (_) {/* solo registro */}
  }

  Future<void> _reanudar() async {
    if (!listo) return;
    try {
      await registro.actividad('reanudacion');
      if (avisosIniciados) {
        await avisos.refrescarPermiso();
        final resumen = await avisos.reconciliar();
        if (resumen.requiereAtencion && mounted) _mensaje(resumen.mensaje);
      }
    } catch (e) {
      if (mounted) _mensaje('No se pudieron actualizar los avisos: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reanudar();
  }

  void _mensaje(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    registro.cerrar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Row(children: [
            CircleAvatar(
                radius: 18,
                backgroundColor: Color(0xFFD7EDE3),
                child: Icon(Icons.eco_outlined, color: Color(0xFF176B57))),
            SizedBox(width: 10),
            Text('Campo CNN', style: TextStyle(fontWeight: FontWeight.w700)),
          ]),
          bottom: modoPrueba ? const FranjaModoPrueba() : null,
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 118),
                child: Chip(
                  side: BorderSide.none,
                  backgroundColor: const Color(0xFFEAF4EF),
                  label: Text(flujo.cultivo == Cultivo.cana ? 'Caña' : 'Arroz',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  avatar: const Icon(Icons.grass,
                      size: 17, color: Color(0xFF176B57)),
                ),
              ),
            )
          ],
        ),
        body: !listo
            ? Center(
                child: errorInicio == null
                    ? const Column(mainAxisSize: MainAxisSize.min, children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('Iniciando Campo CNN…')
                      ])
                    : Column(mainAxisSize: MainAxisSize.min, children: [
                        Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(errorInicio!)),
                        FilledButton(
                            onPressed: iniciando ? null : _iniciar,
                            child: const Text('Reintentar'))
                      ]))
            : SafeArea(
                child: IndexedStack(index: pagina, children: [
                PanelInicio(
                    cultivo: flujo.cultivo,
                    onCultivo: (v) {
                      if (flujo.cambiarCultivo(v)) {
                        setState(() {});
                      } else {
                        _mensaje(
                            'Termina o cancela la revisión antes de cambiar de cultivo.');
                      }
                    },
                    abrir: (n) {
                      if (!flujo.ocupado) setState(() => pagina = n);
                    }),
                Diagnostico(
                    key: ValueKey('diag_${flujo.cultivo.clave}'),
                    cultivo: flujo.cultivo,
                    registro: registro,
                    avisos: avisos,
                    contexto: flujo.revision,
                    recuperada: recuperada,
                    recuperadaRuta: recuperadaRuta,
                    onIniciar: () {
                      final ok = flujo.iniciar();
                      if (ok) setState(() {});
                      return ok;
                    },
                    onFinalizar: _finalizarOperacion,
                    onConfirmado: () => setState(() => flujo.confirmar()),
                    onCancelar: _cancelarRevision,
                    onRecuperada: () => setState(() {
                          recuperada = null;
                          recuperadaRuta = null;
                        }),
                    onGuardado: () => setState(() {
                          casoAbierto = null;
                          pagina = 4;
                        })),
                Rendimiento(
                    key: ValueKey('bench_${flujo.cultivo.clave}'),
                    cultivo: flujo.cultivo),
                const Historial(),
                Consultas(
                    registro: registro,
                    onCaso: (id) => setState(() {
                          casoAbierto = id;
                          pagina = 5;
                        })),
                CasoDetalle(
                    key: ValueKey(casoAbierto),
                    registro: registro,
                    casoId: casoAbierto,
                    onAtender: (id, caseId, crop) {
                      if (flujo.seleccionarRevision(
                          ContextoRevision(caseId, id, crop))) {
                        setState(() => pagina = 1);
                      }
                    }),
              ])),
        bottomNavigationBar: !listo
            ? null
            : NavigationBar(
                selectedIndex: pagina > 4 ? 4 : pagina,
                onDestinationSelected: (n) {
                  if (flujo.ocupado || (flujo.revision != null && n != 1)) {
                    _mensaje('Termina o cancela la revisión antes de salir.');
                    return;
                  }
                  setState(() => pagina = n);
                },
                destinations: const [
                    NavigationDestination(
                        icon: Icon(Icons.dashboard_outlined), label: 'Inicio'),
                    NavigationDestination(
                        icon: Icon(Icons.document_scanner_outlined),
                        label: 'Diagnóstico'),
                    NavigationDestination(
                        icon: Icon(Icons.speed_outlined), label: 'Medición'),
                    NavigationDestination(
                        icon: Icon(Icons.history), label: 'Historial'),
                    NavigationDestination(
                        icon: Icon(Icons.assignment_outlined),
                        label: 'Consultas'),
                  ]),
      );
}

class PanelInicio extends StatelessWidget {
  const PanelInicio(
      {super.key,
      required this.cultivo,
      required this.onCultivo,
      required this.abrir});
  final Cultivo cultivo;
  final ValueChanged<Cultivo> onCultivo;
  final ValueChanged<int> abrir;
  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(20), children: [
        Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
                color: const Color(0xFF176B57),
                borderRadius: BorderRadius.circular(24)),
            child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.eco_outlined, color: Colors.white, size: 30),
                  SizedBox(height: 12),
                  Text('Diagnóstico en campo',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 25,
                          fontWeight: FontWeight.w700)),
                  SizedBox(height: 6),
                  Text('Dos CNN locales · sin conexión · evidencia trazable',
                      style: TextStyle(color: Color(0xD9FFFFFF))),
                ])),
        const SizedBox(height: 22),
        Text('Cultivo a consultar',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        SegmentedButton<Cultivo>(segments: const [
          ButtonSegment(value: Cultivo.arroz, label: Text('Arroz')),
          ButtonSegment(value: Cultivo.cana, label: Text('Caña'))
        ], selected: {
          cultivo
        }, onSelectionChanged: (v) => onCultivo(v.first)),
        const SizedBox(height: 18),
        _tarjeta(
            context,
            Icons.image_search,
            'Consultar una fotografía',
            'Resultado local con umbral fijado en validación. Concordancia con Colab comprobada en Samsung SM-A166M (CP04, 629 imágenes de validación).',
            'Abrir diagnóstico',
            () => abrir(1)),
        const SizedBox(height: 12),
        _tarjeta(
            context,
            Icons.query_stats,
            'Medir rendimiento',
            '${cultivo.cantidadTest} fotografías de test · 20 calentamientos · CPU, 1 hilo · tiempo de inferencia por imagen.',
            'Abrir medición',
            () => abrir(2)),
        const SizedBox(height: 12),
        _tarjeta(
            context,
            Icons.folder_copy_outlined,
            'Conservar evidencia',
            'Resultados por imagen, resumen, dispositivo y archivos para la tesis.',
            'Ver historial',
            () => abrir(3)),
        const SizedBox(height: 20),
        Text(
            'Modelo ${cultivo.titulo}: ${cultivo.bytes} bytes · Float32 sin cuantización',
            style: Theme.of(context).textTheme.bodySmall),
      ]);
}

Widget _tarjeta(BuildContext c, IconData icono, String titulo,
        String descripcion, String accion, VoidCallback onTap) =>
    Card(
        child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                          padding: const EdgeInsets.all(12),
                          decoration: const BoxDecoration(
                              color: Color(0xFFEAF4EF), shape: BoxShape.circle),
                          child:
                              Icon(icono, size: 25, color: Color(0xFF176B57))),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(titulo,
                                style: Theme.of(c)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 5),
                            Text(descripcion,
                                style:
                                    const TextStyle(color: Color(0xFF52635D))),
                            const SizedBox(height: 11),
                            Text(accion,
                                style: const TextStyle(
                                    color: Color(0xFF176B57),
                                    fontWeight: FontWeight.w700)),
                          ])),
                      const Icon(Icons.chevron_right, color: Color(0xFF176B57)),
                    ]))));

class Diagnostico extends StatefulWidget {
  const Diagnostico(
      {super.key,
      required this.cultivo,
      required this.registro,
      required this.avisos,
      required this.onGuardado,
      required this.onIniciar,
      required this.onFinalizar,
      required this.onConfirmado,
      required this.onCancelar,
      required this.onRecuperada,
      this.contexto,
      this.recuperada,
      this.recuperadaRuta});
  final Cultivo cultivo;
  final Registro registro;
  final Avisos avisos;
  final ContextoRevision? contexto;
  final SeleccionPendiente? recuperada;
  final String? recuperadaRuta;
  final bool Function() onIniciar;
  final VoidCallback onFinalizar;
  final VoidCallback onConfirmado;
  final VoidCallback onCancelar;
  final VoidCallback onRecuperada;
  final VoidCallback onGuardado;
  @override
  State<Diagnostico> createState() => _DiagnosticoState();
}

class _DiagnosticoState extends State<Diagnostico> {
  File? foto;
  double? score;
  bool ocupado = false;
  String? error;
  String? consultaId;
  String? _recuperacionProcesada;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _revisarRecuperacion());
  }

  @override
  void didUpdateWidget(covariant Diagnostico oldWidget) {
    super.didUpdateWidget(oldWidget);
    final anterior = oldWidget.contexto;
    final actual = widget.contexto;
    if (!ocupado &&
        actual != null &&
        (anterior?.casoId != actual.casoId ||
            anterior?.revisionId != actual.revisionId ||
            anterior?.cultivo != actual.cultivo)) {
      foto = null;
      score = null;
      consultaId = null;
      error = null;
    }
    if (widget.recuperada != null &&
        _recuperacionProcesada != widget.recuperada?.id) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _revisarRecuperacion());
    }
  }

  void _revisarRecuperacion() {
    final selection = widget.recuperada;
    final path = widget.recuperadaRuta;
    if (!mounted ||
        selection == null ||
        path == null ||
        _recuperacionProcesada == selection.id) {
      return;
    }
    _recuperacionProcesada = selection.id;
    _usarRecuperada(File(path), selection);
  }

  Future<void> _usarRecuperada(File file, SeleccionPendiente selection) async {
    if (!widget.onIniciar()) {
      _recuperacionProcesada = null;
      return;
    }
    setState(() {
      ocupado = true;
      error = null;
      score = null;
      foto = null;
    });
    try {
      await _procesar(file, selection, 'recuperada');
    } catch (e) {
      await widget.registro.cerrarSeleccion(selection.id);
      if (mounted)
        setState(() => error = 'No se pudo recuperar la fotografía: $e');
    } finally {
      widget.onRecuperada();
      widget.onFinalizar();
      if (mounted) setState(() => ocupado = false);
    }
  }

  Future<void> _elegir(ImageSource origen) async {
    if (ocupado || !widget.onIniciar()) return;
    setState(() {
      ocupado = true;
      error = null;
      foto = null;
      score = null;
      consultaId = null;
    });
    SeleccionPendiente? seleccion;
    final nombreOrigen = origen == ImageSource.camera ? 'camara' : 'galeria';
    int? consultasAntes;
    try {
      final contexto = widget.contexto;
      seleccion = await widget.registro.prepararSeleccion(widget.cultivo,
          casoId: contexto?.casoId, revisionId: contexto?.revisionId);
      final picked = await ImagePicker().pickImage(source: origen);
      if (picked == null) {
        await widget.registro.cerrarSeleccion(seleccion.id);
        BitacoraCp.registrar(
            cps: const ['CP02'],
            evento: 'seleccion_cancelada',
            caso: contexto?.casoId,
            estado: 'sin_imagen',
            datos: {'origen': nombreOrigen, 'consulta_guardada': 'no'});
        return;
      }
      if (BitacoraCp.habilitada) {
        try {
          consultasAntes =
              (await widget.registro.conteos())['consultas'] as int?;
        } catch (_) {/* solo registro */}
      }
      BitacoraCp.registrar(
          cps: const ['CP02'],
          evento: 'imagen_incorporada',
          caso: contexto?.casoId,
          estado: 'seleccionada',
          datos: {
            'origen': nombreOrigen,
            'cultivo': widget.cultivo.clave,
            'archivo': picked.name,
            'revision': contexto?.revisionId,
          });
      await _procesar(File(picked.path), seleccion, nombreOrigen);
    } on PlatformException catch (e) {
      if (seleccion != null) {
        await widget.registro.cerrarSeleccion(seleccion.id);
      }
      final mensaje = mensajeErrorSelector(
          camara: origen == ImageSource.camera, codigo: e.code);
      BitacoraCp.registrar(
          cps: permisoDenegado(e.code) ? const ['CP18'] : const ['CP02'],
          evento: permisoDenegado(e.code)
              ? 'permiso_${nombreOrigen}_denegado'
              : 'selector_no_disponible',
          estado: 'sin_consulta',
          datos: {
            'origen': nombreOrigen,
            'codigo': e.code,
            'mensaje': mensaje,
            'consulta_guardada': 'no',
          });
      if (mounted) setState(() => error = mensaje);
    } on ImagenIlegible catch (e) {
      if (seleccion != null) {
        await widget.registro.cerrarSeleccion(seleccion.id);
      }
      int? consultasDespues;
      if (BitacoraCp.habilitada) {
        try {
          consultasDespues =
              (await widget.registro.conteos())['consultas'] as int?;
        } catch (_) {/* solo registro */}
      }
      BitacoraCp.registrar(
          cps: const ['CP17'],
          evento: 'error_archivo',
          estado: 'imagen_ilegible',
          datos: {
            'origen': nombreOrigen,
            'detalle': e.detalle,
            'mensaje': mensajeImagenIlegible,
            'consultas_antes': consultasAntes,
            'consultas_despues': consultasDespues,
            'consulta_guardada': 'no',
          });
      if (mounted) setState(() => error = mensajeImagenIlegible);
    } catch (e) {
      if (seleccion != null)
        await widget.registro.cerrarSeleccion(seleccion.id);
      if (mounted) setState(() => error = '$e');
    } finally {
      widget.onFinalizar();
      if (mounted) setState(() => ocupado = false);
    }
  }

  Future<void> _procesar(
      File selected, SeleccionPendiente seleccion, String origen) async {
    final Uint8List bytes;
    try {
      bytes = await compute(
          prepararImagenVerificada, await selected.readAsBytes());
    } catch (e) {
      // El archivo no se pudo decodificar: no hay tensor ni diagnóstico (CP17).
      throw ImagenIlegible('$e');
    }
    final cronometro = Stopwatch()..start();
    final resultado = await MotorDiagnostico.inferir(seleccion.cultivo, bytes);
    cronometro.stop();
    BitacoraCp.registrar(
        cps: const ['CP01', 'CP03'],
        evento: 'modelo_ejecutado',
        caso: seleccion.casoId,
        estado: resultado >= seleccion.cultivo.umbral ? 'positivo' : 'sano',
        datos: {
          'cultivo_elegido': seleccion.cultivo.clave,
          'modelo': seleccion.cultivo.asset,
          'modelo_sha256': seleccion.cultivo.sha,
          'score': resultado,
          'umbral': seleccion.cultivo.umbral,
          'origen': origen,
          'ejecucion': 'local_tflite_cpu',
          'ms_inferencia_con_apertura': cronometro.elapsedMilliseconds,
        });
    final id = await widget.registro.guardar(
        cultivo: seleccion.cultivo,
        origen: selected,
        score: resultado,
        casoId: seleccion.casoId,
        revisionId: seleccion.revisionId,
        intentoId: seleccion.id);
    widget.onConfirmado();
    String? avisoError;
    try {
      final resumen = await widget.avisos.reconciliar();
      if (resumen.requiereAtencion) avisoError = resumen.mensaje;
    } catch (e) {
      avisoError =
          'Consulta guardada. No se pudieron actualizar los avisos: $e';
    }
    if (mounted) {
      setState(() {
        foto = selected;
        score = resultado;
        consultaId = id;
        error = avisoError;
      });
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(20), children: [
        Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: const Color(0xFFEAF4EF),
                borderRadius: BorderRadius.circular(22)),
            child: Row(children: [
              const CircleAvatar(
                  backgroundColor: Color(0xFF176B57),
                  child: Icon(Icons.document_scanner_outlined,
                      color: Colors.white)),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('Diagnóstico · ${widget.cultivo.titulo}',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    const Text(
                        'Selecciona una fotografía para analizarla localmente.',
                        style: TextStyle(color: Color(0xFF52635D))),
                  ])),
            ])),
        if (widget.contexto != null)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Expanded(
                        child: Text(
                            'Atendiendo revisión ${widget.contexto!.revisionId} del caso ${widget.contexto!.casoId}.')),
                    TextButton(
                        onPressed: ocupado
                            ? null
                            : () {
                                setState(() {
                                  foto = null;
                                  score = null;
                                  consultaId = null;
                                  error = null;
                                });
                                widget.onCancelar();
                              },
                        child: const Text('Cancelar revisión'))
                  ]))),
        const SizedBox(height: 16),
        Wrap(spacing: 10, runSpacing: 10, children: [
          FilledButton.icon(
              onPressed: ocupado ? null : () => _elegir(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Cámara')),
          OutlinedButton.icon(
              onPressed: ocupado ? null : () => _elegir(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Galería')),
        ]),
        if (ocupado)
          const Padding(
              padding: EdgeInsets.all(18), child: LinearProgressIndicator()),
        if (foto != null)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.file(foto!, height: 250, fit: BoxFit.cover))),
        if (score != null)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            score! >= widget.cultivo.umbral
                                ? widget.cultivo.enfermedad
                                : 'Sano',
                            style: Theme.of(context).textTheme.headlineMedium),
                        const SizedBox(height: 8),
                        Text(
                            'Puntuación del modelo: ${score!.toStringAsPrecision(17)}'),
                        Text(
                            'Umbral: ${widget.cultivo.umbral.toStringAsFixed(6)}'),
                        const Text(
                            'Resultado de esta fotografía; no confirma el patógeno ni describe toda la parcela.'),
                        if (consultaId != null)
                          Text('Consulta guardada: $consultaId'),
                        if (consultaId != null)
                          TextButton(
                              onPressed: ocupado ? null : widget.onGuardado,
                              child:
                                  const Text('Ver consultas y seguimientos')),
                      ]))),
        if (error != null)
          Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFECE9),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline,
                  color: Theme.of(context).colorScheme.error),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            ]),
          ),
        const SizedBox(height: 16),
        const Card(
            child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                    'Concordancia con Colab comprobada en Samsung SM-A166M: 629 de 629 imágenes de validación con la misma categoría (CP04).'))),
      ]);
}

class Rendimiento extends StatefulWidget {
  const Rendimiento({super.key, required this.cultivo});
  final Cultivo cultivo;
  @override
  State<Rendimiento> createState() => _RendimientoState();
}

class _RendimientoState extends State<Rendimiento> {
  PaquetePrueba? paquete;
  bool ocupado = false;
  int hecho = 0;
  String? error;
  Resumen? resultado;
  File? guardado;

  Future<void> _importar() async {
    setState(() {
      error = null;
      paquete = null;
      resultado = null;
    });
    try {
      // Algunos gestores Android no reconocen el MIME de .cbm.
      final elegido = await FilePicker.platform
          .pickFiles(type: FileType.any, withData: false);
      if (elegido == null) return;
      final path = elegido.files.single.path;
      if (path == null ||
          !elegido.files.single.name.toLowerCase().endsWith('.cbm')) {
        throw StateError('Selecciona un paquete .cbm guardado en el teléfono.');
      }
      final p = await PaquetePrueba.abrir(File(path), widget.cultivo);
      if (mounted) setState(() => paquete = p);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> _medir() async {
    final p = paquete;
    if (p == null) return;
    setState(() {
      ocupado = true;
      hecho = 0;
      error = null;
      resultado = null;
      guardado = null;
    });
    try {
      final r = await Medidor.ejecutar(p, (n, _) {
        if (mounted) setState(() => hecho = n);
      });
      final f = await ArchivoResultados.guardar(r);
      if (mounted)
        setState(() {
          resultado = r;
          guardado = f;
        });
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(20), children: [
        Text('Medición · ${widget.cultivo.titulo}',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(
            'CPU · 1 hilo · $calentamientos calentamientos · ${widget.cultivo.cantidadTest} inferencias medidas'),
        const SizedBox(height: 16),
        _tarjeta(
            context,
            Icons.inventory_2_outlined,
            'Paquete de prueba',
            paquete == null
                ? 'Genera el archivo .cbm en Colab con el cuaderno incluido.'
                : '${paquete!.items.length} tensores verificados por inventario · ${paquete!.archivo.path.split('/').last}',
            'Seleccionar .cbm',
            ocupado ? () {} : _importar),
        const SizedBox(height: 10),
        FilledButton.icon(
            onPressed: paquete == null || ocupado ? null : _medir,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Iniciar medición completa')),
        if (ocupado)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 15),
              child: Column(children: [
                LinearProgressIndicator(
                    value: hecho / widget.cultivo.cantidadTest),
                Text('$hecho / ${widget.cultivo.cantidadTest} imágenes')
              ])),
        if (resultado != null)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Medición completa',
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 8),
                        Text(
                            'Media: ${resultado!.media.toStringAsFixed(3)} ms'),
                        Text(
                            'Desviación estándar: ${resultado!.desviacion.toStringAsFixed(3)} ms'),
                        Text(
                            'Mediana: ${resultado!.mediana.toStringAsFixed(3)} ms'),
                        Text(
                            'Máxima diferencia de puntuación con Colab: ${resultado!.desviacionMaxima.toStringAsExponential(2)}'),
                        const SizedBox(height: 8),
                        TextButton.icon(
                            onPressed: guardado == null
                                ? null
                                : () async {
                                    final csv =
                                        await ArchivoResultados.csv(guardado!);
                                    await Share.shareXFiles([
                                      XFile(guardado!.path),
                                      XFile(csv.path)
                                    ],
                                        text:
                                            'Medición ${widget.cultivo.titulo}');
                                  },
                            icon: const Icon(Icons.ios_share),
                            label: const Text('Exportar JSON y CSV')),
                      ]))),
        if (error != null)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)))),
        const SizedBox(height: 12),
        const Text(
            'La medición se invalida si falta una imagen, cambia un tensor o discrepa una predicción con Colab. Usa siempre el mismo teléfono y una compilación profile o release.'),
      ]);
}

class Historial extends StatefulWidget {
  const Historial({super.key});
  @override
  State<Historial> createState() => _HistorialState();
}

class _HistorialState extends State<Historial> {
  @override
  Widget build(BuildContext context) => FutureBuilder<List<File>>(
      future: ArchivoResultados.listar(),
      builder: (context, snapshot) {
        final archivos = snapshot.data ?? [];
        return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Row(children: [
                const CircleAvatar(
                    radius: 22,
                    backgroundColor: Color(0xFFEAF1FB),
                    child: Icon(Icons.query_stats_outlined,
                        color: Color(0xFF3F6FA8))),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('Mediciones',
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      const Text('Resultados de rendimiento guardados',
                          style: TextStyle(color: Color(0xFF52635D))),
                    ])),
                IconButton.filledTonal(
                    onPressed: () => setState(() {}),
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Actualizar'),
              ]),
              const SizedBox(height: 20),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                    color: const Color(0xFFEAF1FB),
                    borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  const Icon(Icons.save_alt_outlined, color: Color(0xFF3F6FA8)),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(archivos.isEmpty
                          ? 'No hay archivos de medición todavía.'
                          : '${archivos.length} archivos disponibles para exportar.')),
                ]),
              ),
              if (archivos.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 28),
                  child: Card(
                      child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 28, vertical: 32),
                          child: Column(children: [
                            const CircleAvatar(
                                radius: 30,
                                backgroundColor: Color(0xFFEAF1FB),
                                child: Icon(Icons.folder_open_outlined,
                                    size: 32, color: Color(0xFF3F6FA8))),
                            const SizedBox(height: 16),
                            Text('Aún no hay mediciones',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 7),
                            const Text(
                                'Importa un paquete .cbm desde Medición y ejecuta la prueba para generar el primer registro.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Color(0xFF52635D))),
                          ]))),
                ),
              for (final f in archivos)
                FutureBuilder<String>(
                    future: f.readAsString(),
                    builder: (context, state) {
                      if (!state.hasData)
                        return const ListTile(title: Text('Cargando…'));
                      final j = jsonDecode(state.data!) as Map<String, dynamic>;
                      return Card(
                          child: ListTile(
                        title: Text(
                            '${j['cultivo']} · ${(j['media_ms'] as num).toStringAsFixed(3)} ms'),
                        subtitle: Text(
                            '${j['fecha_utc']}\n${j['dispositivo']} · ${j['mediciones']} imágenes'),
                        isThreeLine: true,
                        trailing: IconButton(
                            icon: const Icon(Icons.ios_share),
                            onPressed: () async {
                              final csv = await ArchivoResultados.csv(f);
                              await Share.shareXFiles(
                                  [XFile(f.path), XFile(csv.path)]);
                            }),
                      ));
                    }),
            ]);
      });
}
