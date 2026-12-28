# Navegación inferior y áreas seguras

## Módulos

La sesión autorizada utiliza una única estructura de pantalla con barra superior, botón de registro y navegación inferior persistente:

- **Inicio:** saldo actual del hogar y accesos **Ver cuentas**, **Ver movimientos** y **Ver resumen**. El saldo suma las cuentas activas y no depende de los filtros del resumen.
- **Cuentas:** bancos, saldos, creación/edición y archivo de cuentas. Incluye el acceso a [Tarjetas de crédito](tarjetas-de-credito.md), con su configuración y calendario.
- **Movimientos:** historial de ingresos, gastos y transferencias, con filtros por cuenta y agrupación diaria.
- **Resumen:** [dashboards](dashboard.md) de ingresos y gastos con filtros por período/cuenta, categorías, flujo de caja y evolución acumulada.
- **Catálogos:** administración de bancos y categorías, visible solo para el administrador.
- **Mi perfil:** foto de Google, nombre, correo, rol y cierre de sesión.

El estado de sincronización se muestra únicamente en Inicio, debajo del saldo.
Las otras secciones conservan sus indicadores de carga y mensajes de error.

El botón `+` queda por encima de la barra inferior y abre el menú de registro. No se muestra en Catálogos ni en Mi perfil. El cierre de sesión está en Mi perfil.

Dentro de Tarjetas se utiliza **Agregar tarjeta** y se oculta el botón flotante
de movimientos. Atrás regresa a las cuentas bancarias antes de volver a Inicio.

Cambiar de módulo conserva los filtros, la pestaña de catálogos y la posición de las listas. Tocar una cuenta abre Movimientos con su filtro, incluso si ese mismo historial se había filtrado manualmente antes. El botón Atrás del sistema vuelve a Inicio desde otro módulo; en Inicio conserva el comportamiento normal del sistema.

Resumen está disponible para ambos roles. La barra del administrador tiene seis destinos y reserva altura para las etiquetas en varias líneas.

Los módulos comparten los mismos ViewModels de sesión y se integran sin pantallas Scaffold superpuestas. Esto permite que los mensajes y el botón flotante respeten la barra inferior.

## Navegación del sistema y teclado

Se usan los insets reales de Flutter, sin asumir una altura fija para los controles del teléfono:

- La barra inferior respeta el espacio reservado para los tres botones de Android y para la navegación por gestos.
- El contenido respeta los recortes y áreas laterales en horizontal.
- Todos los formularios modales y menús usan `SafeSheetBody`: reserva el área inferior del sistema y permite desplazar el contenido cuando aparece el teclado.
- Las acciones Guardar y Cancelar pueden llevarse por encima del teclado mediante desplazamiento. Arrastrar el formulario también permite ocultar el teclado.
- La barra de módulos y el botón flotante se ocultan mientras el teclado está visible.
- Los formularios conservan el bloqueo de salida durante el guardado y las validaciones anteriores.

`useSafeArea: true` de las rutas modales protege arriba y a los lados; la protección inferior se aplica explícitamente en el cuerpo del modal, ya que la ruta por sí sola no la añade.

## Identidad de las cuentas

Los selectores de cuentas de movimientos, origen/destino de transferencias y filtro del historial muestran el logo del banco junto al nombre. El historial también identifica con logo la cuenta del movimiento y ambas cuentas de una transferencia, etiquetadas «De:» y «A:».

Los bancos originales usan sus imágenes locales, ajustadas sin deformar. Los bancos nuevos sin imagen y las cuentas anteriores sin banco utilizan un icono bancario genérico. Los nombres largos se ajustan con elipsis para mantener alineados los controles.

## Verificación

`test/navigation_layout_test.dart` comprueba geometría y accesibilidad de controles con navegación de tres botones, gestos y recorte lateral en horizontal. También comprueba la conservación de filtros/pestañas, el botón Atrás, los logos seleccionados y el alcance de Guardar/Cancelar en los cuatro formularios con barra del sistema y teclado simulado.

En dispositivo, alternar entre navegación de tres botones y gestos, abrir todos los módulos, registrar movimientos/transferencias y abrir los formularios de cuentas y catálogos. Comprobar que el menú, los últimos elementos y los botones inferiores se pueden ver y pulsar, tanto en vertical como en horizontal y con teclado abierto.
