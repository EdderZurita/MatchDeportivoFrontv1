import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'screens/admin_usuarios_screen.dart';
import 'screens/ajustes_screen.dart';
import 'screens/eliminar_cuenta_screen.dart';
import 'services/ajustes_app.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'services/api_service.dart';
import 'services/actividades_api.dart';
import 'services/chat_api.dart';
import 'services/cuenta_api.dart';
import 'services/mensajes_sin_leer.dart';
import 'widgets/cambiar_password_sheet.dart';
import 'widgets/insignia_numero.dart';
import 'utils/deporte_icono.dart';
import 'utils/regiones_chile.dart';
import 'utils/perfil_opciones.dart';
import 'screens/mapa_screen.dart';
import 'screens/mis_actividades_screen.dart';
import 'screens/crear_actividad_screen.dart';
import 'screens/recuperar_password_screen.dart';
import 'screens/amigos_screen.dart';
import 'screens/actividades_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/detalle_actividad_screen.dart';
import 'screens/suscripcion_premium_screen.dart';
import 'screens/admin_logs_screen.dart'; // RF-25: Pantalla de Auditoría

// Manejador de notificaciones cuando la app está cerrada o en segundo plano
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase (push) solo en Android/iOS. En web no hay FirebaseOptions
  // configuradas y la inicializacion rompia el arranque (pantalla en blanco).
  if (!kIsWeb) {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  }

  await AjustesApp.cargar();
  runApp(const MatchDeportivoApp());
}

class MatchDeportivoApp extends StatelessWidget {
  const MatchDeportivoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Match Deportivo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      navigatorKey: _navegador,
      // Tamaño de letra elegido en Ajustes, sobre el tamaño que ya use el teléfono.
      builder: (context, child) {
        return ValueListenableBuilder<double>(
          valueListenable: AjustesApp.escalaTexto,
          builder: (context, escala, _) {
            final datos = MediaQuery.of(context);
            final total = (datos.textScaler.scale(1) * escala).clamp(0.8, 1.8).toDouble();
            return MediaQuery(
              data: datos.copyWith(textScaler: TextScaler.linear(total)),
              child: child ?? const SizedBox.shrink(),
            );
          },
        );
      },
      home: const HomeScreen(),
    );
  }
}

final GlobalKey<NavigatorState> _navegador = GlobalKey<NavigatorState>();

/// Abre el detalle del partido al tocar un aviso (push con la app abierta, en segundo plano
/// o cerrada). El `actividad_id` viaja en los datos del push; un mensaje privado trae el
/// `amigo_id` y abre el chat con esa persona. Los demás avisos sin partido (por ejemplo de
/// amistad) no navegan.
Future<void> _abrirPartidoDesdeAviso(Map<String, dynamic> data) async {
  if ('${data['tipo']}' == 'MENSAJE_PRIVADO') return _abrirChatPrivadoDesdeAviso(data);
  final id = int.tryParse('${data['actividad_id'] ?? ''}');
  if (id == null) return;
  final actividad = await ActividadesApi.getDetalleActividad(id);
  final nav = _navegador.currentState;
  if (actividad == null || nav == null) return;
  if ('${data['tipo']}' == 'MENSAJE_ACTIVIDAD') {
    // Mensaje del chat de un partido: se abre el chat directo.
    final miUsername = await ApiService.getUsername();
    if (miUsername != null && miUsername.isNotEmpty) {
      MensajesSinLeer.marcarLeidosActividadLocal(id);
      await nav.push(MaterialPageRoute(
        builder: (_) => ChatScreen(
          titulo: '${actividad['titulo'] ?? 'Chat'}',
          deporte: '${actividad['deporte_display'] ?? actividad['deporte'] ?? ''}',
          miUsername: miUsername,
          actividadId: id,
        ),
      ));
      MensajesSinLeer.actualizar();
      return;
    }
  }
  nav.push(MaterialPageRoute(builder: (_) => DetalleActividadScreen(actividad: actividad)));
}

Future<void> _abrirChatPrivadoDesdeAviso(Map<String, dynamic> data) async {
  final amigoId = int.tryParse('${data['amigo_id'] ?? ''}');
  if (amigoId == null) return;
  final miUsername = await ApiService.getUsername();
  final nav = _navegador.currentState;
  if (miUsername == null || nav == null) return;
  final nombre = '${data['amigo_nombre'] ?? ''}'.trim();
  MensajesSinLeer.marcarLeidosLocal(amigoId);
  await nav.push(MaterialPageRoute(
    builder: (_) => ChatScreen(
      titulo: nombre.isEmpty ? 'Chat' : 'Chat con $nombre',
      miUsername: miUsername,
      amigoId: amigoId,
    ),
  ));
  MensajesSinLeer.actualizar();
}

const String _canalAvisos = 'avisos';
final FlutterLocalNotificationsPlugin _notificaciones = FlutterLocalNotificationsPlugin();
bool _notificacionesIniciadas = false;

/// Crea el canal de alta prioridad y deja listo el plugin de notificaciones del sistema.
Future<void> _iniciarNotificacionesLocales() async {
  if (_notificacionesIniciadas) return;
  await _notificaciones.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_notificacion'),
    ),
    onDidReceiveNotificationResponse: (respuesta) {
      final p = respuesta.payload;
      if (p != null && p.isNotEmpty) _abrirPartidoDesdeAviso({'actividad_id': p});
    },
  );
  await _notificaciones
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(
        const AndroidNotificationChannel(
          _canalAvisos,
          'Avisos de partidos y amigos',
          description: 'Solicitudes, confirmaciones y cambios de tus partidos',
          importance: Importance.high,
        ),
      );
  _notificacionesIniciadas = true;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  String _currentUser = '';

  // Suscripciones FCM únicas: evita que cada reconstrucción de la pantalla
  // agregue otro listener y la misma notificación salga repetida.
  static StreamSubscription<String>? _subTokenRefresh;
  static StreamSubscription<RemoteMessage>? _subMensajes;
  static String? _ultimoTokenRegistrado;
  static final Set<String> _mensajesVistos = {};
  static StreamSubscription<RemoteMessage>? _subAbierto;
  static bool _inicialProcesado = false;

  final GlobalKey<MapaScreenState> _mapaKey = GlobalKey<MapaScreenState>();
  int _misPartidosVersion = 0;
  int _listaVersion = 0;
  Timer? _timerSinLeer;

  @override
  void initState() {
    super.initState();
    ApiService.alSesionExpirada = _alExpirarSesion;
    WidgetsBinding.instance.addObserver(this);
    // Respaldo del aviso en vivo: si un push no llega, el número se corrige solo.
    _timerSinLeer = Timer.periodic(const Duration(seconds: 45), (_) => _refrescarSinLeer());
    _sincronizarUsuario();
  }

  @override
  void dispose() {
    _timerSinLeer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (ApiService.alSesionExpirada == _alExpirarSesion) ApiService.alSesionExpirada = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refrescarSinLeer();
  }

  void _refrescarSinLeer() {
    if (_currentUser.isEmpty) {
      MensajesSinLeer.limpiar();
    } else {
      MensajesSinLeer.actualizar();
    }
  }

  // El servidor respondió 401 estando con sesión: ya se borraron los datos de la sesión;
  // se vuelve a la pantalla principal como visitante y se lleva a la persona al ingreso.
  void _alExpirarSesion() {
    if (!mounted) return;
    _navegador.currentState?.popUntil((ruta) => ruta.isFirst);
    setState(() {
      _currentUser = '';
      _misPartidosVersion++;
      _listaVersion++;
      _selectedIndex = 2; // pestaña de ingreso
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(ApiService.sesionExpirada)),
    );
  }

  Future<void> _sincronizarUsuario() async {
    final user = await ApiService.getUsername();
    if (mounted) {
      setState(() {
        _currentUser = user ?? '';
      });
      if (_currentUser.isNotEmpty) {
        _configurarNotificacionesPush();
      }
      _refrescarSinLeer();
    }
  }

  // RF-17: Configuración de permisos, registro de token FCM y recepción de alertas
  Future<void> _configurarNotificacionesPush() async {
    if (kIsWeb) return; // push no disponible sin configuracion web de Firebase
    try {
      final messaging = FirebaseMessaging.instance;
      await _iniciarNotificacionesLocales();

      // Espera a que el mapa termine de pedir el permiso de ubicación: dos diálogos de
      // permisos simultáneos en Android dejan uno colgado (el mapa quedaba "cargando").
      await MapaScreenState.permisosListos.future
          .timeout(const Duration(seconds: 120), onTimeout: () {});

      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        // ignore: deprecated_member_use
        final token = await messaging.getToken();
        if (token != null && token != _ultimoTokenRegistrado) {
          await ChatApi.registrarTokenFCM(token);
          _ultimoTokenRegistrado = token;
        }

        await _subTokenRefresh?.cancel();
        await _subMensajes?.cancel();

        // ignore: deprecated_member_use
        _subTokenRefresh = messaging.onTokenRefresh.listen((nuevoToken) async {
          if (nuevoToken == _ultimoTokenRegistrado) return;
          await ChatApi.registrarTokenFCM(nuevoToken);
          _ultimoTokenRegistrado = nuevoToken;
        });

        _subMensajes = FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          final id = message.messageId;
          if (id != null && !_mensajesVistos.add(id)) return; // ya mostrado
          if ('${message.data['tipo']}'.startsWith('MENSAJE')) MensajesSinLeer.actualizar();
          final aviso = message.notification;
          if (aviso == null) return;
          // Con la app abierta el chat ya se actualiza solo cada pocos segundos: avisar cada
          // mensaje con una notificación sería ruido. En segundo plano sí llega como push.
          if ('${message.data['tipo']}'.startsWith('MENSAJE')) return;
          // Con la app abierta Android no dibuja la notificación: se muestra aquí como
          // notificación del sistema, igual que cuando la app está en segundo plano.
          _notificaciones.show(
            (id ?? '${aviso.title}${aviso.body}').hashCode & 0x7fffffff,
            aviso.title ?? 'Match Deportivo',
            aviso.body,
            const NotificationDetails(
              android: AndroidNotificationDetails(
                _canalAvisos,
                'Avisos de partidos y amigos',
                channelDescription: 'Solicitudes, confirmaciones y cambios de tus partidos',
                importance: Importance.high,
                priority: Priority.high,
              ),
            ),
            payload: '${message.data['actividad_id'] ?? ''}',
          );
        });

        // Toque sobre un push recibido con la app en segundo plano.
        await _subAbierto?.cancel();
        _subAbierto = FirebaseMessaging.onMessageOpenedApp.listen((m) => _abrirPartidoDesdeAviso(m.data));

        // Toque sobre un push que abrió la app desde cerrada (una sola vez por arranque).
        if (!_inicialProcesado) {
          _inicialProcesado = true;
          final inicial = await messaging.getInitialMessage();
          if (inicial != null) _abrirPartidoDesdeAviso(inicial.data);
        }
      }
    } catch (e) {
      debugPrint('Error configurando Firebase Messaging: $e');
    }
  }

  void _refrescarPestana(int index, bool estaLogueado) {
    if (index == 0) {
      _mapaKey.currentState?.cargarDatos();
      _mapaKey.currentState?.reintentarUbicacion();
    } else if (index == 1) {
      setState(() => _listaVersion++);
    } else if (estaLogueado && index == 2) {
      setState(() => _misPartidosVersion++);
    }
  }

  Future<void> _crearPartido(bool estaLogueado) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final token = await ApiService.getAccessToken();
    if (!mounted) return;

    if (token == null || token.isEmpty) {
      scaffoldMessenger.showSnackBar(
        const SnackBar(
          content: Text('Debes iniciar sesión para publicar una actividad.'),
          backgroundColor: AppColors.danger,
        ),
      );
      setState(() => _selectedIndex = estaLogueado ? 3 : 2);
      return;
    }

    final creada = await navigator.push(
      MaterialPageRoute(builder: (_) => const CrearActividadScreen()),
    );
    if (!mounted) return;

    if (creada == true) {
      _mapaKey.currentState?.cargarDatos();
      setState(() {
        _misPartidosVersion++;
        _listaVersion++;
      });
    }
  }

  void _irAPestana(int index, bool estaLogueado) {
    setState(() => _selectedIndex = index);
    _sincronizarUsuario();
    _refrescarPestana(index, estaLogueado);
  }

  Widget _itemNav(IconData icono, IconData iconoActivo, String texto, int index, int actual, bool estaLogueado,
      {bool conInsignia = false, bool conInsigniaPartidos = false}) {
    final bool activo = index == actual;
    final color = activo ? AppColors.primary : AppColors.muted;
    return Expanded(
      child: InkWell(
        onTap: () => _irAPestana(index, estaLogueado),
        child: Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (conInsignia || conInsigniaPartidos)
                ValueListenableBuilder<Map<int, int>>(
                  valueListenable: conInsigniaPartidos ? MensajesSinLeer.porActividad : MensajesSinLeer.porAmigo,
                  builder: (context, porAmigo, hijo) {
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(activo ? iconoActivo : icono, color: color, size: 26),
                        Positioned(top: -4, right: -12, child: InsigniaNumero(cantidad: conInsigniaPartidos ? MensajesSinLeer.totalActividades : MensajesSinLeer.total, tamano: 18)),
                      ],
                    );
                  },
                )
              else
                Icon(activo ? iconoActivo : icono, color: color, size: 26),
              const SizedBox(height: 2),
              Text(
                texto,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: activo ? FontWeight.w700 : FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _botonCrearCentral(bool estaLogueado) {
    return Expanded(
      child: Center(
        child: Transform.translate(
          offset: const Offset(0, -14),
          child: Semantics(
            button: true,
            label: 'Crear actividad',
            child: GestureDetector(
              onTap: () => _crearPartido(estaLogueado),
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 4),
                  boxShadow: const [
                    BoxShadow(color: Color(0x4D0E4A2A), blurRadius: 10, offset: Offset(0, 4)),
                  ],
                ),
                child: const Icon(Icons.add, color: Colors.white, size: 28),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _barraNavegacion(int actual, bool estaLogueado) {
    // La barra tiene alto fijo: se limita cuánto crecen sus etiquetas.
    final datos = MediaQuery.of(context);
    return MediaQuery(
      data: datos.copyWith(textScaler: datos.textScaler.clamp(maxScaleFactor: 1.15)),
      child: _barraNavegacionBase(actual, estaLogueado),
    );
  }

  Widget _barraNavegacionBase(int actual, bool estaLogueado) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: estaLogueado
                ? [
                    _itemNav(Icons.map_outlined, Icons.map, 'Mapa', 0, actual, estaLogueado),
                    _itemNav(Icons.format_list_bulleted, Icons.list_alt, 'Lista', 1, actual, estaLogueado),
                    _botonCrearCentral(estaLogueado),
                    _itemNav(Icons.event_outlined, Icons.event, 'Actividades', 2, actual, estaLogueado, conInsigniaPartidos: true),
                    _itemNav(Icons.account_circle_outlined, Icons.account_circle, 'Cuenta', 3, actual, estaLogueado, conInsignia: true),
                  ]
                : [
                    _itemNav(Icons.map_outlined, Icons.map, 'Mapa', 0, actual, estaLogueado),
                    _itemNav(Icons.format_list_bulleted, Icons.list_alt, 'Lista', 1, actual, estaLogueado),
                    _itemNav(Icons.person_outline, Icons.person, 'Iniciar sesión', 2, actual, estaLogueado),
                  ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool estaLogueado = _currentUser.isNotEmpty;

    final List<Widget> pages = estaLogueado
        ? [
      MapaScreen(key: _mapaKey),
      ActividadesScreen(
        key: ValueKey('lista_$_listaVersion'),
        conSesion: true,
      ),
      MisActividadesScreen(
        key: ValueKey('mis_partidos_$_misPartidosVersion'),
        miUsername: _currentUser,
        onExplorar: () => _irAPestana(1, true),
      ),
      LoginScreen(
        onAbrirAmigos: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => AmigosScreen(miUsername: _currentUser)),
          );
          _refrescarSinLeer();
        },
        onLoginSuccess: () {
          _sincronizarUsuario();
          setState(() {
            _misPartidosVersion++;
            _listaVersion++;
            _selectedIndex = 0;
          });
          _mapaKey.currentState?.cargarDatos();
        },
      ),
    ]
        : [
      MapaScreen(key: _mapaKey),
      ActividadesScreen(
        key: ValueKey('lista_$_listaVersion'),
      ),
      AccesoScreen(
        onLoginSuccess: () {
          _sincronizarUsuario();
          setState(() {
            _misPartidosVersion++;
            _listaVersion++;
            _selectedIndex = 0;
          });
          _mapaKey.currentState?.cargarDatos();
        },
      ),
    ];

    final int safeIndex = _selectedIndex < pages.length ? _selectedIndex : 0;

    return Scaffold(
      body: IndexedStack(
        index: safeIndex,
        children: pages,
      ),
      bottomNavigationBar: _barraNavegacion(safeIndex, estaLogueado),
    );
  }
}

// ==========================================
// PANTALLA: REGISTRO DE USUARIOS
// ==========================================
class RegistroScreen extends StatefulWidget {
  final bool embebido;
  const RegistroScreen({super.key, this.embebido = false});

  @override
  State<RegistroScreen> createState() => _RegistroScreenState();
}

class _RegistroScreenState extends State<RegistroScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _cargando = false;
  bool _ocultarPassword = true;
  bool _ocultarConfirmPassword = true;
  // Dos casillas obligatorias para registrarse: «tengo 18 años o más» y «acepto los Términos».
  bool _esMayorDeEdad = false;
  bool _errorEdad = false;
  bool _aceptaTerminos = false;
  bool _errorTerminos = false;
  String? _mensajeRespuesta;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// Una casilla con su texto; tocar cualquier parte de la fila la marca o desmarca.
  Widget _filaCasilla({
    required bool valor,
    required ValueChanged<bool> alCambiar,
    required Widget texto,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(
          value: valor,
          onChanged: (v) => alCambiar(v ?? false),
        ),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => alCambiar(!valor),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: texto,
            ),
          ),
        ),
      ],
    );
  }

  void _solicitarRegistro() {
    final formularioValido = _formKey.currentState!.validate();
    if (!_esMayorDeEdad || !_aceptaTerminos) {
      setState(() {
        _errorEdad = !_esMayorDeEdad;
        _errorTerminos = !_aceptaTerminos;
      });
    }
    if (!formularioValido || !_esMayorDeEdad || !_aceptaTerminos) return;
    FocusScope.of(context).unfocus();
    _ejecutarRegistro();
  }

  void _mostrarTerminosYCondiciones() {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.gavel_rounded, color: AppColors.primary),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Términos y Condiciones',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: const SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bienvenido a MatchDeportivo',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  Text(
                    '1. Convivencia y Respeto:\n'
                        'Al registrarte, te comprometes a fomentar un ambiente deportivo, respetuoso y seguro tanto en la cancha como en los chats de equipo.\n\n'
                        '2. Asistencia y Compromiso:\n'
                        'La confirmación de asistencia a una actividad representa un compromiso con el organizador y el resto de los participantes. Las ausencias reiteradas sin aviso previo podrán dar lugar a medidas, como limitar tu participación.\n\n'
                        '3. Datos y Geolocalización (Ley N° 21.719):\n'
                        'Tus datos de comuna y ubicación se emplean únicamente para calcular la afinidad y distancia en el motor de matchmaking. No se compartirán públicamente con fines comerciales. Tu edad y género se muestran a otros jugadores; tu fecha de nacimiento no. Indicar tu orientación sexual es opcional: solo tú la ves, salvo que decidas mostrarla, y no se usa para recomendaciones ni filtros.\n\n'
                        '4. Responsabilidad:\n'
                        'MatchDeportivo actúa exclusivamente como plataforma de encuentro y coordinación comunitaria. La participación física en recintos deportivos es de carácter voluntario y bajo responsabilidad individual.\n\n'
                        '5. Contacto y Soporte:\n'
                        'Para dudas, reportes o solicitudes sobre tus datos personales, escríbenos a matchdeportivo2000@gmail.com.\n\n'
                        '6. Edad mínima:\n'
                        'MatchDeportivo es una plataforma para personas de 18 años o más. Al crear tu cuenta declaras cumplir este requisito.\n\n'
                        '7. Chats y moderación:\n'
                        'Los mensajes de los chats se guardan por un tiempo limitado y no se revisan de forma rutinaria. Si otro usuario hace un reporte, o si hay que investigar un incumplimiento, el equipo de moderación puede revisar los mensajes involucrados. Los chats privados entre amigos tienen el mismo filtro automático de palabras de riesgo y la misma revisión ante un reporte. Al usar los chats aceptas esta revisión.',
                    style: TextStyle(fontSize: 14, height: 1.4, color: Colors.black87),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                setState(() {
                  _aceptaTerminos = true;
                  _errorTerminos = false;
                });
              },
              child: const Text('Acepto'),
            ),
          ],
        );
      },
    );
  }

  String _formatearErroresRegistro(dynamic errores) {
    if (errores is Map) {
      final List<String> mensajes = [];
      errores.forEach((campo, valor) {
        final texto = (valor is List && valor.isNotEmpty)
            ? valor.join(' ')
            : valor.toString();

        if (campo == 'username') {
          mensajes.add('• Usuario: $texto');
        } else if (campo == 'email') {
          mensajes.add('• Correo: $texto');
        } else if (campo == 'password') {
          mensajes.add('• Contraseña: $texto');
        } else if (campo == 'detail') {
          mensajes.add(texto);
        } else {
          mensajes.add('• $texto');
        }
      });
      if (mensajes.isNotEmpty) return mensajes.join('\n');
    }
    return 'No se pudo completar el registro. Revisa los datos e inténtalo de nuevo.';
  }

  Future<void> _ejecutarRegistro() async {
    setState(() {
      _cargando = true;
      _mensajeRespuesta = null;
    });

    final resultado = await ApiService.registrarUsuario({
      'username': _usernameController.text.trim(),
      'email': _emailController.text.trim(),
      'password': _passwordController.text,
    });

    if (!mounted) return;
    setState(() => _cargando = false);

    if (resultado['exito'] == true) {
      setState(() => _mensajeRespuesta = '¡Usuario registrado con éxito! Inicia sesión para continuar.');
      _usernameController.clear();
      _emailController.clear();
      _passwordController.clear();
      _confirmPasswordController.clear();
      setState(() {
        _esMayorDeEdad = false;
        _aceptaTerminos = false;
      });
    } else {
      setState(() => _mensajeRespuesta = _formatearErroresRegistro(resultado['errores']));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cuerpo = SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _usernameController,
                decoration: const InputDecoration(
                  labelText: 'Usuario *',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
                ),
                validator: (val) => val == null || val.trim().isEmpty ? 'Requerido' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _emailController,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico *',
                  prefixIcon: Icon(Icons.email_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
                ),
                keyboardType: TextInputType.emailAddress,
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Requerido';
                  if (!val.contains('@') || !val.contains('.')) return 'Ingresa un correo válido';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _passwordController,
                obscureText: _ocultarPassword,
                decoration: InputDecoration(
                  labelText: 'Contraseña (mínimo 8 caracteres) *',
                  prefixIcon: const Icon(Icons.lock_outline),
                  border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
                  suffixIcon: IconButton(
                    tooltip: _ocultarPassword ? 'Mostrar contraseña' : 'Ocultar contraseña',
                    icon: Icon(_ocultarPassword ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _ocultarPassword = !_ocultarPassword),
                  ),
                ),
                validator: (val) {
                  if (val == null || val.isEmpty) return 'Requerido';
                  if (val.length < 8) return 'Mínimo 8 caracteres';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _confirmPasswordController,
                obscureText: _ocultarConfirmPassword,
                decoration: InputDecoration(
                  labelText: 'Confirmar contraseña *',
                  prefixIcon: const Icon(Icons.lock_reset),
                  border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
                  suffixIcon: IconButton(
                    icon: Icon(_ocultarConfirmPassword ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _ocultarConfirmPassword = !_ocultarConfirmPassword),
                  ),
                ),
                validator: (val) {
                  if (val == null || val.isEmpty) return 'Requerido';
                  if (val != _passwordController.text) return 'Las contraseñas no coinciden';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _filaCasilla(
                valor: _esMayorDeEdad,
                alCambiar: (v) => setState(() {
                  _esMayorDeEdad = v;
                  if (v) _errorEdad = false;
                }),
                texto: const Text(
                  'Tengo 18 años o más',
                  style: TextStyle(fontSize: 14, height: 1.3),
                ),
              ),
              if (_errorEdad)
                const Padding(
                  padding: EdgeInsets.only(left: 12, top: 2),
                  child: Text(
                    'Debes confirmar que tienes 18 años o más para crear tu cuenta.',
                    style: TextStyle(color: AppColors.danger, fontSize: 12, height: 1.3),
                  ),
                ),
              const SizedBox(height: 4),
              _filaCasilla(
                valor: _aceptaTerminos,
                alCambiar: (v) => setState(() {
                  _aceptaTerminos = v;
                  if (v) _errorTerminos = false;
                }),
                texto: Wrap(
                  children: [
                    const Text(
                      'Acepto los ',
                      style: TextStyle(fontSize: 14, height: 1.3),
                    ),
                    GestureDetector(
                      onTap: _mostrarTerminosYCondiciones,
                      child: const Text(
                        'Términos y Condiciones',
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_errorTerminos)
                const Padding(
                  padding: EdgeInsets.only(left: 12, top: 2),
                  child: Text(
                    'Debes aceptar los Términos y Condiciones para crear tu cuenta.',
                    style: TextStyle(color: AppColors.danger, fontSize: 12, height: 1.3),
                  ),
                ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _cargando ? null : _solicitarRegistro,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(27)),
                ),
                child: _cargando
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Crear cuenta', style: TextStyle(fontSize: 16)),
              ),
              if (_mensajeRespuesta != null) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _mensajeRespuesta!.contains('éxito')
                        ? AppColors.primarySoft
                        : const Color(0xFFFBE4E2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _mensajeRespuesta!.contains('éxito')
                          ? AppColors.primaryBorder
                          : AppColors.danger,
                    ),
                  ),
                  child: Text(
                    _mensajeRespuesta!,
                    style: TextStyle(
                      color: _mensajeRespuesta!.contains('éxito')
                          ? AppColors.primaryDark
                          : AppColors.danger,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      height: 1.4,
                    ),
                    textAlign: _mensajeRespuesta!.contains('éxito')
                        ? TextAlign.center
                        : TextAlign.left,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    if (widget.embebido) return cuerpo;
    return Scaffold(
      appBar: AppBar(title: const Text('Crear cuenta')),
      body: cuerpo,
    );
  }
}

// ==========================================
// PANTALLA: ACCESO (Ingresar / Crear cuenta en una sola pantalla)
// ==========================================
class AccesoScreen extends StatefulWidget {
  final VoidCallback onLoginSuccess;
  const AccesoScreen({super.key, required this.onLoginSuccess});

  @override
  State<AccesoScreen> createState() => _AccesoScreenState();
}

class _AccesoScreenState extends State<AccesoScreen> {
  int _modo = 0; // 0 = Iniciar sesión, 1 = Crear cuenta

  Widget _pestana(String texto, int valor) {
    final bool activa = _modo == valor;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => setState(() => _modo = valor),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: activa ? AppColors.primaryDark : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Text(
            texto,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: activa ? Colors.white : AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              24,
              MediaQuery.of(context).padding.top + 20,
              24,
              24,
            ),
            decoration: const BoxDecoration(
              color: AppColors.primaryDark,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.asset(
                        'assets/icons/logo_app.png',
                        width: 64,
                        height: 64,
                        errorBuilder: (context, error, stackTrace) => const Icon(
                          Icons.sports_soccer,
                          size: 56,
                          color: AppColors.lime,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Text(
                        'Juega hoy,\ncerca de ti',
                        style: TextStyle(
                          fontSize: 30,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Encuentra o arma partidos en tu comuna.',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.line,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Row(
              children: [
                _pestana('Iniciar sesión', 0),
                _pestana('Crear cuenta', 1),
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _modo,
              children: [
                LoginScreen(
                  embebido: true,
                  onLoginSuccess: widget.onLoginSuccess,
                ),
                const RegistroScreen(embebido: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// PANTALLA: LOGIN Y GESTIÓN DE PERFIL (RF-3, RF-25)
// ==========================================
class LoginScreen extends StatefulWidget {
  final VoidCallback onLoginSuccess;
  final bool embebido;
  final VoidCallback? onAbrirAmigos;
  const LoginScreen({super.key, required this.onLoginSuccess, this.embebido = false, this.onAbrirAmigos});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const String _correoSoporte = 'matchdeportivo2000@gmail.com';
  bool _modoEdicion = false;

  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  final _biografiaController = TextEditingController();
  String _regionSeleccionada = regionPorDefecto;
  String? _comunaSeleccionada;
  String _deporteFavorito = 'Fútbol';
  String _nivelHabilidad = 'PRINCIPIANTE';
  DateTime? _fechaNacimiento;
  String? _genero;
  String? _orientacion;
  bool _orientacionVisible = false;
  String? _errorFechaPerfil;

  bool _cargando = false;
  bool _ocultarPassword = true;
  bool _cargandoPerfil = false;
  bool _guardandoPerfil = false;
  String? _mensaje;
  String? _sesionActiva;
  Map<String, dynamic>? _datosPerfil;

  final List<String> _listaDeportes = [
    'Fútbol',
    'Básquetbol',
    'Pádel',
    'Tenis',
    'Voleibol',
    'Running',
    'Otro',
  ];

  final Map<String, String> _niveles = {
    'PRINCIPIANTE': 'Principiante',
    'INTERMEDIO': 'Intermedio',
    'AVANZADO': 'Avanzado',
  };

  @override
  void initState() {
    super.initState();
    _verificarSesion();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _biografiaController.dispose();
    super.dispose();
  }

  void _copiarCorreoSoporte() {
    Clipboard.setData(const ClipboardData(text: _correoSoporte));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Correo de soporte copiado: $_correoSoporte'),
        backgroundColor: AppColors.primary,
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _escribirSoporte() async {
    final uri = Uri.parse('mailto:$_correoSoporte?subject=Ayuda%20con%20mi%20cuenta');
    bool abierto = false;
    try {
      abierto = await launchUrl(uri);
    } catch (_) {
      abierto = false;
    }
    if (!abierto && mounted) _copiarCorreoSoporte();
  }

  Future<void> _verificarSesion() async {
    final user = await ApiService.getUsername();
    if (mounted) {
      setState(() => _sesionActiva = user);
      if (user != null && user.isNotEmpty) {
        _cargarPerfil();
      }
    }
  }

  Future<void> _cargarPerfil() async {
    setState(() => _cargandoPerfil = true);
    final perfil = await CuentaApi.getMiPerfil();
    if (!mounted) return;

    if (perfil != null) {
      setState(() {
        _datosPerfil = perfil;
        _biografiaController.text = perfil['biografia'] ?? '';

        final comunaBackend = (perfil['comuna'] ?? '').toString();
        final regionBackend = regionDeComuna(comunaBackend);
        if (regionBackend != null) {
          _regionSeleccionada = regionBackend;
          _comunaSeleccionada = comunaBackend;
        } else {
          _regionSeleccionada = regionPorDefecto;
          _comunaSeleccionada = null;
        }

        final dep = perfil['deporte_favorito'] ?? '';
        if (_listaDeportes.contains(dep)) {
          _deporteFavorito = dep;
        }

        final niv = perfil['nivel_habilidad'] ?? 'PRINCIPIANTE';
        if (_niveles.containsKey(niv)) {
          _nivelHabilidad = niv;
        }
        _copiarDemografia(perfil);

        _cargandoPerfil = false;
      });
    } else {
      setState(() => _cargandoPerfil = false);
    }
  }

  Future<void> _guardarPerfil() async {
    if (_comunaSeleccionada == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Elige tu región y tu comuna.')),
      );
      return;
    }
    if (_fechaNacimiento != null && !esMayorDeEdad(_fechaNacimiento!)) {
      setState(() => _errorFechaPerfil = 'Debes tener al menos $edadMinima años');
      return;
    }
    setState(() => _guardandoPerfil = true);

    final exito = await CuentaApi.actualizarMiPerfil({
      'comuna': _comunaSeleccionada ?? '',
      'deporte_favorito': _deporteFavorito,
      'nivel_habilidad': _nivelHabilidad,
      'biografia': _biografiaController.text.trim(),
      'fecha_nacimiento': ?(_fechaNacimiento == null ? null : fechaParaApi(_fechaNacimiento!)),
      'genero': _genero,
      'orientacion': _orientacion,
      'orientacion_visible': _orientacion != null && _orientacionVisible,
    });

    if (!mounted) return;
    setState(() {
      _guardandoPerfil = false;
      if (exito) _modoEdicion = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(exito
            ? '¡Perfil deportivo actualizado con éxito!'
            : 'No se pudo actualizar el perfil. Inténtalo de nuevo.'),
        backgroundColor: exito ? AppColors.primary : Colors.red,
      ),
    );

    if (exito) _cargarPerfil();
  }

  void _cancelarEdicion() {
    setState(() {
      _modoEdicion = false;
      if (_datosPerfil != null) {
        _biografiaController.text = _datosPerfil!['biografia'] ?? '';
        final comunaBackend = (_datosPerfil!['comuna'] ?? '').toString();
        final regionBackend = regionDeComuna(comunaBackend);
        if (regionBackend != null) {
          _regionSeleccionada = regionBackend;
          _comunaSeleccionada = comunaBackend;
        }
        final dep = _datosPerfil!['deporte_favorito'] ?? '';
        if (_listaDeportes.contains(dep)) {
          _deporteFavorito = dep;
        }
        final niv = _datosPerfil!['nivel_habilidad'] ?? 'PRINCIPIANTE';
        if (_niveles.containsKey(niv)) {
          _nivelHabilidad = niv;
        }
        _copiarDemografia(_datosPerfil!);
      }
    });
  }

  void _copiarDemografia(Map<String, dynamic> perfil) {
    _fechaNacimiento = fechaDesdeApi(perfil['fecha_nacimiento']);
    final gen = perfil['genero']?.toString();
    _genero = generos.containsKey(gen) ? gen : null;
    final ori = perfil['orientacion']?.toString();
    _orientacion = orientaciones.containsKey(ori) ? ori : null;
    _orientacionVisible = _orientacion != null && perfil['orientacion_visible'] == true;
    _errorFechaPerfil = null;
  }

  Future<void> _hacerLogin() async {
    setState(() {
      _cargando = true;
      _mensaje = null;
    });

    final user = _usernameController.text.trim();
    final pass = _passwordController.text;
    final exito = await ApiService.login(user, pass);

    setState(() {
      _cargando = false;
      if (exito) {
        _mensaje = '¡Inicio de sesión exitoso!';
        _sesionActiva = user;
        _modoEdicion = false;
        widget.onLoginSuccess();
        _cargarPerfil();
      } else {
        _mensaje = ApiService.ultimoError ?? 'Usuario o contraseña incorrectos.';
      }
    });
  }

  Future<void> _eliminarCuenta() async {
    final eliminada = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const EliminarCuentaScreen()),
    );
    if (eliminada != true || !mounted) return;
    await _cerrarSesion();
    if (!mounted) return;
    setState(() => _mensaje = 'Tu cuenta fue eliminada.');
  }

  Future<void> _cerrarSesion() async {
    await ApiService.cerrarSesion();
    setState(() {
      _sesionActiva = null;
      _datosPerfil = null;
      _modoEdicion = false;
      _mensaje = 'Sesión cerrada.';
    });
    widget.onLoginSuccess();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embebido && _sesionActiva == null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: _buildLoginView(),
      );
    }
    return PopScope(
      canPop: !(_sesionActiva != null && _modoEdicion),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_guardandoPerfil) _cancelarEdicion();
      },
      child: Scaffold(
      appBar: AppBar(
        leading: (_sesionActiva != null && _modoEdicion)
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Volver',
                onPressed: _guardandoPerfil ? null : _cancelarEdicion,
              )
            : null,
        title: Text(_sesionActiva != null
            ? (_modoEdicion ? 'Editar perfil' : 'Mi perfil')
            : 'Iniciar Sesión'),
        actions: [
          if (_sesionActiva != null && !_modoEdicion)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Recargar perfil',
              onPressed: _cargarPerfil,
            ),
          if (!_modoEdicion)
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Ajustes',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AjustesScreen()),
              ),
            ),
        ],
      ),
      body: (_sesionActiva != null && _modoEdicion)
          ? Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20.0),
                    child: _buildFormularioEdicion(),
                  ),
                ),
                _barraAccionesEdicion(),
              ],
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20.0),
              child: _sesionActiva != null ? _buildVistaLectura() : _buildLoginView(),
            ),
    ));
  }

  Widget _casillaFicha(String etiqueta, Widget valor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(etiqueta, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 4),
            valor,
          ],
        ),
      ),
    );
  }

  Widget _valorFicha(String texto) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(texto, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
    );
  }

  // Barra de 3 tramos: cuántos se llenan depende del nivel de habilidad.
  Widget _barraNivel(String? nivel) {
    final llenos = (_niveles.keys.toList().indexOf(nivel ?? '') + 1).clamp(1, 3).toInt();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: List.generate(3, (i) {
          return Expanded(
            child: Container(
              height: 4,
              margin: EdgeInsets.only(right: i < 2 ? 3 : 0),
              decoration: BoxDecoration(
                color: i < llenos ? AppColors.primary : const Color(0xFFD5DAD2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }),
      ),
    );
  }

  Future<void> _cambiarPassword() async {
    final cambiada = await mostrarCambiarPassword(context);
    if (cambiada == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tu contraseña fue actualizada.')),
      );
    }
  }

  Widget _filaAcceso({
    required IconData icono,
    required Color fondoIcono,
    required Color colorIcono,
    required String titulo,
    required String subtitulo,
    required Widget trailing,
    required VoidCallback onTap,
    bool subtituloDestacado = false,
    bool destacada = false,
    Color? colorSubtitulo,
  }) {
    final tamanoIcono = destacada ? 48.0 : 42.0;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: destacada ? 15 : 12),
        child: Row(
          children: [
            Container(
              width: tamanoIcono,
              height: tamanoIcono,
              decoration: BoxDecoration(
                color: fondoIcono,
                borderRadius: BorderRadius.circular(destacada ? 14 : 12),
              ),
              child: Icon(icono, color: colorIcono, size: destacada ? 26 : 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: TextStyle(fontWeight: FontWeight.w800, fontSize: destacada ? 17 : 16)),
                  const SizedBox(height: 2),
                  Text(
                    subtitulo,
                    style: TextStyle(
                      fontSize: 12,
                      color: subtituloDestacado ? AppColors.primaryDark : (colorSubtitulo ?? AppColors.muted),
                      fontWeight: subtituloDestacado ? FontWeight.w800 : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }

  // Tarjeta individual para una fila de acceso (bordes redondeados, ripple recortado).
  Widget _tarjetaFila({
    required Widget fila,
    Color fondo = Colors.white,
    Color borde = AppColors.line,
    double anchoBorde = 1,
  }) {
    return Material(
      color: fondo,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: borde, width: anchoBorde),
      ),
      child: fila,
    );
  }

  Widget _tarjetaAcceso({
    required IconData icono,
    required Color fondoIcono,
    required Color colorIcono,
    required String titulo,
    required String subtitulo,
    required Widget trailing,
    required VoidCallback onTap,
    Color borde = AppColors.line,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borde),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: fondoIcono,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icono, color: colorIcono),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(subtitulo, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }

  Widget _buildVistaLectura() {
    if (_cargandoPerfil) {
      return const Padding(
        padding: EdgeInsets.only(top: 80.0),
        child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }

    final reputacion = _datosPerfil?['reputacion_promedio'] ?? '5.00';
    final esPremium = _datosPerfil?['es_premium'] ?? false;
    final bool esStaff = _datosPerfil?['is_staff'] == true || _datosPerfil?['is_superuser'] == true;
    final email = _datosPerfil?['email'] ?? '';
    final comuna = _datosPerfil?['comuna'] ?? 'Sin comuna asignada';
    final deporte = _datosPerfil?['deporte_favorito'] ?? 'No especificado';
    final nivelDisplay = _niveles[_datosPerfil?['nivel_habilidad']] ?? 'Principiante';
    final bio = (_datosPerfil?['biografia'] ?? '').toString().trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Cabecera verde con avatar y datos de la cuenta
        Stack(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
              decoration: BoxDecoration(
                color: AppColors.primaryDark,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.lime,
                    ),
                    child: CircleAvatar(
                      radius: 33,
                      backgroundColor: AppColors.primary,
                      child: Text(
                        _sesionActiva!.isNotEmpty ? _sesionActiva![0].toUpperCase() : 'U',
                        style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 36),
                          child: Text(
                            _sesionActiva!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                        ),
                        if (email.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 14),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.star, size: 14, color: AppColors.premium),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$reputacion',
                                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: esPremium ? AppColors.premium : AppColors.lime,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                esPremium ? 'Plan Premium' : 'Plan Gratuito',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 6,
              right: 6,
              child: IconButton(
                tooltip: 'Editar perfil deportivo',
                onPressed: () => setState(() => _modoEdicion = true),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                ),
                icon: const Icon(Icons.edit_outlined, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Ficha deportiva
        Container(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Ficha deportiva',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _modoEdicion = true),
                    child: const Text('Editar', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _casillaFicha(
                      'Deporte',
                      Row(
                        children: [
                          IconoDeporte(deporte: '$deporte', size: 22),
                          const SizedBox(width: 6),
                          Expanded(child: _valorFicha('$deporte')),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _casillaFicha(
                      'Nivel',
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _valorFicha(nivelDisplay),
                          _barraNivel(_datosPerfil?['nivel_habilidad']?.toString()),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _casillaFicha(
                      'Comuna',
                      _valorFicha(comuna.isNotEmpty ? comuna : 'Sin comuna asignada'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _casillaFicha(
                      'Edad',
                      _valorFicha(_fechaNacimiento != null ? '${edadDe(_fechaNacimiento!)} años' : 'Sin indicar'),
                    ),
                    const SizedBox(width: 8),
                    _casillaFicha(
                      'Género',
                      _valorFicha(generos[_datosPerfil?['genero']] ?? 'Sin indicar'),
                    ),
                    const SizedBox(width: 8),
                    _casillaFicha(
                      'Orientación',
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _valorFicha(orientaciones[_datosPerfil?['orientacion']] ?? 'Sin indicar'),
                          if (_datosPerfil?['orientacion'] != null)
                            Text(
                              _datosPerfil?['orientacion_visible'] == true ? 'Visible' : 'Solo tú',
                              style: const TextStyle(fontSize: 12, color: AppColors.muted),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: bio.isNotEmpty ? AppColors.line : AppColors.primaryBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Biografía atlética', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    const SizedBox(height: 4),
                    Text(
                      bio.isNotEmpty
                          ? bio
                          : 'Cuéntales a otros jugadores cómo juegas: disponibilidad, posición o ritmo.',
                      style: const TextStyle(fontSize: 14, height: 1.4, color: AppColors.ink),
                    ),
                    if (bio.isEmpty)
                      TextButton(
                        onPressed: () => setState(() => _modoEdicion = true),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 44),
                          alignment: Alignment.centerLeft,
                        ),
                        child: const Text('+ Agregar biografía', style: TextStyle(fontWeight: FontWeight.w700)),
                      )
                    else
                      const SizedBox(height: 8),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Accesos: cada uno en su propia tarjeta; Premium destacada (RF-22, RF-23, RF-24), Amigos y soporte
        _tarjetaFila(
          fondo: esPremium ? const Color(0xFFFFF8E1) : Colors.white,
          borde: esPremium ? const Color(0xFFF2C94C) : AppColors.line,
          anchoBorde: esPremium ? 1.5 : 1,
          fila: _filaAcceso(
            icono: Icons.workspace_premium,
            fondoIcono: esPremium ? AppColors.premium : AppColors.primarySoft,
            colorIcono: esPremium ? AppColors.ink : AppColors.primary,
            titulo: esPremium ? 'Membresía Premium activa' : 'MatchDeportivo Premium',
            subtitulo: esPremium
                ? 'Gestionar tu plan'
                : 'Partidos ilimitados y filtros por \$4.990/mes',
            destacada: true,
            colorSubtitulo: esPremium ? const Color(0xFF6B5A1E) : null,
            trailing: Icon(Icons.chevron_right, color: esPremium ? const Color(0xFF6B5A1E) : AppColors.muted),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SuscripcionPremiumScreen()),
              );
              _cargarPerfil();
            },
          ),
        ),
        if (widget.onAbrirAmigos != null) ...[
          const SizedBox(height: 10),
          ValueListenableBuilder<Map<int, int>>(
            valueListenable: MensajesSinLeer.porAmigo,
            builder: (context, porAmigo, hijo) {
              final nuevos = MensajesSinLeer.total;
              return _tarjetaFila(
                fila: _filaAcceso(
                  icono: Icons.people_alt_outlined,
                  fondoIcono: AppColors.primarySoft,
                  colorIcono: AppColors.primary,
                  titulo: 'Amigos',
                  subtitulo: nuevos == 0
                      ? 'Tus amigos, solicitudes e invitaciones'
                      : (nuevos == 1 ? 'Tienes 1 mensaje nuevo' : 'Tienes $nuevos mensajes nuevos'),
                  subtituloDestacado: nuevos > 0,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InsigniaNumero(cantidad: nuevos, tamano: 24),
                      if (nuevos > 0) const SizedBox(width: 6),
                      const Icon(Icons.chevron_right, color: AppColors.muted),
                    ],
                  ),
                  onTap: widget.onAbrirAmigos!,
                ),
              );
            },
          ),
        ],
        const SizedBox(height: 10),
        _tarjetaFila(
          fila: _filaAcceso(
            icono: Icons.lock_outline,
            fondoIcono: AppColors.primarySoft,
            colorIcono: AppColors.primary,
            titulo: 'Cambiar contraseña',
            subtitulo: 'Actualiza tu clave de acceso',
            trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
            onTap: _cambiarPassword,
          ),
        ),
        const SizedBox(height: 10),
        _tarjetaFila(
          fila: _filaAcceso(
            icono: Icons.support_agent,
            fondoIcono: AppColors.primarySoft,
            colorIcono: AppColors.primary,
            titulo: 'Ayuda y soporte',
            subtitulo: _correoSoporte,
            trailing: IconButton(
              icon: const Icon(Icons.copy, size: 20, color: AppColors.muted),
              tooltip: 'Copiar correo',
              onPressed: _copiarCorreoSoporte,
            ),
            onTap: _copiarCorreoSoporte,
          ),
        ),

        // PANEL EXCLUSIVO PARA ADMINISTRADORES / STAFF (RF-25 y RF-26)
        if (esStaff) ...[
          const SizedBox(height: 10),
          _tarjetaAcceso(
            icono: Icons.admin_panel_settings,
            fondoIcono: AppColors.primarySoft,
            colorIcono: AppColors.primaryDark,
            titulo: 'Auditoría y logs del sistema',
            subtitulo: 'Supervisar registros de seguridad, cobros y actividad global',
            trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
            borde: AppColors.primaryDark,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminLogsScreen()),
              );
            },
          ),
          const SizedBox(height: 10),
          _tarjetaAcceso(
            icono: Icons.manage_accounts,
            fondoIcono: AppColors.primarySoft,
            colorIcono: AppColors.primaryDark,
            titulo: 'Gestión de cuentas de usuario',
            subtitulo: 'Suspender o reactivar cuentas por infracciones comunitarias',
            trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
            borde: AppColors.primaryDark,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminUsuariosScreen()),
              );
            },
          ),
        ],

        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: _cerrarSesion,
          icon: const Icon(Icons.logout, size: 20),
          label: const Text('Cerrar sesión', style: TextStyle(fontWeight: FontWeight.w700)),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.danger,
            backgroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
            side: const BorderSide(color: AppColors.danger, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: _eliminarCuenta,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.muted,
            backgroundColor: Colors.white,
            minimumSize: const Size.fromHeight(44),
            side: const BorderSide(color: Color(0xFFB9C2BC), width: 1.2),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: const Text('Eliminar mi cuenta', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  InputDecoration _decoracionCampoPerfil({Widget? prefijo, String? pista}) {
    OutlineInputBorder borde(Color color, [double ancho = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: ancho),
        );
    return InputDecoration(
      hintText: pista,
      prefixIcon: prefijo,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: borde(AppColors.fieldBorder),
      enabledBorder: borde(AppColors.fieldBorder),
      focusedBorder: borde(AppColors.primary, 1.6),
    );
  }

  Widget _etiquetaCampo(String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        texto,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.muted),
      ),
    );
  }

  Widget _chipNivel(String clave, String texto) {
    final sel = _nivelHabilidad == clave;
    return Semantics(
      button: true,
      selected: sel,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _nivelHabilidad = clave),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: sel ? AppColors.primarySoft : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: sel ? AppColors.primary : AppColors.line,
              width: sel ? 1.6 : 1,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (sel) ...[
                  const Icon(Icons.check, size: 16, color: AppColors.primaryDark),
                  const SizedBox(width: 4),
                ],
                Text(
                  texto,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                    color: sel ? AppColors.primaryDark : AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Barra fija con Cancelar y Guardar: siempre visible aunque el formulario sea largo.
  Widget _barraAccionesEdicion() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 26),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _guardandoPerfil ? null : _cancelarEdicion,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: AppColors.ink,
                  side: const BorderSide(color: AppColors.primaryBorder),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                ),
                child: const Text('Cancelar', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _guardandoPerfil ? null : _guardarPerfil,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                ),
                child: _guardandoPerfil
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Guardar cambios', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormularioEdicion() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Actualizar información',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'Elige tus preferencias para que te recomendemos mejores partidos.',
          style: TextStyle(color: AppColors.muted, fontSize: 14, height: 1.4),
        ),
        const SizedBox(height: 16),
        _etiquetaCampo('Fecha de nacimiento'),
        CampoFechaNacimiento(
          valor: _fechaNacimiento,
          error: _errorFechaPerfil,
          onElegida: (f) => setState(() {
            _fechaNacimiento = f;
            _errorFechaPerfil = null;
          }),
          decoracion: _decoracionCampoPerfil(
            prefijo: const Icon(Icons.cake_outlined, color: AppColors.primary),
            pista: 'Elige tu fecha de nacimiento',
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Otros jugadores ven tu edad, no tu fecha de nacimiento.',
          style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
        ),
        const SizedBox(height: 16),
        _etiquetaCampo('Género'),
        DropdownButtonFormField<String>(
          initialValue: _genero,
          isExpanded: true,
          hint: const Text('Elige una opción'),
          decoration: _decoracionCampoPerfil(
            prefijo: const Icon(Icons.wc_outlined, color: AppColors.primary),
          ),
          items: generos.entries
              .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
              .toList(),
          onChanged: (v) => setState(() => _genero = v),
        ),
        const SizedBox(height: 16),
        _etiquetaCampo('Región'),
        DropdownButtonFormField<String>(
          initialValue: _regionSeleccionada,
          isExpanded: true,
          menuMaxHeight: 360,
          decoration: _decoracionCampoPerfil(
            prefijo: const Icon(Icons.map_outlined, color: AppColors.primary),
          ),
          items: comunasPorRegion.keys.map((reg) {
            return DropdownMenuItem(value: reg, child: Text(reg));
          }).toList(),
          onChanged: (val) {
            if (val != null && val != _regionSeleccionada) {
              // Al cambiar de región hay que volver a elegir la comuna.
              setState(() {
                _regionSeleccionada = val;
                _comunaSeleccionada = null;
              });
            }
          },
        ),
        const SizedBox(height: 16),
        _etiquetaCampo('Comuna habitual'),
        DropdownButtonFormField<String>(
          key: ValueKey('comuna_$_regionSeleccionada'),
          initialValue: _comunaSeleccionada,
          isExpanded: true,
          menuMaxHeight: 360,
          hint: const Text('Elige tu comuna'),
          decoration: _decoracionCampoPerfil(
            prefijo: const Icon(Icons.location_on_outlined, color: AppColors.primary),
          ),
          items: (comunasPorRegion[_regionSeleccionada] ?? const <String>[]).map((com) {
            return DropdownMenuItem(value: com, child: Text(com));
          }).toList(),
          onChanged: (val) {
            if (val != null) setState(() => _comunaSeleccionada = val);
          },
        ),
        const SizedBox(height: 16),
        _etiquetaCampo('Deporte principal'),
        DropdownButtonFormField<String>(
          initialValue: _deporteFavorito,
          isExpanded: true,
          decoration: _decoracionCampoPerfil(
            prefijo: Padding(
              padding: const EdgeInsets.all(12),
              child: IconoDeporte(deporte: _deporteFavorito, size: 22),
            ),
          ),
          items: _listaDeportes.map((dep) {
            return DropdownMenuItem(value: dep, child: Text(dep));
          }).toList(),
          onChanged: (val) {
            if (val != null) setState(() => _deporteFavorito = val);
          },
        ),
        const SizedBox(height: 16),
        _etiquetaCampo('Nivel de habilidad'),
        Row(
          children: [
            for (final entry in _niveles.entries) ...[
              if (entry.key != _niveles.keys.first) const SizedBox(width: 8),
              Expanded(child: _chipNivel(entry.key, entry.value)),
            ],
          ],
        ),
        const SizedBox(height: 16),
        _etiquetaCampo('Biografía atlética'),
        TextFormField(
          controller: _biografiaController,
          maxLines: 5,
          maxLength: 400,
          decoration: _decoracionCampoPerfil(
            pista: 'Cuéntale a otros jugadores tu disponibilidad, posición o estilo de juego.',
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(Icons.lock_outline, size: 18, color: AppColors.primaryDark),
                  SizedBox(width: 6),
                  Text('Orientación sexual (opcional)',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Es un dato sensible: solo tú lo ves, salvo que actives la opción de mostrarlo. '
                'No se usa para recomendaciones ni filtros y puedes borrarlo cuando quieras.',
                style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: _orientacion,
                isExpanded: true,
                decoration: _decoracionCampoPerfil(),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Sin indicar')),
                  ...orientaciones.entries
                      .map((e) => DropdownMenuItem<String?>(value: e.key, child: Text(e.value))),
                ],
                onChanged: (v) => setState(() {
                  _orientacion = v;
                  if (v == null) _orientacionVisible = false;
                }),
              ),
              // Material propio: el fondo del Container taparía el efecto de toque del ListTile.
              Material(
                color: Colors.transparent,
                child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mostrar en mi perfil', style: TextStyle(fontSize: 14)),
                subtitle: Text(
                  _orientacion == null
                      ? 'Elige una opción para poder mostrarla.'
                      : (_orientacionVisible ? 'Otros jugadores la verán.' : 'Solo tú la ves.'),
                  style: const TextStyle(fontSize: 12),
                ),
                value: _orientacion != null && _orientacionVisible,
                onChanged: _orientacion == null
                    ? null
                    : (v) => setState(() => _orientacionVisible = v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildLoginView() {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.embebido) ...[
            const SizedBox(height: 12),
            Center(
              child: Image.asset(
                'assets/icons/logo_app.png',
                width: 96,
                height: 96,
                errorBuilder: (context, error, stackTrace) => const Icon(
                  Icons.sports_soccer,
                  size: 70,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Bienvenido a MatchDeportivo',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'Ingresa para gestionar tus partidos y tu perfil.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 28),
          ],
          TextFormField(
            controller: _usernameController,
            autofillHints: const [AutofillHints.username],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Usuario',
              prefixIcon: Icon(Icons.person_outline),
              border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _passwordController,
            autofillHints: const [AutofillHints.password],
            obscureText: _ocultarPassword,
            onFieldSubmitted: (_) {
              if (!_cargando) _hacerLogin();
            },
            decoration: InputDecoration(
              labelText: 'Contraseña',
              prefixIcon: const Icon(Icons.lock_outline),
              border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
              suffixIcon: IconButton(
                icon: Icon(_ocultarPassword ? Icons.visibility_off : Icons.visibility),
                tooltip: _ocultarPassword ? 'Mostrar contraseña' : 'Ocultar contraseña',
                onPressed: () => setState(() => _ocultarPassword = !_ocultarPassword),
              ),
            ),
          ),
          if (_mensaje != null) ...[
            const SizedBox(height: 10),
            Text(
              _mensaje!,
              style: TextStyle(
                color: _mensaje!.contains('exitoso') ? AppColors.primary : AppColors.danger,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const RecuperarPasswordScreen(),
                  ),
                );
              },
              child: const Text(
                '¿Olvidaste tu contraseña?',
                style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _cargando ? null : _hacerLogin,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(27)),
            ),
            child: _cargando
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Iniciar sesión', style: TextStyle(fontSize: 16)),
          ),
          const SizedBox(height: 20),
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  '¿Problemas para entrar? ',
                  style: TextStyle(fontSize: 14, color: AppColors.muted),
                ),
                InkWell(
                  onTap: _escribirSoporte,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Escribir a soporte',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
