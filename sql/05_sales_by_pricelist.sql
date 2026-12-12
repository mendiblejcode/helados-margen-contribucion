-- 05_sales_by_pricelist.sql
-- Phase: 4. Exploration
-- Question: Which pricelist was the ice cream sold with in October?
-- Database: production (Odoo 19), read-only
-- Date: 10-Dec-2026

-- 05a-1 What columns does the bridge table sale_order_line_invoice_rel have?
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


-- 05a Do October's invoices come from the POS or from sales orders?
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

-- Result (CONHELA invoices, October 2026, by origin):
-- sales order: 2,027 invoices (26%), COP 420,259,411 (65%)
-- POS:         5,687 invoices (74%), COP 225,161,571 (35%)
-- no origin:       1 invoice,         COP 334,286
-- Total 7,715 invoices, COP 645,755,268 (matches 01).
-- The POS is many small sales (~COP 40,000); sales orders are few and large (~COP 207,000).

-- 05b Which October invoice has no origin (no POS and no sales order)?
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
-- Result: 1 invoice with no origin: ODCA27461 (Cartagena), 25-Oct-2026, COP 334,286,
-- customer_id 5567, created by user 101. It has no pricelist.

-- 05b-1 Who is the customer and who created the invoice with no origin?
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
 ODCA27461 | Customer B (individual) | Sucursal Cartagena
(1 row)*/

-- Result: ODCA27461 was created by the user "Sucursal Cartagena" directly in
-- Accounting, without POS or sales order. Customer: an individual (customer 5567).
-- Process deviation: the branch should invoice through the POS or with a sales order
-- so the pricelist is recorded. In the analysis it goes into the "no pricelist" group.

-- 05c Step 1: October ice cream lines (invoices and credit notes), with a CTE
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
-- Result: 32,077 ice cream lines, COP 605,936,391. Matches 04c:
-- the first step of the CTE (lineas) is built correctly.

-- 05d October ice cream net sales by pricelist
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
-- Result: 20 rows (pricelist x origin). Total 32,077 lines, COP 605,936,390 (matches 05c).
-- By pricelist (both origins): Wholesale (1) 47.2% | Distributor (149) 31.0% |
-- Full Service 6.7% | Sub-distributor 5.1% | Cremeros 4.7% | Fitness 2.1% |
-- Public 1.4% | the rest < 1% each | no origin 0.1% (COP 709,664, 30 lines).
-- The Public pricelist (suggested retail price) is only 1.4%: almost everything is sold at special prices.
-- The duplicate pricelist "Tarifa Mayorista" (id 200) had no sales.

