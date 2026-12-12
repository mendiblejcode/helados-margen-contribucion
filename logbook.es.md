# Bitácora del proyecto

*Versión en español. [Read in English](logbook.md).*

Proyecto: margen de contribución real de una distribuidora de helados,
con SQL y Python sobre la base de datos de su ERP (Odoo 19).
Base de datos: producción, siempre en modo solo lectura.

---

## 9-dic-2026

### Preparación
- Hice: creé el repositorio en GitHub (privado) y la estructura de carpetas
  (sql, resultados, img, python, docs, data, excel).
- Por qué: quiero documentar el proyecto desde el principio para mi portafolio.
- Aprendí: el .gitignore evita subir los datos de la empresa; Git no sube
  carpetas vacías.
- Decidí: lo primero en SQL es explorar el esquema (tablas y columnas)
  antes de cualquier consulta de datos.

### Fase 2: Entender los datos
- Entré a la terminal de Odoo.sh con psql y activé
  SET default_transaction_read_only = on para no poder modificar nada.
# 2.1: la base tiene 1.199 tablas. Muchas son de relación (_rel) o de
  asistentes; para el análisis se usan pocas.
# 2.2: el módulo con más tablas es account (171). Para márgenes interesan
  account (facturas), sale (órdenes de venta), pos (cajas), product
  (productos y listas de precios) y res (clientes y empresas).
# 2.3: account_move (documentos, 5,2 M filas) y account_move_line (líneas,
  12,9 M filas) son las tablas principales. Hay ~2,5 líneas por documento:
  no todas las líneas son productos (también impuestos y cuentas por cobrar).
  Los impuestos de cada línea están en account_move_line_account_tax_rel.
- Problema: psql junta todo lo escrito hasta encontrar ";". Terminé una
  línea con ":" y se mezcló con la siguiente consulta → syntax error.
  Solución: revisar que el prompt diga "=>" antes de pegar y usar Ctrl+C
  para limpiar.
- Apliqué: GROUP BY (agrupar, como una tabla dinámica) y LIKE con %
  (buscar por patrón).
- Aprendí: split_part (cortar texto), pg_stat_user_tables (estadísticas
  de las tablas) y que psql no ejecuta hasta encontrar ";".

---

## 10-dic-2026

### Fase 2: Entender los datos (continuación)
# 2.4: account_move tiene 136 columnas. Las útiles para márgenes son
  id, name, move_type, state, company_id, partner_id, invoice_date,
  amount_untaxed_signed, reversed_entry_id, team_id y
  x_studio_es_preferencial.
- Comprobé: "firmado" (signed) = con signo; facturas positivas y notas
  crédito negativas, así la suma da la venta neta. invoice_date no tiene
  hora; create_date sí y está en UTC.
- Apliqué: LEFT JOIN para unir dos tablas (como BUSCARV) y COALESCE
  para usar un valor de respaldo si el primero está vacío.
- Aprendí: ->> para sacar un texto de un campo JSON (los nombres en
  pantalla de Odoo se guardan en varios idiomas) y que en Odoo el modelo
  se escribe con punto (account.move) y la tabla con guion bajo
  (account_move).
- Hallazgo de calidad: varios campos x_studio sin nombre
  ("New Campo relacionado", "New Texto"), creados con Odoo Studio sin
  saber para qué. Anotar para la limpieza de Odoo.
# 2.5: account_move_line tiene 76 columnas. Las útiles son move_id,
  product_id, quantity, price_unit, discount, price_subtotal, price_total,
  balance y display_type.
- Comprobé: las dos tablas se unen con account_move.id = account_move_line.move_id.
  Es una relación uno a muchos: una factura tiene muchas líneas.
- Aprendí: el modelo de Odoo es el nombre de la tabla cambiando TODOS los
  "_" por "." (account_move_line → account.move.line).
- Problema: escribí mal el modelo ('account.move_line.line'). La consulta
  no daba error pero la descripción habría salido vacía. Lección: una
  consulta puede funcionar y aun así dar un resultado incorrecto; hay que
  revisar que el resultado tenga sentido.
- Hallazgo de calidad: también hay campos x_studio sin nombre en las líneas.
# 2.6: verifiqué qué empresas hay en la base (tabla res_company):
  1 = HELADOS COLOMBIA S.A.S., 2 = HELACOL S.A.S., 35 = CONHELA G.,
  36 = CONHELA S.A.S.
- Por qué: estaba usando company_id = 36 para CONHELA solo porque me lo
  dijeron; un analista debe verificar los números antes de filtrar.
- Comprobé: la columna company_id de cada tabla apunta al id de
  res_company (misma idea que move_id → account_move.id).
- Problema: al escribir la consulta de tipos de línea puse company_id = 2
  por error. La empresa 2 existe (HELACOL), así que la consulta habría
  devuelto datos de otra empresa sin ningún aviso. Lección: verificar los
  ids antes de usarlos como filtro.
- Pendiente: entender qué son HELACOL (2) y CONHELA G. (35) y comprobar si
  tienen facturas en octubre, para no perder ventas por filtrar solo la 36.
# 2.7 Tipos de línea (display_type) en CONHELA, octubre
- Resultado: 131.853 líneas de producto; el resto son impuestos, cuentas
  por cobrar y notas.
- Conclusión: para ventas por producto hay que filtrar
  display_type = 'product'; si no, se sumarían impuestos como si fueran ventas.
# 2.7b Productos distintos en CONHELA, octubre
- Resultado: 131.853 líneas de producto y 286 productos distintos.
- Comprobé: las líneas cuadran con la 2.7.
- Aprendí: count(*) cuenta filas; count(DISTINCT columna) cuenta valores
  diferentes. Líneas ≠ productos: un producto aparece en muchas líneas.
- Ojo: 286 incluye productos de compras y otros documentos; al filtrar
  solo ventas el número debe bajar.
# 2.8 Facturas de venta por empresa, octubre
- Resultado: HC (1) = 10 facturas, CONHELA (36) = 7.715. HELACOL (2) y
  CONHELA G. (35) no tienen facturas en octubre.
- Conclusión: para ventas de CONHELA basta filtrar company_id = 36, sin
  perder ventas de otras empresas.
- Aprendí: account_move tiene dos fechas: invoice_date (fecha de la factura)
  y date (fecha contable). Para ventas uso invoice_date.
- Pendiente: comprobar por qué HC tiene solo 10 facturas (posiblemente
  factura a CONHELA en pocas facturas grandes).

### Fase 3: Calidad de datos
## 01 Validación de ventas de CONHELA, octubre 
- Resultado: 7.715 facturas y $645.755.267 sin IVA.
- Comprobé: cuadra exacto con la cifra validada en noviembre. Nadie anuló
  ni modificó facturas de octubre desde entonces.
- Apliqué: sum() para sumar y round() para quitar decimales; sin GROUP BY
  porque solo hay funciones que resumen.
- Por qué importa: antes de analizar márgenes, hay que confirmar que el
  total de partida es correcto. Todo lo demás se compara contra este número.

## 02 Notas crédito de CONHELA, octubre
- Resultado: 158 notas crédito por -$17.271.417 sin IVA.
- Comprobé: el valor sale negativo porque la columna tiene signo.
  Venta neta de octubre = $628.483.850.
- Aprendí: las notas crédito de venta son move_type = 'out_refund'. Una
  diferencia de 1 peso contra noviembre se debe al redondeo, no a un error.
- Pendiente: comprobar que estas notas anulen facturas de octubre y no
  de otros meses.

## 02b Mes de las facturas que anulan las notas crédito de octubre
- Resultado: 157 notas anulan facturas de octubre (-$17.168.055) y 1 nota
  no está ligada a ninguna factura (-$103.361).
- Comprobé: 157 + 1 = 158, igual que la consulta 02.
- Aprendí: self-join (unir una tabla consigo misma con dos apodos) y
  to_char(fecha, 'YYYY-MM') para agrupar por mes.
- Recorde: JOIN elimina las filas sin pareja; LEFT JOIN las deja con NULL.
  Con JOIN se habría perdido la nota sin factura sin ningún aviso.
- Hallazgo de calidad: 1 nota crédito sin factura asociada (revisar en Odoo
  por qué se hizo así).

## 02c Facturas de octubre anuladas en meses posteriores
- Resultado: 5 facturas de octubre se anularon en noviembre por -$2.196.866.
- Hallazgo: la venta neta cambia según el criterio:
  - Contable (por fecha de la nota crédito): $628.483.850
  - Comercial (por mes de la venta): $626.390.346
- Decidí: usar el criterio comercial: cada nota crédito resta en el mes de
  la factura que anula, porque una venta anulada no es una venta real.
  La nota sin factura queda en octubre, su fecha.
- Conciliación con la contabilidad (puente):
  - Venta neta contable (por fecha de la nota crédito): $628.483.850
  - − 5 facturas de octubre anuladas en noviembre: −$2.196.866
  - = Venta neta comercial: $626.286.985 (corte 10-dic-2026)
- Reflexión: un analista no tiene que coincidir con la contabilidad, sino
  cuadrar con ella y explicar la diferencia.
- Pendiente: revisar si esas 5 facturas fueron anulaciones reales o
  correcciones (anulada y vuelta a facturar al mismo cliente en noviembre).
  Si fue una corrección, la venta sí ocurrió en octubre.
- Aprendí: filtrar por la fecha de la factura original (fac.invoice_date) y
  no solo por la de la nota crédito. Los datos de un sistema vivo cambian:
  hay que anotar la fecha de corte (10-dic-2026).

## 02d Detalle de las 5 facturas de octubre anuladas en noviembre
- Resultado: todas con motivo DIAN 2 (anulación), ninguna devolución.
  Tres se anularon entre 1 y 3 días después de facturar. El cliente 12571
  concentra 2 facturas por $2.011.428 (92% del valor).
- Hipótesis: podrían ser correcciones (anulada y vuelta a facturar), no
  ventas perdidas. Falta comprobarlo.

### 02e ¿Se volvieron a facturar las 5 facturas anuladas?
- Resultado: el cliente 12571 recibió el mismo día 2 facturas nuevas por el
  mismo valor ($2.011.428, 92%): fueron correcciones, no ventas perdidas.
  134541 fue una factura duplicada ($64.471); 126095 una anulación real
  ($55.462); 134404 tiene una inconsistencia: la nota apunta a una factura
  pagada y la revertida es otra.
- Conclusión: el criterio comercial habría quitado de octubre ventas que sí
  ocurrieron. El contable refleja mejor la realidad: en noviembre la nota y
  la factura nueva se cancelan. La venta realmente perdida es ~$185.000 (0,03%).
- Aprendí: no asumir qué significa un dato ("anulada = no vendida") sin
  comprobarlo. Payment_state = 'reversed' marca las facturas anuladas con
  nota crédito; su state sigue siendo 'posted'.
- Hallazgo de calidad: NC1473 apunta a ODBQ65101 pero la factura revertida es
  ODBQ65784. Revisar en Odoo.

### 02f Caso raro del cliente 134404
- Resultado: NC1473 (-$65.504) anula en papel ODBQ65101 (29-oct), pero esa
  factura figura pagada. ODBQ65784 (3-nov, $36.933) figura 'reversed' y
  ninguna nota crédito la anula.
- Aprendí: payment_state = 'reversed' significa que la factura quedó saldada
  con una nota crédito, no necesariamente que una nota la anule en papel.
- Resuelto: fue un cambio de factura con devolución parcial.
  - 29-oct: venta con ODBQ65101 por $77.950 con IVA.
  - 30-oct: el cliente paga en efectivo (CM01/2026/19694).
  - 3-nov: se anula ODBQ65101 con NC1473 y se emite ODBQ65784 por
    $43.950 con IVA (el cliente se quedó con menos producto).
  - 3-nov: se le devuelven $34.000 en efectivo (CM01/2026/20007).
  - Las cifras cuadran exacto: 77.950 - 43.950 = 34.000.
- Por qué el estado de pago confunde: la NC1473 se cruzó contra la factura
  nueva (ODBQ65784) en vez de la anulada (ODBQ65101). En plata cuadra.
- Conclusión para el análisis: no fue una venta perdida. La venta real de
  octubre fue $36.933, no $65.504.
- Fuente: revisiones diarias de CONHELA del 3 y 10-nov-2026 (el caso ya
  estaba registrado como pendiente).
- Aprendí: antes de concluir que un dato está mal, buscar si el negocio ya
  lo explicó. El contexto resolvió lo que la base de datos sola no podía.
- Hallazgo de proceso: en los cambios de factura, la nota crédito se debe
  cruzar contra la factura que anula, no contra la nueva.

### Decisión: criterio para la venta neta de octubre
- Decidí: usar el criterio contable (cada nota crédito resta en el mes de
  su propia fecha). Venta neta de octubre = $628.483.850.
- Por qué: de las 5 facturas de octubre anuladas en noviembre, el 92%
  ($2.011.428) fueron correcciones re-facturadas: la venta sí ocurrió en
  octubre. El criterio comercial la habría quitado. Con el contable, en
  noviembre la nota y la factura nueva se cancelan. La venta realmente
  perdida fue ~$185.000 (0,03%).
- Además: cuadra exacto con la contabilidad y es más simple de repetir
  cada mes.
- Riesgo pendiente: notas crédito de octubre cuya factura se rehízo en
  noviembre (el contable las restaría de octubre).

## 02g Notas crédito de octubre re-facturadas en noviembre
- Resultado: de 157 notas, 34 (-$1.283.613) tienen una factura al mismo
  cliente por el mismo valor en la primera quincena de noviembre.
- Es un máximo: algunos clientes compran lo mismo cada semana, así que
  parte pueden ser compras normales.
- Conclusión: en el peor caso, el criterio contable subestima octubre en
  $1,28 M (0,2%), frente a $2,0 M del comercial. Criterio contable
  confirmado. El efecto se repite cada mes y tiende a compensarse.
- recorde: CASE WHEN (como SI() de Excel) y EXISTS con subconsulta
  (¿existe al menos una fila que cumpla esto?).
- Problema: la primera vez dejé el filtro de fecha en fac en vez de nc y
  salieron 162 notas en vez de 157. Lo detecté porque no cuadraba con la
  02b. Lección: comparar siempre el total con una consulta anterior.
- Limitación: solo detecta re-facturas por el mismo valor exacto.

### 03 Cuadre de líneas de producto contra totales de facturas
- Resultado: las líneas de producto suman $645.755.267 en facturas y
  -$17.271.417 en notas crédito, igual que los encabezados (01 y 02).
- Conclusión: las líneas son confiables para el margen por producto.
  Venta neta de octubre = $628.483.850.
- Apliqué: JOIN entre líneas y documentos (account_move.id = move_id).
- Aprendí: en las líneas el ingreso sale negativo (va al haber), por eso
  se suma -balance.
- Problema: la primera vez olvidé el filtro de compañía y salieron 7.725
  facturas (las 10 de HC de más). Lo detecté porque no cuadraba con la 01.
- Dato para después: las 10 facturas de HC en octubre suman ~$329,6 M:
  HC le factura a CONHELA en pocas facturas grandes.

### 04a Familias de códigos de producto
- Resultado: 43 familias. 200-01 = domicilios, pero 200-02 y 200-03 son
  gastos (antiplagas, absorbentes). 100-57 = productos comercializados
  (azúcar, conos, vasos): se compran y revenden. Muchas familias son
  materias primas, insumos o activos (100-54 a 100-62, 300-14).
- Comprobé: las reglas que tenía ("200- = domicilios", "100-57 = conos")
  eran incompletas. Por eso hay que verificar antes de usar una regla.
- Hallazgo de calidad: un domicilio tiene un carácter invisible delante
  del código (aparece como "200-0" al final de la lista). Con
  LIKE '200-%' no se detectaría y se contaría como helado.
- Hallazgo para la limpieza de Odoo: códigos sin formato (ADM, TIPS,
  UTI, IMP, Delive) y un "Item de prueba" (000-00).
- Aprendí: left(texto, n) para tomar los primeros caracteres y
  min() como truco para ver un ejemplo por grupo.

### 04b Familias de producto en las ventas de octubre
- Resultado: en ventas solo aparecen 15 familias de helado ($605.936.393),
  100-57 solo con conos ($18.218.459) y domicilios 200-01 ($4.317.000)
  más el domicilio con carácter invisible ($12.000).
- Comprobé: el total cuadra con la 03 ($628.483.852, redondeo).
- Hallazgo: en noviembre el helado dio $605.948.391 porque el domicilio
  invisible de $12.000 se contó como helado. El error se detectó gracias a
  verificar los códigos (04a) antes de usar las reglas.
- Conclusión para las reglas: domicilios = 200-01 (incluido el invisible),
  reventa = 100-57, todo lo demás vendido = helado.

### 04c Venta neta por tipo de producto (reglas corregidas)
- Resultado: helado $605.936.391 (96,4%), reventa (conos) $18.218.459
  (2,9%), domicilios $4.329.000 (0,7%). Total $628.483.850, exacto.
- Conclusión: la base para el margen de helado es $605.936.391.
  Corrige la cifra de noviembre ($605.948.391), que incluía un domicilio.
- Aprendí: chr(8203) es el "espacio de ancho cero" (invisible) y
  replace(texto, buscar, cambiar) lo elimina antes de comparar.
- Lección: la regla inicial ("200- = domicilios") parecía obvia, pero al
  verificarla con datos apareció un caso que la rompía. Verificar las
  reglas antes de usarlas evitó un error silencioso.

## Fase 4: Exploración

### 05a Origen de las facturas de octubre (POS u orden de venta)
- Resultado: órdenes de venta 2.027 facturas (26%) y $420.259.411 (65%);
  POS 5.687 facturas (74%) y $225.161.571 (35%); 1 factura sin origen
  ($334.286). Total cuadra con la 01.
- Conclusión: el 74% de las facturas sale de las cajas, pero el 65% de los
  ingresos viene de ventas por mayor (órdenes de venta).
- Aprendí: la lista de precios no está en la factura sino en su origen
  (pos_order o sale_order). Las órdenes de venta se conectan con la factura
  por la tabla puente sale_order_line_invoice_rel.
- Problema: escribí sale_order_line en vez de sale_order_line_invoice_rel.
  Revisé las columnas de la tabla puente (05a-1) para descartar que el error
  fuera el nombre de la columna; el error era el nombre de la tabla.

### 05b Factura sin origen
- Resultado: ODCA27461 (diario de Cartagena), 25-oct, $334.286, cliente
  5567, creada por el usuario 101. No viene del POS ni de una orden de
  venta, así que no tiene lista de precios.
- Aprendí: NOT EXISTS en el WHERE para filtrar lo que NO tiene pareja.
  EXISTS en el SELECT sirve para clasificar; en el WHERE, para filtrar.

### 05b-1 Quién hizo la factura sin origen
- Resultado: la creó el usuario "Sucursal Cartagena" directamente en
  Contabilidad. Cliente: persona natural (cliente 5567, no se publica el nombre).
- Hallazgo de proceso: la sede facturó por fuera del POS y de las órdenes
  de venta, así que la venta quedó sin lista de precios.
- Decidí: dejarla en el análisis en un grupo "sin lista" (0,05% del valor)
  para que el total siga cuadrando.
- Aprendí: los nombres de clientes y usuarios están en res_partner. Para
  llegar al nombre de un usuario hay que pasar por res_users.partner_id.
  Usé res_partner dos veces con apodos distintos.
- Privacidad: no publicar nombres de clientes en el repositorio.

### 05c Líneas de helado de octubre con CTE (paso 1)
- Resultado: 32.077 líneas y $605.936.391, igual que el helado de la 04c.
- Comprobé: el primer paso de la CTE está bien construido; sobre él se
  agregan las listas de precios.
- Aprendí: las CTE (WITH nombre AS (...)) crean tablas temporales con
  nombre para armar una consulta por pasos, como una hoja auxiliar en Excel.
- Aprendí: NULL NOT LIKE '...' da NULL y el WHERE descarta la fila sin
  avisar. Uso COALESCE(columna, '') para no perder productos sin código.

### 05d Venta de helado por lista de precios
- Resultado: Mayorista 47,2%, Distribuidor 31,0%, Full Service 6,7%,
  Subdistribuidor 5,1%, Cremeros 4,7%, Fitness 2,1%, Publico 1,4%, el resto
  menos de 1% cada una. Sin origen: 30 líneas, $709.664 (0,1%).
- Comprobé: el total cuadra con la 05c (32.077 líneas, $605.936.390); no se
  duplicaron ni se perdieron líneas al unir.
- Hallazgo: la Tarifa Publico (precio sugerido) es solo el 1,4%. Casi todo
  se vende con precios especiales; por eso valorar con un precio de
  referencia (método del reporte anterior) infla el margen.
- Hallazgo: la mezcla real (Mayorista 47,2%, Grupo distribuidor 43,2%,
  Full Service 6,7%, resto 2,9%) coincide con la meta del presupuesto de
  noviembre (48/43/6/3).
- Hallazgo de limpieza: la lista duplicada "Tarifa Mayorista" (id 200) no
  tuvo ventas en octubre.
- Aprendí: CTE con varios pasos; "agrupar antes de unir" (min + GROUP BY)
  para que cada línea tenga una sola lista y no se dupliquen ventas; IN
  (SELECT ...) para limitar una consulta a lo que ya filtré.
- Pendiente: revisar qué son las 30 líneas sin origen (aparte de ODCA27461).

## Fase 5: Costo

### 06a Contacto de cada empresa
- Resultado: HC (empresa 1) tiene contacto 1; CONHELA (36) tiene contacto
  115025.
- Aprendí: en Odoo cada empresa tiene su propio contacto en res_partner
  (res_company.partner_id); ese contacto es el que aparece como proveedor
  o cliente en las facturas entre empresas.

### 06b Compras de CONHELA a HC en octubre
- Resultado: 7 facturas de compra (in_invoice) por -$417.616.145; ninguna
  nota crédito de HC.
- Aprendí: en las compras, amount_untaxed_signed sale negativo (plata que
  sale). La factura de compra está en los libros de quien compra (CONHELA).
- Hallazgo: no cuadra con las ventas de HC en octubre (10 facturas,
  ~$329,6 M). Posibles causas: fechas distintas, ventas de HC a otros
  clientes, o facturas registradas dos veces. Hay que conciliar.

### 06c Ventas de HC a CONHELA en octubre (el otro lado)
- Resultado: 6 facturas (HCOD1350 a HCOD1360) por $327.616.144.
- Hallazgo: CONHELA registró 7 compras a HC por $417.616.145. Diferencia:
  1 factura y $90.000.001, casi un número redondo.
- Hipótesis: es un cobro fijo de HC a CONHELA ("valores de manejo"), no
  compra de helado. Si es así, no debe entrar al costo del helado.
- Aprendí: conciliar entre empresas = comparar el mismo documento desde los
  libros de quien vende y de quien compra. La company_id es en los libros
  de quién está; el partner_id es el otro.
- Problema: la primera vez dejé company_id = 36 y partner_id = 1, que
  buscaba ventas de CONHELA a HC (al revés).

### 06d Compras de CONHELA a HC, una por una
- Resultado: 6 de las 7 facturas cuadran al peso con las ventas de HC.
  La diferencia es HCOD1359 (31-oct), por exactamente $90.000.000.
- Hallazgo: HCOD1359 está registrada en CONHELA pero no salió en las
  ventas de HC a CONHELA de octubre. Falta ver cómo está en HC y qué cobra.
- Aprendí: en las facturas de proveedor, ref guarda el número de la
  factura del proveedor; sirve para emparejar documentos entre empresas.

### 06e HCOD1359 en las dos empresas
- Resultado: es la misma factura en las dos empresas, con el mismo valor,
  pero HC la fechó el 1-nov y CONHELA la registró el 31-oct.
- Hallazgo (para contabilidad): problema de corte de periodo. La misma
  factura entre empresas debería tener la misma fecha en las dos; si no,
  octubre y noviembre no cuadran entre ellas por $90 M.
- Aprendí: buscar un documento por su número (name) y por la referencia
  (ref), sin filtros de empresa ni fecha, para ver dónde está realmente.

### 06f Qué cobra HCOD1359
- Resultado: 3 líneas de "Producto Genérico Servicio" (200-03-302):
  - Mantenimiento: $50.250.000
  - Bodegaje: $36.000.000
  - Servicios Administrativos: $3.750.000
  - Total: $90.000.000
- Conclusión: son los valores de manejo que HC le cobra a CONHELA. No es
  helado: no entra al costo por producto (margen de contribución). Sí es
  un gasto operativo de CONHELA para el análisis de utilidad.
- Conciliación de compras de octubre: $417.616.145 en total =
  $327.616.145 de helado (6 facturas, cuadran al peso con HC) +
  $90.000.000 de servicios (HCOD1359).
- Aprendí: la columna name de account_move_line guarda la descripción
  escrita en cada línea; sirve para entender qué se cobró cuando el
  producto es genérico.
- Lección: un número redondo en una conciliación casi nunca es mercancía.
  Investigarlo evitó inflar el costo del helado en $90 M.

### 06g Costo unitario de cada producto de helado
- Resultado: 97 productos con costo de octubre. Costo = base de HC x 1,20
  (base + ICUI del 20%).
- Comprobé: Choqui Cono base 647,48 / costo 776,98, igual que en noviembre.
- Hallazgo: el costo cambia por sabor dentro de la misma familia (por
  ejemplo, algunos Vaso 200g y el 10 Lts Especial son más caros); por eso se
  calcula por producto.
- Hallazgo: la Paleta de agua 100-01-001 tiene base 251,80, la cifra que
  usaba el reporte anterior; el costo real para CONHELA, con ICUI, es 302,16.
- Aprendí: NULLIF(x, 0) para evitar el error de dividir por cero, y
  round(valor, 2) para dejar 2 decimales.
- Aprendí: \pset pager off en psql para que muestre resultados largos sin
  cortarse.

### 06h Venta de helado sin costo de octubre
- Resultado: 97 productos con costo de octubre cubren $594.313.622 (98,1%);
  22 productos vendidos sin compra en octubre suman $11.622.770 (1,9%).
- Comprobé: el total cuadra con la 05c.
- Por qué importa: sin costo, esos productos tendrían margen del 100% e
  inflarían el margen total, el mismo tipo de error del reporte anterior.
- Decisión propuesta: usar el costo de la última compra antes de octubre.
- Aprendí: juntar dos CTE (ventas y costo) con LEFT JOIN para encontrar
  las ventas que no tienen pareja (costo NULL).

### 06i Productos vendidos sin compra en octubre
- Resultado: 22 productos ($11.622.770): bolis, helados de 5 y 10 Lts
  (sobre todo Gourmet), vasos litro y algunos sabores de paletas y vasos.
- Por qué pasa: son productos de poca venta que se compran por lotes; el
  lote de un mes se vende durante varias semanas.
- Decidí: darles el costo de su última compra antes de octubre.
- Detalle: 100-47-018 suma $0 (factura y nota crédito que se anulan).

### 06j Costo de la última compra antes de octubre
- Resultado: los 22 productos sin compra en octubre tienen una compra
  anterior: la mayoría en septiembre, los litros entre junio y agosto, y uno
  en dic-2025 (solo $4.370 de venta).
- Conclusión: con el costo de octubre + el de la última compra, el 100% de
  la venta de helado tiene costo. Regla final:
  costo = costo de octubre; si no hay, costo de la última compra anterior.
- Aprendí: DISTINCT ON (columna) con ORDER BY ... DESC para quedarme con
  el registro más reciente de cada grupo.
- Problema: faltaba la coma entre dos pasos del WITH; los pasos de una CTE
  se separan con coma, como las columnas.

## Fase 6: Análisis

### 07 Margen de contribución por lista de precios
- Resultado: ventas $605.936.390, costo $332.888.711, Mc $273.047.679,
  Mc% 45,1%. El reporte anterior reportaba 57,7%.
- Por lista: Mayorista 49,7% (47% de la venta y 52% del margen),
  Distribuidor 40,7%, Full Service 41,7%, Subdistribuidor 40,9%,
  Cremeros 39,4%, Fitness 38,3%, Público 55,7% (solo 1,4% de la venta),
  Distribuidor 2 35,2%, Socios 35,0%.
- Conclusiones:
  - Mayorista es el motor del negocio.
  - El grupo distribuidor deja ~9 puntos menos que mayorista.
  - El precio al público tiene el mejor margen, pero casi no se usa; es lo
    más parecido al número del reporte anterior.
  - Distribuidor 2 y Socios tienen el margen más bajo (~35%): revisar si
    tienen sentido.
- Aprendí: armar una "tabla madre" con CTE que junta ventas, lista y costo
  por línea; unidades con signo (las devoluciones restan unidades y costo);
  costo = unidades x costo unitario.
- Comprobé: el total de ventas cuadra con la 05c y el margen coincide con
  el de noviembre (45,1%).

### 08 Margen por producto y lista (columnas del reporte anterior)
- Resultado (muestra: lista Mayorista): 115 productos con unidades,
  % del producto, precio, costo, Mc unitario, Mc%, participación y
  ponderación.
- Comprobé: la participación suma 100% y la ponderación suma 49,64%, que
  coincide con el Mc% de Mayorista en la 07 (49,7%, diferencia de redondeo).
- Hallazgos:
  - Vasito Colombia Paq x6 = 32% de la venta mayorista y un tercio de su
    margen.
  - Las paletas de agua dejan 36-40% (el reporte anterior las tenía en 65%).
  - Los de mayor margen (55-60%): Paleta de Agua Fruta, Vaso Sorpresa,
    Choqui Cono, Galleta con Helado, Helado 5 Lts Gourmet. Candidatos a
    promoción.
- Aprendí: funciones de ventana sum() OVER (PARTITION BY ...) para que cada
  fila conozca el total de su grupo sin juntar las filas; x.* para traer
  todas las columnas; las ventanas se calculan en una CTE antes de filtrar,
  porque el WHERE se ejecuta antes que las ventanas.

### 09a Equipos de ventas (sedes) en octubre
- Resultado: 7 equipos; total $628.483.851 (cuadra con la 03).
- Regla de sedes (decidida en noviembre): Sede Norte → Barranquilla;
  Líderes Comerciales → la sede de su ciudad (con columna de canal aparte).
- Por sede: Barranquilla 66%, Cartagena 14%, Santa Marta 11%, Ciénaga 9%.
- Aprendí: la sede está en account_move.team_id → crm_team.

### 09b Margen de contribución por sede
- Resultado: Barranquilla 44,1% (66% de la venta y 64% del margen),
  Cartagena 47,6%, Ciénaga 46,9%, Santa Marta 46,1%.
- Comprobé: ventas, costo y margen total cuadran con la 07 (45,1%).
- Conclusión: Barranquilla tiene el menor margen porque concentra las
  ventas a distribuidores (listas de ~40%).
- Cuidado: es margen de contribución, antes de gastos de sede. Un margen
  más alto no significa más utilidad; eso requiere restar nómina, arriendo,
  energía y servicios de HC (análisis de utilidad, pendiente).
- Aprendí: CASE con IN (...) para agrupar varios códigos en una categoría.

### 10 Exportación de la tabla de hechos a CSV
- Resultado: margen_octubre_2026.csv con 1.443 filas (una por sede + canal
  + lista + producto) y columnas de unidades, ventas, costo y margen.
- Por qué una tabla de hechos: los porcentajes se calculan después en
  Excel, Python y Power BI; exportar porcentajes ya calculados impediría
  volver a sumarlos bien.
- Aprendí: \pset format csv y \o archivo para mandar el resultado a un
  archivo; \! para correr comandos de la terminal desde psql (wc -l para
  contar líneas, head para ver las primeras).
- El CSV se guardó en data/, que no se sube a GitHub.

## 11-dic-2026

## Fase 7: Exportación para Python

### 11 Exportación de datos crudos (ene-nov 2026)
- Resultado: 9 archivos CSV. Ventas: 383.470 líneas de producto (ene-nov
  2026). Compras a HC: 9.162 líneas (desde ene-2025, para la última compra).
  Más las tablas para unir: POS, puente, órdenes, productos, listas y equipos.
- Comprobé: cada archivo tiene filas + 1 línea de encabezado.
- Por qué crudos: las uniones y cálculos se harán en pandas para validar el
  análisis de SQL de forma independiente.
- Problema: al pegar el archivo con varios \o, la terminal web lo juntó en
  una línea y no se ejecutó nada. Solución: \copy (consulta) TO 'archivo'
  CSV HEADER, una exportación por línea.
- Aprendí: \copy para exportar en un paso; \! python3 -m zipfile -c para
  comprimir; ls -lh para ver el tamaño de un archivo.

## Fase 8: Python (pandas)

### Preparación
- Hice: instalé Python 3.14 (Python install manager), pandas e ipykernel,
  y las extensiones Python y Jupyter de VS Code.
- Problema: el comando pip no se reconocía. Solución: py -m pip install,
  que instala en el mismo Python que se usa. Los avisos de "not on PATH"
  no afectan.
- Decidí: hacer Python en mi computador, desde los CSV crudos, y no en el
  Jupyter del servidor de Odoo.sh.

### P1 Cargar las ventas
- Resultado: ventas_lineas.csv cargado: 383.470 filas y 9 columnas, igual
  que el COPY de psql.
- Aprendí: pd.read_csv() convierte un CSV en un DataFrame (tabla de
  pandas); .shape da filas y columnas (como count(*)); .head() muestra las
  primeras filas (como LIMIT 5); .dtypes da el tipo de cada columna.

### P2 Revisar los datos y sus tipos
- Resultado: las columnas tienen los tipos esperados, salvo dos:
  - fecha viene como texto (str): hay que convertirla a fecha.
  - producto_id viene con decimales (float64) en vez de entero: indica que
    hay filas sin producto (NaN).
- Aprendí: en pandas, una columna de enteros con algún vacío (NaN, el NULL
  de SQL) se convierte en decimal automáticamente.
- Por qué importa: en SQL, el JOIN con product_product habría eliminado
  sin avisar las líneas sin producto. pandas lo deja ver en los tipos.

### P3 Convertir la fecha y contar vacíos
- Resultado: fecha convertida a tipo fecha. Solo producto_id tiene vacíos:
  3 de 383.470 líneas. Las demás columnas están completas.
- Aprendí: pd.to_datetime() convierte texto a fecha; df.isna().sum() cuenta
  los vacíos por columna; ventas['columna'] selecciona una columna.

### P4 Líneas sin producto
- Resultado: 3 líneas sin producto_id, todas con balance 0: ODCA27461 y
  NC1448 (Cartagena, 25-oct) y ODSM17638 (Santa Marta, 7-mar).
- Conclusión: no afectan ventas ni margen. Se pueden dejar o excluir sin
  cambiar ningún total.
- Coincidencia: ODCA27461 es la misma factura "sin origen" de la consulta
  05b de SQL (hecha a mano por la sede Cartagena).
- Aprendí: df[df['columna'].isna()] filtra las filas vacías; es el
  WHERE columna IS NULL de SQL.

### P5 Validación de la venta neta de octubre
- Resultado: facturas $645.755.267, notas crédito -$17.271.417, neto
  $628.483.850. Igual que en SQL (01, 02 y 03).
- Aprendí: filtrar con dos condiciones usando & (el AND de SQL), cada una
  entre paréntesis; crear una columna nueva (octubre['venta'] = ...);
  groupby('columna')['valor'].sum() es el GROUP BY de SQL; .copy() para
  trabajar sobre una tabla independiente.

### P6 Venta por tipo de producto
- Resultado: helado $605.936.391, reventa $18.218.459, domicilios $4.329.000.
  Igual a la 04c de SQL.
- Aprendí: merge(..., on=..., how='left') es el LEFT JOIN de pandas;
  fillna('') es el COALESCE; .str.replace('\u200b', '') quita el carácter
  invisible (el chr(8203) de SQL); .str.startswith() es el LIKE 'texto%';
  df.loc[condición, 'columna'] = valor reemplaza por partes, como un CASE WHEN.

### P7 Lista de precios de cada venta de helado
- Resultado: ventas por lista idénticas a la 05d de SQL (Mayorista
  $285.748.898, Distribuidor $188.101.538, ..., sin lista $709.664).
- Comprobé: el merge no duplicó filas (32.079 antes y después).
- Hallazgo: Python tiene 32.079 líneas de helado y SQL 32.077. Las 2 de más
  son las líneas sin producto de octubre: el JOIN de SQL las eliminó en
  silencio y el merge left de pandas las conservó. Valen 0, así que no
  cambian montos. Hacer el análisis con dos herramientas hace visibles
  estas diferencias.
- Aprendí: encadenar varios merge; groupby(..., as_index=False) y .min()
  para tener una sola fila por grupo ("agrupar antes de unir");
  .rename(columns={...}) como un AS; fillna(otra_columna) es el COALESCE de
  dos columnas; dropna=False para no esconder los vacíos al agrupar;
  len() para contar filas.

### P8 Costo de cada producto
- Resultado: 32.079 líneas; solo 2 sin costo (las sin producto, valor $0).
  Toda la venta de helado tiene costo (de octubre o de la última compra).
- Hallazgo importante: la primera vez salieron 0 líneas sin costo, cuando
  debían ser 2. El archivo de compras tiene 31 líneas sin producto (servicios
  de HC). pandas.merge empareja NaN con NaN (SQL no: NULL = NULL no es
  verdadero), así que las ventas sin producto recibían un servicio de
  millones como costo. En octubre se cancelaba (factura +1 y nota crédito -1),
  pero en otro mes habría inflado el costo. Corrección:
  compras.dropna(subset=['producto_id']) antes de calcular.
- Problema: al volver a correr solo esta celda salió KeyError: 'costo_oct'.
  El merge repetido creó costo_oct_x y costo_oct_y. Solución: correr desde
  el paso 6 (o Run All). En Jupyter importa el orden en que se corren las
  celdas.
- Aprendí: sort_values() + drop_duplicates(keep='last') es el DISTINCT ON de
  SQL; groupby con dos columnas [['a', 'b']]; KeyError = no existe una
  columna con ese nombre; dropna(subset=[...]) elimina filas con vacíos.

### P9 Margen de contribución por lista (Python)
- Resultado: ventas $605.936.391, costo $332.888.711, Mc $273.047.680,
  Mc% 45,1%. Cada lista coincide con la consulta 07 de SQL.
- Conclusión: Python reproduce exactamente el análisis de SQL desde los
  datos crudos. Es la validación más fuerte del proyecto: dos herramientas,
  mismo número.
- Aprendí: .where(condición, otro) es un CASE WHEN; .reset_index() devuelve
  la columna de agrupación a columna normal; los porcentajes se calculan
  después de sumar, nunca promediando filas;
  pd.options.display.float_format para mostrar números sin notación
  científica.

### P10 Margen de contribución por sede (Python)
- Resultado: Barranquilla 44,1%, Cartagena 47,6%, Ciénaga 46,9%,
  Santa Marta 46,1%. Igual a la 09b de SQL; ninguna venta quedó sin sede.
- Aprendí: un diccionario {clave: valor} como tabla de equivalencias y
  .map() para aplicarlo (como un BUSCARV o un CASE WHEN).
- Detalle: el formato '{:,.0f}' muestra 0 decimales en todo, incluidos los
  porcentajes; con '{:,.1f}' se ve un decimal.

### P11 Función para calcular el margen de cualquier mes
- Resultado: lineas_helado_mes(inicio, fin) junta los pasos 4 a 8. Probada
  con octubre: 45,1%, igual que antes.
- Aprendí: def para definir una función (una receta que recibe datos y
  devuelve un resultado); la indentación marca qué es parte de la función;
  return devuelve el resultado; ~ es NOT; str.startswith((a, b)) revisa
  varias opciones a la vez; # para comentarios.
- Por qué importa: con la función, el análisis de un mes se repite para
  cualquier otro sin reescribir código.

### P12 Margen mes a mes (ene-nov 2026)
- Resultado: Mc% entre 43,7% (marzo) y 49,7% (abril). Primer trimestre
  43,7%-44,9%; mayo-septiembre 46,1%-47,2%; octubre-noviembre ~45%.
  Abril: mayor venta ($788 M) y mayor margen.
- Controles: enero tiene $4.992.202 de venta sin costo (sin compras
  previas registradas; las compras empiezan en may-2025), lo que infla su
  margen ~0,4 puntos. Agosto tiene -$1.815.966 de notas crédito sin lista.
- Comprobé: octubre da otra vez 45,1% dentro del ciclo.
- Nota de método: el costo por unidad x unidades vendidas no se afecta por
  las preferenciales de comienzo de año (compras que no se facturaron).
- Aprendí: pd.date_range(..., freq='MS') para generar los meses; ciclo
  for; pd.offsets.MonthEnd(0) para el último día del mes; lista.append()
  para acumular resultados; pd.DataFrame(lista de diccionarios) para
  armar la tabla final; strftime para dar formato a una fecha.
- Pendiente: investigar la venta sin costo de enero y explicar abril y el
  primer trimestre.

### P13 Productos de enero sin costo
- Resultado: Balón Colombia Paq X 12 (212 paquetes, $4.992.000) e Impuesto
  bolsa plástica ($201,68).
- Hallazgo 1: el paquete x12 nunca se compró con ese código. Hipótesis: se
  compra por unidad (100-20-009) y se vende en paquete. Costo estimado
  12 x $1.243,17 = $14.918; margen ~37% (hoy cuenta como 100%).
  Pendiente: confirmar con la empresa cómo se arma ese paquete.
- Hallazgo 2: el impuesto de bolsa (400-) se coló como helado. La regla
  "todo menos domicilios y reventa" deja pasar cualquier código nuevo.
- Decidí: cambiar a una regla que incluye en vez de excluir: helado =
  códigos 100- excepto 100-57-. Más segura cuando aparecen códigos nuevos.
- Aprendí: groupby con dos columnas (['codigo', 'producto']).

### P14 Regla de helado corregida
- Resultado: con la regla "100- excepto 100-57-", octubre da 32.077 líneas
  (igual que SQL), $605.936.391 de ventas y 45,1%.
- Comprobé: el cambio no movió ningún peso en octubre; solo sacó las 2
  líneas sin producto (valor $0), que ahora coinciden con SQL.
- Aprendí: combinar condiciones con & (AND) y ~ (NOT) en un filtro.

### P15 Resumen mensual con la regla corregida
- Resultado: mismos márgenes por mes. Enero queda con $4.992.000 de venta
  sin costo (solo el paquete x12 de balones); se fue el impuesto de bolsa.
- Pendiente: confirmar el costo del paquete x12 y revisar la venta sin
  costo de febrero y marzo.

### P16 Mezcla de listas y margen por grupo, mes a mes
- Resultado: abril combinó más venta por Mayorista (51,6% vs. 41-45% en
  ene-mar) y mayor margen en cada grupo (Mayorista 55,1%, distribuidor
  44,0%). El primer trimestre tuvo más peso del grupo distribuidor (hasta
  57%) y márgenes más bajos por grupo.
- Hallazgo: el margen por grupo sube en abril y se mantiene hasta
  septiembre; desde octubre baja en todas las listas a la vez.
- Hipótesis: aumento de precios en abril y aumento del costo de HC en
  octubre. Falta confirmarlo separando precio y costo.
- Aprendí: pd.concat() para unir tablas una debajo de otra; pivot_table()
  es la tabla dinámica de Excel; .sum(axis=1) suma por fila; .div(...,
  axis=0) divide cada fila por su total; display() para mostrar varias
  tablas en una celda.

### P17 Precio y costo promedio por mes (lista Mayorista)
- Resultado: el costo de HC es casi constante todo el año. En abril sube el
  precio de los 4 productos (Vasito +27%, Mini Choqui +15%, Choqui Cono +5%,
  Paleta +25%). En octubre el Vasito baja a $6.046 (vuelve en noviembre) y
  la paleta de agua baja todo el año hasta $500.
- Conclusión: el margen se mueve por los precios de venta, no por el costo.
  La hipótesis de un aumento de costo en octubre quedó descartada por los
  datos.
- Hallazgo para el negocio: la paleta de agua se vende hoy más barata que en
  enero, con el mismo costo; su margen bajó de ~64% a ~40%.
- Preguntas para la empresa: aumento de precios de abril, promoción del
  Vasito en octubre y baja de precio de la paleta de agua.
- Aprendí: .isin(lista) es el IN de SQL; == para comparar; aislar una
  variable (una sola lista) para que la comparación sea justa; una
  hipótesis se confirma o se descarta con datos.

### P18 Costo del Balón Colombia Paq x12
- Regla (confirmada con la empresa): el paquete x12 es la caja de 12 balones
  que también se venden por unidad (100-20-009). Costo del paquete = 12 x
  costo del balón por unidad del mes (o de su última compra).
- Resultado: enero 44,9% → 44,3% y febrero 44,0% → 43,9%. Ya no hay venta
  sin costo en enero ni en marzo. Queda $3.503 en febrero (Paleta de Agua
  Fruta Especial, sin compra registrada); se deja documentado.
- Lección: una venta sin costo cuenta como margen del 100% e infla el
  resultado; los controles de calidad del resumen mensual la detectaron.
- Aprendí: merge con how='outer' (FULL OUTER JOIN); .iloc[0] para tomar el
  primer valor; if para hacer algo solo cuando se cumple una condición.
- Problema: al pegar la función salió IndentationError (espacios antes de
  def). En Python la indentación es parte del código.

### P19 Precio diario del Vasito

**Apliqué:** creé la función `precio_diario()`. Usa `lineas_helado_mes()`, filtra un producto y una lista, agrupa por fecha y calcula el precio promedio por día. La corrí para dos periodos: del 20-mar al 10-may y del 25-sep al 10-nov.

**Aprendí:**
- Una función puede usar otra que ya escribí, así no repito código.
- Un promedio mensual puede engañar: una sola venta grande lo mueve todo. Al bajar al detalle por día se ve qué pasó.

**Comprobé:**
- El aumento de precio fue el 1-abr-2026: de $5.546 a $7.059 sin IVA (+27,3%).
- En octubre el precio de lista se mantuvo en $7.059. El 22-oct hubo una venta de 7.329 unidades a $4.971, que es el 48% de las unidades del mes y baja el promedio a $6.046, el mismo valor del paso 15.
- El 28-abr hubo otra venta parecida: 7.096 unidades a $5.701.
- Frente al precio de lista, esa venta del 22-oct dejó de facturar unos $15,3 millones.

**Pendiente:** averiguar si las ventas del 28-abr y del 22-oct fueron al mismo cliente, y preguntar en la empresa si ese precio especial está autorizado.

### P20 Facturas detrás de las ventas grandes

**Apliqué:** creé la función `ventas_del_dia()`, que agrupa las líneas de un día por `documento_id` y las ordena de mayor a menor con `sort_values(ascending=False)` y `head(5)`.

**Aprendí:** si agrupo por documento, puedo pasar de "el día tuvo un precio raro" a saber "cuál factura lo causó", y así sé exactamente qué buscar en Odoo.

**Comprobé:**
- 28-abr: la factura 5081164 tiene 6.651 unidades a $5.647, y la 5081799 tiene 155 unidades al mismo precio especial.
- 22-oct: la factura 5461758 tiene 7.227 unidades a $4.941.
- En los dos días, las demás facturas van al precio de lista ($7.059).

**Pendiente:** ver en Odoo el cliente, el vendedor y el descuento de esas 3 facturas, sin publicar nombres.


### P21 Facturas de las ventas grandes en Odoo

**Apliqué:** consulta SQL en producción (solo lectura), `sql/12_large_sale_invoices.sql`: encabezado de las facturas (cliente, equipo, vendedor) y la línea del Vasito (`price_unit`, `discount`).

**Aprendí:**
- Un descuento se puede dar de dos formas en Odoo: con el campo `discount` o cambiando `price_unit`. Las dos bajan la venta, pero solo la primera deja rastro claro.
- Para revisar descuentos no basta con mirar `discount`: hay que comparar el precio cobrado con el precio de lista.

**Comprobé:**
- Las 3 facturas son del mismo cliente, la misma caja y el mismo vendedor.
- Abril: $8.400 con 20% de descuento = $5.647 sin IVA, igual que en el paso 18.
- Octubre: $5.880 sin descuento = $4.941 sin IVA, igual que en el paso 18.
- Venta no facturada frente a la lista: unos $9,6 M (abril) y $15,3 M (octubre).

**Pendiente:** preguntar si el precio de este cliente está autorizado y si la caja permite cambiar precios a mano.

### P22 Margen de las ventas grandes del Vasito

**Apliqué:** creé la función `margen_vasito()`, que separa las ventas del Vasito Mayorista en dos grupos ("Cliente A" y "Resto Mayorista") con `isin()` y `map()`, y calcula precio, costo y Mc% de cada grupo.

**Aprendí:**
- Con `isin()` puedo marcar filas según una lista de valores, y con `map()` convertir ese True/False en etiquetas que se puedan leer.
- Un descuento grande no siempre deja pérdida, pero sí reduce mucho la ganancia por unidad: en octubre Cliente A dejó $2.077 por unidad, contra $4.195 del resto.

**Comprobé:**
- Costo por unidad igual en los dos grupos (~$2.862): la diferencia es solo de precio.
- Mc% de Cliente A: 49,3% en abril y 42,0% en octubre. Resto Mayorista: 58,7% y 59,4%.
- Si la venta del 22-oct hubiera sido a precio de lista, habría $15,3 M más de margen y el Mc% de octubre sería ~46,4% en vez de 45,1%.

**Pendiente:** preguntar en la empresa si el precio de Cliente A está autorizado y por qué subió de 20% a 30%.

### P23 Tabla de hechos para Power BI

**Apliqué:** un ciclo sobre los 11 meses que llama a `lineas_helado_mes()`, une todo con `pd.concat`, pone la sede con un diccionario (`map`) y el nombre de la lista con `merge`, y resume con `groupby` por mes, sede, lista y producto. Revisé el caso raro con `loc` y con `equipos.csv`.

**Aprendí:**
- Una tabla de hechos guarda cantidades que se pueden sumar (unidades, venta, costo). Los porcentajes no van ahí, porque no se suman: se calculan en la herramienta de visualización.
- Con `fillna('Otra')` aparecen los casos que no encajan en el diccionario, en vez de perderse sin que me dé cuenta.
- Cuando dos datos se contradicen (el equipo dice Santa Marta/Ciénaga y el diario dice Barranquilla), es mejor dejarlo marcado que inventar una sede.

**Comprobé:**
- Los totales por mes son iguales al paso 11 (por ejemplo, octubre: $605.936.391, Mc% 45,1%).
- Resultado: 14.045 filas.
- 1 línea quedó en "Otra": equipo 47 en una factura ODBQ del 27-nov-2026, por $46.387 (0,01% de noviembre).

**Pendiente:** preguntar por qué una factura de Barranquilla quedó con el equipo de líderes comerciales de Santa Marta y Ciénaga. Puede venir de la migración a Odoo 19 o del vendedor que se asignó.

### P24 Exportar la tabla de hechos

**Apliqué:** `to_csv` con `index=False` y `encoding='utf-8-sig'`. Redondeé los montos a enteros con `round(0).astype('int64')` y agregué una columna `fecha` (primer día del mes).

**Aprendí:**
- El separador decimal puede dañar una importación: en Colombia es coma y en Python es punto. Al exportar números enteros se evita el problema.
- `utf-8-sig` hace que Excel y Power BI lean bien las tildes.

**Comprobé:**
- 14.045 filas y 9 columnas.
- Venta $6.517.369.204 y costo $3.515.073.832, iguales a la suma de los 11 meses del paso 11. Mc% del año: 46,1%.

### P25 Cargar la tabla de hechos en Power BI

**Apliqué:** instalé Power BI Desktop (gratis, desde la Microsoft Store). Cargué `data/hechos_margen_2026.csv` con Get data → Text/CSV y revisé los tipos de datos en Power Query (Transform data). Guardé el archivo como `powerbi/margen_2026.pbix` y agregué `*.pbix` al `.gitignore`.

**Aprendí:**
- Power Query es el editor donde se revisan y limpian los datos antes de usarlos en el informe.
- Power BI adivina el tipo de cada columna y se puede equivocar: convirtió `mes` (`2026-01`) en fecha. Lo corregí a texto con **Replace current**, que arregla el paso donde adivinó mal. Con "Add new step" habría convertido a texto la fecha ya dañada.
- Un `.pbix` guarda los datos adentro, así que tiene que tratarse igual que los CSV: no se sube a GitHub.

**Comprobé:** fecha = Fecha; mes, sede, lista, codigo_limpio y producto = Texto; unidades, venta y costo = Número entero. Ciénaga se ve con tilde (UTF-8).

### P26 Primeras medidas en DAX

**Apliqué:** creé 4 medidas con New measure:
- `Ventas = SUM(hechos_margen_2026[venta])`
- `Costo total = SUM(hechos_margen_2026[costo])`
- `Mc = [Ventas] - [Costo total]`
- `Mc % = DIVIDE([Mc], [Ventas])`

**Aprendí:**
- Una medida se vuelve a calcular según los filtros (mes, sede, lista). Por eso el Mc% va como medida y no como columna en el CSV.
- `DIVIDE` es como dividir con `/`, pero no da error si el denominador es cero.
- En DAX, las columnas se escriben `tabla[columna]` y las medidas `[medida]`.
- Una medida no puede llamarse igual que una columna, aunque cambien las mayúsculas: "Costo" chocó con la columna `costo`, así que la llamé "Costo total".

**Comprobé:** la tabla por mes en Power BI da los mismos Mc% que Python (octubre 45,1%, abril 49,7%) y el total enero–noviembre es igual: venta $6.517.369.204, costo $3.515.073.832, Mc% 46,1%. Los montos mensuales difieren en unos pocos pesos por el redondeo a enteros de cada fila del CSV.

### P27 Primer gráfico y filtro por sede

**Apliqué:** gráfico de línea de `Mc %` por `mes`, ordenado por mes ascendente, con línea recta (Linear) y etiquetas de datos. Agregué un slicer de `sede`.

**Aprendí:**
- Power BI ordena por el valor de la medida si no se le indica otra cosa. Hay que revisar siempre el orden del eje (… → Sort axis).
- Una línea suavizada (Smooth) dibuja valores entre los meses que no existen. Con datos mensuales es mejor la línea recta.
- Un slicer filtra todos los visuales de la página, y las medidas se recalculan solas.

**Comprobé:**
- Cartagena en octubre da 47,6%, igual que el paso 9 de Python.
- Cartagena enero–noviembre: 49,0%; abril: 53,2%.
- Cartagena también cae en octubre (50,5% → 47,6%), aunque la venta a Cliente A fue en Barranquilla: la baja de octubre tiene más de una causa.

### P28 Tarjetas de resumen

**Apliqué:** una tarjeta (Card) con tres medidas: Ventas, Mc y Mc %. Ventas y Mc se muestran en millones; Mc % queda como porcentaje. Cambié el slicer de sede a lista desplegable.

**Aprendí:**
- La tarjeta nueva de Power BI acepta varias medidas en un solo visual. En "Apply settings to" se elige a cuál medida se le aplica cada formato.
- Las unidades (millones) se pueden poner en el visual o en la medida con un formato personalizado (`#,0,,"M"`). En la medida, el formato cambia en todo el informe.

**Comprobé:** con Barranquilla filtrada, las tarjetas dan 3.915 M de ventas, 1.743 M de Mc y 44,5%, iguales al total de la tabla. Barranquilla en octubre: 44,1%, igual que el paso 9 de Python.

### P29 Barras de Mc % por sede

**Apliqué:** gráfico de barras horizontales con `sede` y `Mc %`, con etiquetas de datos. Con **Edit interactions** desconecté el slicer de sede del gráfico de barras, para que siempre muestre las 4 sedes. Excluí "Otra" con un filtro a nivel del visual (Filters on this visual).

**Aprendí:**
- Un slicer filtra todos los visuales de la página. Con Edit interactions se elige cuáles filtra y cuáles no.
- Hacer clic en una barra también filtra la página (cross-filter). Si queda seleccionada y luego elijo otra sede en el slicer, los dos filtros se combinan y no queda ningún dato. Para quitarlo, se hace clic otra vez en la barra.
- Los filtros pueden aplicarse a un visual, a la página o a todas las páginas. Para quitar "Otra" solo del gráfico, el filtro va en el visual.

**Comprobé:** las barras muestran las 4 sedes sin importar el slicer, y Cartagena es la de mayor margen (49,0%) y Barranquilla la de menor (44,5%), igual que en Python.

### P30 Diseño con la marca Helados Colombia

**Apliqué:** tema propio en `powerbi/helados_colombia_theme.json` (azul #1551CC, rojo #E3000F, amarillo #FFD800), importado con Design → Import theme. Franja de título con un rectángulo azul, un text box, el logo y el slicer de sede integrado. Línea amarilla de acento, títulos de los gráficos en español y Mc % en rojo en la tarjeta.

**Aprendí:**
- Un tema de Power BI es un JSON. `dataColors` define los colores de las series, `textClasses` los de títulos y números, y `visualStyles` el fondo de la página. El tema no lleva datos, así que se puede subir a GitHub.
- La identidad de un tablero la dan la cabecera (logo, título, colores) y el orden de los elementos. Poner colores al azar no la da.
- El amarillo sobre fondo blanco no se lee: sirve como acento, no para datos.
- Con View → Selection se maneja el orden de las capas (Bring to front) y se seleccionan elementos tapados.
- Power BI pone títulos automáticos en inglés ("by mes"); hay que cambiarlos a mano.

**Comprobé:** con todo el diseño aplicado, las cifras no cambiaron: Ventas 6.517 M, Mc 3.002 M, Mc % 46,1%.


### P31 Resaltar el máximo y el mínimo

**Apliqué:** medida `Color punto` con variables (`VAR`), `ALLSELECTED`, `MAXX`, `MINX` y `SWITCH(TRUE(), ...)`, que devuelve verde para el mes de mayor Mc %, rojo para el de menor y azul para los demás. La apliqué al color de los marcadores de la línea con formato condicional (fx → Field value). Agregué barras de acento a las tarjetas (azul en Ventas y Mc, rojo en Mc %).

**Aprendí:**
- Una medida puede devolver un texto (un código de color), y Power BI lo usa para dar formato condicional.
- `ALLSELECTED` respeta los filtros del slicer: si elijo una sede, el máximo y el mínimo se calculan solo con esa sede.
- `SWITCH(TRUE(), ...)` funciona como un "si… si no…" con varias condiciones.

**Comprobé:** el máximo es abril (49,7%) y el mínimo es marzo (43,7%), no octubre. Con Cartagena filtrada, los colores se mueven a su propio máximo (abril, 53,2%) y su mínimo (marzo, 45,9%).

**Aprobación:** la empresa aprobó la captura del tablero (con logo y cifras) para el repositorio.

### P32 Slicer de lista

**Apliqué:** copié el slicer de sede, cambié el campo a `lista` y activé la búsqueda. Lo dejé conectado a todos los visuales, incluidas las barras por sede, para comparar las sedes dentro de una misma lista.

**Aprendí:**
- Copiar un visual que ya tiene formato y cambiarle el campo es más rápido que crear uno nuevo.
- Cada slicer tiene sus propias interacciones: el de sede no filtra las barras y el de lista sí.
- Comparar sedes dentro de una misma lista separa el efecto del precio del efecto de la mezcla.

**Comprobé:**
- Tarifa Mayorista en octubre: 49,7%, igual que el paso 8 de Python. Enero–noviembre: 52,1%.
- En Mayorista, Barranquilla da 52,5%, similar a las demás sedes. Su Mc% total más bajo (44,5%) viene de la mezcla de listas, no del precio mayorista.
- Ciénaga tiene el Mc% Mayorista más bajo (49,2%). Pendiente revisar por qué.
### P33 Página de productos

**Apliqué:** página "Productos" con la cabecera copiada y los slicers sincronizados. Nuevas medidas: `Unidades total`, `Precio prom = DIVIDE([Ventas], [Unidades total])` y `Costo prom = DIVIDE([Costo total], [Unidades total])`. Tabla por producto con formato condicional (degradado de rojo a azul en Mc %) y gráfico de dispersión de Ventas contra Mc %, con el tamaño según las unidades y una línea de promedio.

**Aprendí:**
- Los slicers copiados entre páginas se pueden sincronizar: un filtro en una página se aplica también en la otra.
- Un gráfico de dispersión cruza dos medidas y separa los productos en cuadrantes. Los de abajo a la derecha (mucha venta, poco margen) son los que más conviene revisar.
- La línea de promedio de Analytics es un promedio simple entre productos; no es igual al Mc % total, que pondera por ventas.

**Comprobé:**
- Vasito Colombia en Mayorista: costo promedio $2.857, igual que Python.
- En Mayorista, Vaso 200g (49,5%) y Mini Choqui (48,5%) venden mucho y quedan bajo el promedio. Bolis (44,9%) y Helado 18 Lts Sencillo (~38%) tienen el menor margen, pero poco volumen.

### P34 Color por margen en el gráfico de dispersión

**Apliqué:** formato condicional en los marcadores del gráfico de dispersión (Markers → Color → fx), con un degradado de tres colores según `Mc %`: rojo #E3000F, gris #B3B3B3 y azul #1551CC. Límites fijos: 45%, 52% y 56%.

**Aprendí:**
- En el cuadro de fx hay que revisar qué campo se eligió. La primera vez quedó otro campo (la escala iba de 2 a 696) y los colores salieron al revés.
- Con límites automáticos (mínimo y máximo), un solo producto extremo (Paleta de Agua Fruta Especial, 66,7%) hace que casi todo se vea pálido. Fijar los límites con números concentra la escala donde están los productos.
- En una tabla, el color de fondo debe ser suave para que se lea el número. En un gráfico, el color es el dato y puede ser fuerte.
- Los límites fijos están pensados para Mayorista. Con listas de margen más bajo, todo saldrá rojo.
- Actualización (12-dic): cambié los límites a 42%, 46% y 50% para que el gráfico funcione con todas las listas (el total), que es la vista que se muestra en el README. Con los límites de Mayorista, casi todos los productos salían rojos.


**Comprobé:** los productos rojos (Bolis 44,9%, Helado 10 Lts Sencillo 45,6%, Mini Choqui 48,5%, Vaso 200g 49,5%) y los azules (Vasito 55,6%, Paleta de Crema 55,9%) coinciden con la tabla.

### P35 README

**Apliqué:** README con la historia del proyecto: contexto, problema, proceso (SQL → Python → Power BI), reglas de cálculo, comprobaciones, hallazgos, estructura y privacidad.

**Aprendí:** el README es lo primero que ve quien entra al repositorio. Tiene que contar el resultado en una línea y mostrar el tablero arriba, y dejar el detalle técnico para la bitácora.

### P36 Documento de contexto del negocio

**Apliqué:** `docs/01_business_context.md` con las dos empresas, el cálculo del costo (IVA vs ICUI), las sedes, las listas de precios, los códigos de producto y un glosario.

**Aprendí:** un análisis no se entiende sin el contexto del negocio. Por qué el ICUI es costo y el IVA no es justo lo que explica la diferencia con el reporte anterior. Escribirlo me obligó a ordenar reglas que estaban repartidas en la bitácora.


### P37 Capturas finales y ajustes para publicar

**Apliqué:**
- Capturas nuevas del tablero con todas las sedes y listas (`dashboard_summary.png` y `dashboard_products.png`), sin nada seleccionado. Borré las capturas anteriores.
- Tabla de productos ordenada por Ventas, para que arriba queden los productos que más pesan.
- Gráfico de dispersión con límites de color para el total: 42%, 46% y 50%.
- Decidí: color central amarillo (#FFD800) en vez de gris, porque el gris se confundía con el fondo blanco y el amarillo es de la marca. La escala queda rojo → amarillo → azul.
- Anonimicé lo que faltaba: el nombre del cliente en `sql/12`, el de una persona natural en `sql/05`, y cambié el nombre de la persona del reporte anterior por "el reporte anterior".
- README: título duplicado, correo, estructura, imagen de portada y hallazgo de productos.

**Aprendí:**
- Antes de capturar un tablero hay que hacer clic en el fondo. Si no, sale un visual seleccionado o una fila resaltada.
- Una captura debe mostrar lo mismo que dice el texto. La versión filtrada por Mayorista (52,1%) contradecía el 46,1% del README.
- Los límites fijos de un formato condicional dependen del filtro. Si cambia la vista, hay que revisarlos.
- Editar un archivo no borra lo que quedó en commits anteriores. Antes de hacer público el repositorio hay que limpiar el historial.

**Comprobé:**
- Con todas las listas, tres de los cuatro productos que más venden quedan bajo el promedio: Vaso 200g (43,3%), Helado 10 Lts Sencillo (40,9%) y Mini Choqui (43,7%). El Vasito Colombia queda por encima (52,0%).
- Revisión del repositorio: 0 coincidencias de nombres de clientes o personas.

### P38 Publicación con historial limpio y traducción al inglés

**Apliqué:**
- Renombré el repositorio privado original a `helados-margen-contribucion-historial` (respaldo con todo el historial) y publiqué un repositorio público nuevo con un solo commit, para que no quede ningún dato privado en el historial.
- Traduje todo el repositorio al inglés: README (con la versión en español en `README.es.md`), contexto del negocio, bitácora (`logbook.md`, con esta versión en español en `logbook.es.md`), comentarios de los SQL y explicaciones del cuaderno. También traduje los nombres de los archivos; los nombres de columnas y variables quedan en español porque vienen de los datos de la empresa.

**Aprendí:**
- Para publicar un repositorio cuyo historial tenía datos privados, lo más simple es crear uno nuevo con un solo commit y dejar el viejo como respaldo privado.
- Si quiero aplicar a trabajos en inglés, el repositorio tiene que poder leerse en inglés; el README explica los nombres en español que quedan en los datos.

**Comprobé:** el repositorio público tiene el historial limpio, 0 coincidencias de nombres privados, y todos los enlaces e imágenes del README funcionan.
