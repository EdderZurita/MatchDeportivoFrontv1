# Hoja de ruta de diseño de MatchDeportivo

Estado: propuesta (28 nov 2026). Basada en el análisis de diseño pantalla por pantalla:
https://claude.ai/artifact/F7ka7D7cKHhBVYsH3wuBKw

Este documento ordena los cambios por riesgo y valor. Cada fase es una rama y un PR
independiente, se prueba en staging y se puede revertir sin tocar las demás.

## Reglas para todas las fases

- Una rama por fase, creada desde `main`. Un PR por rama, con capturas antes y después.
- Antes de cada PR: `flutter analyze` sin problemas y `flutter test` en verde.
- Cada fase se instala como APK de staging y se prueba en el teléfono antes de pasar a la siguiente.
- Producción no se toca hasta cerrar la fase 6.
- Rollback: revertir el PR (`git revert`) y reinstalar el APK anterior. Guardar el APK de cada fase con su número.
- Si algún cambio necesita backend, va en el repo del backend, con tests, y se prueba primero en staging.

## Decisiones pendientes (marcar antes de la fase indicada)

| # | Decisión | Opciones | Fase |
|---|----------|----------|------|
| 1 | Color principal | Verde en todo; naranja solo para Premium (recomendado) | 2 |
| 2 | Logo | Pin + balón (A) o logo propio simplificado (1, 2 o 3) | 5 |
| 3 | Navegación | "+" central y Partidos unificado (recomendado) o mantener cinco lugares | 3 |

## Fase 0: dejar limpio lo pendiente

Rama: la actual `feat/premium-ux-cancelacion` (PR #57).

- Confirmar los cambios sin guardar de GPS y errores de mapa (`actividades_screen`, `crear_actividad_screen`, `mapa_screen`).
- Probar en el teléfono: ícono, nombre, mapa, velocidad del GPS, Premium con días restantes.
- Mezclar el PR #57 cuando todo funcione.
- Mapa: confirmar con la prueba de Chrome si la llave de MapTiler tiene restricción de origen. Si es así, crear una llave nueva para la app, sacarla del código y revocar la expuesta.

Backend, fuera de este roadmap: mezclar PR #10 y #11, probar cancelación y tarjeta rechazada, y recién ahí activar `PREMIUM_SYNC_ENABLED`.

## Fase 1: correcciones sin riesgo

Rama: `fix/diseno-f1-accesibilidad`. Backend: no. APK nuevo: sí. Riesgo: bajo.

- Botones fijos y visibles: "Publicar" en Crear partido y "Suscribirme" en Premium no deben quedar tapados por la barra del sistema (margen inferior o `SafeArea`).
- Contraste mínimo 4,5 a 1 en texto pequeño: gris de etiquetas `#9E9E9E` a `#5B6A60`; rojo `#F44336` a `#B3261E`; naranja y ámbar con texto oscuro.
- Una sola palabra para lo mismo: "Partido" (no Convocatoria, Actividad ni Encuentro).
- Textos: quitar "Toca para ver perfil" repetido; "Cupos: 5/5" a "5 libres de 5"; título de la barra del detalle sin repetir el nombre.
- Estado "Realizado": ocultar Chat, Evaluar y Calificar cuando no hubo jugadores.

Se prueba: capturas de Crear partido, Premium y Detalle en el teléfono; pruebas de contraste en las pantallas tocadas.

## Fase 2: tema y componentes comunes

Rama: `feat/diseno-f2-tema`. Backend: no. Riesgo: bajo a medio (toca todas las pantallas, pero solo colores y estilos).

- `ThemeData` central con la paleta: verde `#1F7A3E`, verde oscuro `#0E4A2A`, lima `#C6F04A`, ámbar `#FFC107` (texto oscuro encima).
- Tipografía única, incluida en la app (sin depender de internet).
- Componentes reutilizables: botón principal, botón secundario, chip, tarjeta de partido, insignia.
- Reemplazar colores sueltos (`Colors.deepOrange`, `Colors.red`, etc.) por el tema.

Se prueba: recorrer todas las pantallas comparando con las capturas anteriores.

## Fase 3: navegación

Rama: `feat/diseno-f3-navegacion`. Backend: no. Riesgo: medio.

- Barra inferior: Mapa, Partidos, "+" central (Crear), Amigos, Cuenta.
- Quitar el botón flotante "Crear Partido" de las pantallas donde tapa contenido (Mapa, Lista, Mis Partidos, Amigos).
- Partidos con tres pestañas: Para ti, Explorar, Míos (une Lista y Mis Partidos).

Se prueba: todas las rutas de navegación y volver atrás; que ninguna pantalla pierda una acción que hoy existe.

## Fase 4: pantallas, una rama cada una

Orden por valor: primero las que más se usan y las que generan ingresos.

| Rama | Pantalla | Cambios principales |
|------|----------|---------------------|
| `feat/diseno-f4-detalle` | Detalle del partido | Cabecera con hora y lugar, barra fija con "Unirme" y chat, jugadores como avatares, estados |
| `feat/diseno-f4-crear` | Crear partido | Bloques Qué, Cuándo, Dónde, Cuántos; atajos de hora; botón fijo |
| `feat/diseno-f4-premium` | Premium | Cabecera verde, tres beneficios, barra fija con el precio |
| `feat/diseno-f4-lista` | Lista de partidos | Hora a la izquierda, grupos por día, chips de filtro, jugadores apuntados |
| `feat/diseno-f4-mapa` | Mapa | Búsqueda y chips, marcadores con cupos, tarjeta compacta con Unirme |
| `feat/diseno-f4-mispartidos` | Mis Partidos | Próximos y Pasados, estado "Sin respuesta" |
| `feat/diseno-f4-perfil` | Perfil | Cabecera verde, datos en chips, banda Premium con días |
| `feat/diseno-f4-amigos-chat` | Amigos y Chat | Pestañas, botón Invitar; cabecera del partido, burbujas, frases rápidas |
| `feat/diseno-f4-acceso` | Inicio de sesión y registro (solo diseño) | Logo y cabecera, mostrar u ocultar la contraseña, errores junto al campo, enlace "¿No tienes cuenta? Crear cuenta", soporte con botón. Mismos campos y mismo backend |

Datos que hay que verificar antes de empezar (pueden requerir un campo nuevo en la API):
fecha y hora en la lista del mapa y de la lista, distancia (hoy se calcula en el teléfono con el GPS),
y jugadores ya apuntados por partido.

## Fase 5: logo e ícono

Rama: `feat/diseno-f5-logo`. Backend: no. Riesgo: bajo.

- Elegir el logo (decisión 2) y dejarlo en vectorial.
- Ícono adaptable de Android, íconos de todas las densidades, imagen de 512 px para Play Store y pantalla de arranque.
- Cabecera de la pantalla de acceso con el logo.

## Fase 6: cierre antes de producción

- Cambiar `baseUrl` al backend de producción solo en el APK de producción.
- Cambiar el identificador del paquete (`com.example...`) antes de Play Store.
- Llave de MapTiler propia y restringida.
- Repos en privado y secretos en GitHub (copias de seguridad, Sonar).
- Actualización de dependencias con vulnerabilidades conocidas, en una rama aparte.
- Pruebas de permisos y plan de producción con ventana de despliegue y rollback.

## Alcance: solo diseño

Se mantiene el funcionamiento actual: inicio de sesión con usuario y contraseña, registro con usuario y correo,
Mapa y Lista visibles sin sesión, y el mismo backend. Ninguna fase cambia datos ni reglas de cuentas.

Fuera del roadmap por ahora: correo único, nombre público e identificador, entrada con Google y acceso obligatorio.
Las ideas y el diseño de esa pantalla quedan en el análisis de diseño, para retomarlas más adelante como proyecto aparte
(backend y front, con tests y staging).

## Orden sugerido

Las fases 0, 1, 2 y 5 se pueden hacer seguidas (poco riesgo). Luego la 4 (Detalle, Crear partido y Premium primero)
y la 3 después, si hasta entonces se mantiene la navegación actual. La fase 6 se hace al final.
