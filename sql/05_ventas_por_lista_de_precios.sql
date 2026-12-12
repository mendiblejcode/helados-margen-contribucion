-- 05_ventas_por_lista_de_precios.sql
-- Fase: 4. Exploración
-- Pregunta: ¿A qué lista de precios se vendió el helado en octubre?
-- Base: producción (Odoo 19), solo lectura
-- Fecha: 10-dic-2026

-- 05a-1 ¿Qué columnas tiene la tabla puente sale_order_line_invoice_rel?
SELECT column_name AS  columna,
    data_type AS tipo
FROM information_schema.columns
WHERE table_name = 'sale_order_line_invoice_rel'
ORDER BY ordinal_position;
/*     columna     |  tipo   
-----------------+---------
 invoice_line_id | integer
 order_line_id   | integer
(2 rows)*/

Resultado: conocemos los nombres de las columnas de la tabla puente sale_order_line_invoice_rel, que son invoice_line_id y order_line_id, ambas de tipo integer. Esto nos permitirá entender cómo se relacionan las líneas de factura con las líneas de pedido de venta en Odoo.


-- 05a ¿Las facturas de octubre vienen del POS o de órdenes de venta?
SELECT CASE
         WHEN EXISTS (SELECT 1
                      FROM pos_order AS po
                      WHERE po.account_move = m.id)
           THEN 'punto de venta (POS)'
         WHEN EXISTS (SELECT 1
                      FROM sale_order_line_invoice_rel AS r
                      JOIN account_move_line AS l ON l.id = r.invoice_line_id
                      WHERE l.move_id = m.id)
           THEN 'orden de venta'
         ELSE 'sin origen'
       END                               AS origen,
       count(*)                          AS facturas,
       round(sum(m.amount_untaxed_signed)) AS ventas_sin_iva
FROM account_move AS m
WHERE m.company_id = 36
  AND m.move_type  = 'out_invoice'
  AND m.state      = 'posted'
  AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY origen
ORDER BY ventas_sin_iva DESC;

-- Resultado (facturas de CONHELA, octubre 2026, por origen):
-- orden de venta: 2.027 facturas (26%), $420.259.411 (65%)
-- POS:            5.687 facturas (74%), $225.161.571 (35%)
-- sin origen:         1 factura,           $334.286
-- Total 7.715 facturas, $645.755.268 (cuadra con la 01).
-- El POS son muchas ventas pequeñas (~$40.000); las órdenes de venta, pocas y grandes (~$207.000).

-- 05b ¿Cuál es la factura de octubre sin origen (sin POS ni orden de venta)?
SELECT m.name                          AS factura,
       m.invoice_date                  AS fecha,
       m.partner_id                    AS cliente_id,
       round(m.amount_untaxed_signed)  AS valor_sin_iva,
       m.create_uid                    AS creada_por
FROM account_move AS m
WHERE m.company_id = 36
  AND m.state = 'posted'
  AND m.move_type = 'out_invoice'
  AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
  AND NOT EXISTS (
        SELECT 1
        FROM pos_order AS po
        WHERE po.account_move = m.id)
  AND NOT EXISTS (
        SELECT 1
        FROM sale_order_line_invoice_rel AS r
        JOIN account_move_line AS l ON l.id = r.invoice_line_id
        WHERE l.move_id = m.id);

/*  factura  |   fecha    | cliente_id | valor_sin_iva | creada_por 
-----------+------------+------------+---------------+------------
 ODCA27461 | 2026-10-25 |       5567 |        334286 |        101
(1 row)*/
-- Resultado: 1 factura sin origen: ODCA27461 (Cartagena), 25-oct-2026, $334.286,
-- cliente_id 5567, creada por el usuario 101. No tiene lista de precios.

-- 05b-1 ¿Quién es el cliente y quién creó la factura sin origen?
SELECT m.name        AS factura,
       cli.name      AS cliente,
       usr_p.name    AS creada_por
FROM account_move AS m
JOIN res_partner  AS cli   ON cli.id   = m.partner_id
JOIN res_users    AS usr   ON usr.id   = m.create_uid
JOIN res_partner  AS usr_p ON usr_p.id = usr.partner_id
WHERE m.name = 'ODCA27461';
/*   factura  |               cliente               |     creada_por     
-----------+-------------------------------------+--------------------
 ODCA27461 | Cliente B (persona natural) | Sucursal Cartagena
(1 row)*/

-- Resultado: ODCA27461 la creó el usuario "Sucursal Cartagena" directamente en
-- Contabilidad, sin POS ni orden de venta. Cliente: persona natural (cliente 5567).
-- Desviación de proceso: la sede debe facturar por el POS o con orden de venta
-- para que quede la lista de precios. En el análisis va al grupo "sin lista".

-- 05c Paso 1: líneas de helado de octubre (facturas y notas crédito), con CTE
WITH lineas AS (
    SELECT l.id          AS linea_id,
           l.move_id     AS documento_id,
           l.product_id  AS producto_id,
           -l.balance    AS venta
    FROM account_move_line AS l
    JOIN account_move      AS m  ON m.id  = l.move_id
    JOIN product_product   AS pp ON pp.id = l.product_id
    WHERE m.company_id = 36
      AND m.move_type IN ('out_invoice', 'out_refund')
      AND m.state = 'posted'
      AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
      AND l.display_type = 'product'
      AND replace(COALESCE(pp.default_code, ''), chr(8203), '') NOT LIKE '200-01-%'
      AND COALESCE(pp.default_code, '') NOT LIKE '100-57-%'
)
SELECT count(*)          AS lineas,
       round(sum(venta)) AS ventas_sin_iva
FROM lineas;

/* lineas | ventas_sin_iva 
--------+----------------
  32077 |      605936391
(1 row)*/
-- Resultado: 32.077 líneas de helado, $605.936.391. Cuadra con la 04c:
-- el primer paso de la CTE (lineas) está bien construido.

-- 05d Venta neta de helado de octubre por lista de precios
WITH lineas AS (
    SELECT l.id          AS linea_id,
           l.move_id     AS documento_id,
           l.product_id  AS producto_id,
           -l.balance    AS venta
    FROM account_move_line AS l
    JOIN account_move      AS m  ON m.id  = l.move_id
    JOIN product_product   AS pp ON pp.id = l.product_id
    WHERE m.company_id = 36
      AND m.move_type IN ('out_invoice', 'out_refund')
      AND m.state = 'posted'
      AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
      AND l.display_type = 'product'
      AND replace(COALESCE(pp.default_code, ''), chr(8203), '') NOT LIKE '200-01-%'
      AND COALESCE(pp.default_code, '') NOT LIKE '100-57-%'
),
lista_pos AS (
    SELECT po.account_move    AS documento_id,
           min(po.pricelist_id) AS lista_id
    FROM pos_order AS po
    WHERE po.account_move IN (SELECT documento_id FROM lineas)
    GROUP BY po.account_move
),
lista_venta AS (
    SELECT r.invoice_line_id    AS linea_id,
           min(so.pricelist_id) AS lista_id
    FROM sale_order_line_invoice_rel AS r
    JOIN sale_order_line AS sol ON sol.id = r.order_line_id
    JOIN sale_order      AS so  ON so.id  = sol.order_id
    WHERE r.invoice_line_id IN (SELECT linea_id FROM lineas)
    GROUP BY r.invoice_line_id
)
SELECT COALESCE(lp.lista_id, lv.lista_id)          AS lista_id,
       pl.name->>'es_CO'                           AS lista,
       CASE WHEN lp.lista_id IS NOT NULL THEN 'POS'
            WHEN lv.lista_id IS NOT NULL THEN 'orden de venta'
            ELSE 'sin origen' END                  AS origen,
       count(*)                                    AS lineas,
       round(sum(li.venta))                        AS ventas_sin_iva
FROM lineas AS li
LEFT JOIN lista_pos         AS lp ON lp.documento_id = li.documento_id
LEFT JOIN lista_venta       AS lv ON lv.linea_id     = li.linea_id
LEFT JOIN product_pricelist AS pl ON pl.id = COALESCE(lp.lista_id, lv.lista_id)
GROUP BY 1, 2, 3
ORDER BY ventas_sin_iva DESC;

/* lista_id |                   lista                   |     origen     | lineas | ventas_sin_iva 
----------+-------------------------------------------+----------------+--------+----------------
        1 | Tarifa Mayorista                          | POS            |  17201 |      161900123
      149 | Tarifa Distribuidor                       | orden de venta |   3095 |      161086072
        1 | Tarifa Mayorista                          | orden de venta |   5920 |      123848775
      203 | Full Service                              | orden de venta |    161 |       40695287
      188 | Tarifa Subdistribuidor                    | orden de venta |   1046 |       28267106
      149 | Tarifa Distribuidor                       | POS            |    958 |       27015465
      137 | Tarifa Cremeros                           | orden de venta |    536 |       20722193
      186 | Tarifa Fitness                            | orden de venta |     92 |       10591596
      105 | Tarifa Publico                            | POS            |   2007 |        8208697
      137 | Tarifa Cremeros                           | POS            |    372 |        7735487
      206 | Tarifa Preferencial Cremeros              | orden de venta |    132 |        4587605
      188 | Tarifa Subdistribuidor                    | POS            |    199 |        2657746
      186 | Tarifa Fitness                            | POS            |     51 |        2416302
      189 | Tarifa Venta al Paso                      | POS            |    118 |        2051780
      205 | Tarifa distribuidor 2                     | orden de venta |    104 |        1887731
      190 | Tarifa Horeca                             | orden de venta |     26 |         979076
          |                                           | sin origen     |     30 |         709664
      132 | Tarifa Socios (-20% en Todos los helados) | orden de venta |     18 |         301849
      190 | Tarifa Horeca                             | POS            |      9 |         194508
      132 | Tarifa Socios (-20% en Todos los helados) | POS            |      2 |          79328
(20 rows)*/
-- Resultado: 20 filas (lista x origen). Total 32.077 líneas, $605.936.390 (cuadra con la 05c).
-- Por lista (ambos orígenes): Mayorista (1) 47,2% | Distribuidor (149) 31,0% |
-- Full Service 6,7% | Subdistribuidor 5,1% | Cremeros 4,7% | Fitness 2,1% |
-- Publico 1,4% | resto < 1% cada una | sin origen 0,1% ($709.664, 30 líneas).
-- La Tarifa Publico (precio sugerido) es solo el 1,4%: casi todo se vende con precios especiales.
-- La lista duplicada "Tarifa Mayorista" (id 200) no tuvo ventas.

