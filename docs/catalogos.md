# Catálogos e interfaz de registro

## Inicio

- El botón flotante `+` del administrador abre un menú con **Nuevo movimiento** y **Nueva transferencia**. El formulario de movimiento permite elegir ingreso o gasto; las [transferencias](transferencias.md) mueven dinero entre cuentas sin contarse como ingresos ni gastos.
- La creación de cuentas se realiza con **Agregar** junto al título «Cuentas bancarias».
- El destino **Catálogos** de la barra inferior abre **Administración**, con pestañas de bancos y categorías. Este acceso no se muestra al usuario de consulta. Ver [navegación y áreas seguras](navegacion-y-areas-seguras.md).

## Administración

El administrador puede crear, renombrar, desactivar y reactivar elementos de los dos catálogos. Las categorías incluyen tipo (ingreso/gasto) y un emoji elegido en el selector. El tipo queda fijo después de crearlas para conservar la coherencia de los movimientos existentes.

El selector ofrece más de 100 iconos entre la selección rápida y los grupos desplegables de comida, hogar/compras, transporte/viajes, salud, trabajo/finanzas y ocio/familia/mascotas. También se puede escribir o pegar un icono en **Emoji o símbolo** usando el teclado del teléfono. Al tocar el campo se selecciona su contenido para reemplazar el icono actual; elegir una opción de la galería actualiza el mismo campo.

Se requiere un único emoji o símbolo visible. Los emojis compuestos (familias, profesiones con tono de piel y banderas) se tratan como una sola unidad, sin cortar sus secuencias Unicode. Los valores vacíos o con varios iconos se rechazan al guardar. Se mantiene el límite de longitud del esquema de Firestore para secuencias excepcionalmente largas.

Los ocho bancos originales conservan sus logos locales. Los bancos añadidos desde la aplicación no requieren imagen: se muestran con un icono bancario genérico.

Desactivar un banco impide elegirlo al crear una cuenta o asignarlo a una cuenta anterior sin banco. Las cuentas ya asociadas continúan funcionando. Desactivar una categoría impide seleccionarla en nuevos movimientos; los movimientos anteriores siguen visibles y pueden conservar esa categoría al editarse. Es posible cambiar sus categorías por otras activas. No se eliminan documentos de catálogo.

Los cambios de nombre o emoji se muestran también en las cuentas y movimientos históricos vinculados. Los importes y saldos no se modifican al editar un catálogo.

## Persistencia y compatibilidad

Los elementos se guardan en `households/shared/catalogs/{id}`:

| Campo | Tipo | Uso |
| --- | --- | --- |
| `kind` | string | `bank` o `category`, inmutable |
| `name` | string | Nombre, hasta 60 caracteres |
| `active` | bool | Disponible para nuevos registros |
| `type` | string | Solo categorías: `income` o `expense`, inmutable |
| `emoji` | string | Solo categorías: emoji del selector |
| `createdAt` | timestamp | Creación en el servidor, inmutable |
| `updatedAt` | timestamp | Último guardado en el servidor |

Al sincronizar por primera vez con el administrador, la aplicación crea únicamente los elementos iniciales que falten, en una transacción. Se mantienen los ocho identificadores de banco y los nueve de categorías anteriores. La inicialización no sobrescribe personalizaciones ni elementos desactivados y puede reintentarse. El usuario de consulta nunca inicializa ni modifica catálogos.

Los valores originales también sirven como respaldo local hasta recibir el catálogo remoto. Una entrada remota, incluso desactivada, siempre prevalece sobre el respaldo. Los identificadores personalizados se conservan al leer datos; no se convierten a valores predeterminados ni se descartan.

Las escrituras de catálogos requieren transacciones online y permisos de administrador. Las reglas validan el esquema, las referencias activas en nuevos registros, los tipos de categoría y la conservación del historial. Los permisos de cuentas y la validación atómica de saldos permanecen vigentes.

## Historial agrupado

El historial se presenta por día, con fecha en español y total neto del día (ingresos menos gastos). El filtro por cuenta se aplica antes de agrupar y calcular esos totales.
Las transferencias también se muestran en el historial agrupado, con un icono de intercambio y ambas cuentas, y se excluyen de dichos totales diarios.

Cada fila muestra el emoji y nombre de categoría, la descripción cuando existe, la cuenta y el importe alineado a la derecha. Los ingresos usan verde y signo `+`; los gastos, rojo y signo `-`. Los menús de edición y eliminación se conservan para el administrador en cuentas activas. No hay acciones de escritura en cuentas archivadas ni para el usuario de consulta.

## Activación

Publicar las reglas antes de usar la administración:

```bash
firebase deploy --only firestore:rules --project monedario-8110e
```

Después, abrir la aplicación con el administrador y conexión para inicializar los valores originales. Si la sincronización o inicialización falla, se muestra un error con opción de reintento; no se confirma el guardado.

Verificación manual: crear un banco sin imagen y una categoría con emoji; registrar una cuenta y un movimiento con ellos; cambiar el nombre/emoji y comprobarlo desde el otro usuario; desactivar los elementos y verificar que el historial permanece visible y no aparecen como nuevas opciones. Crear varios movimientos el mismo día y comprobar el total neto con y sin filtro por cuenta.
