-- 09_margen_por_sede.sql
-- Fase: 6. Análisis
-- Pregunta: ¿Cuál es el margen de contribución del helado en cada sede?
-- Base: producción (Odoo 19), solo lectura
-- Fecha: 10-dic-2026
-- 09a ¿Qué equipos de ventas (sedes) tienen facturas y notas crédito en octubre?
SELECT m.team_id AS equipo_id,
       COALESCE(t.name->>'es_CO', t.name->>'en_US') AS equipo,
       count(*) AS documentos,
       round(sum(m.amount_untaxed_signed)) AS ventas_sin_iva
FROM account_move AS m
LEFT JOIN crm_team AS t ON t.id = m.team_id
WHERE m.company_id = 36
  AND m.move_type IN ('out_invoice', 'out_refund')
  AND m.state = 'posted'
  AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY m.team_id, equipo
ORDER BY ventas_sin_iva DESC;

/* equipo_id |                      equipo                       | documentos | ventas_sin_iva 
-----------+---------------------------------------------------+------------+----------------
        42 | Punto de Venta CONHELA Barranquilla 01            |       3577 |      391115941
        44 | Punto de Venta CONHELA Cartagena 01               |       1645 |       82067608
        43 | Punto de Venta CONHELA Santa Marta 01             |       1402 |       72004407
        46 | Punto de Venta CONHELA Ciénaga 01                 |        988 |       55742952
        38 | Lideres Comerciales PDV Barranquilla CONHELA      |        169 |       20326000
        41 | Lideres Comerciales PDV Cartagena CONHELA         |         61 |        5603338
        45 | Punto de Venta CONHELA Barranquilla 02 Sede NORTE |         31 |        1623605
(7 rows)*/

-- Resultado: 7 equipos de ventas. Total $628.483.851 (cuadra con la 03).
-- Sedes: Barranquilla = 42 + 38 (Líderes BQ) + 45 (Sede Norte, cerrada) = $413.065.546 (66%)
--        Cartagena = 44 + 41 (Líderes CTG) = $87.670.946 (14%)
--        Santa Marta = 43 = $72.004.407 (11%) 
--        Ciénaga = 46 = $55.742.952 (9%)

-- 09b Margen de contribución de helado por sede, octubre 2026
WITH lineas AS (
    SELECT l.id AS linea_id,
           l.move_id AS documento_id,
           l.product_id AS producto_id,
           -l.balance AS venta,
           CASE WHEN m.move_type = 'out_refund' THEN -l.quantity ELSE l.quantity END AS unidades,
           m.team_id AS equipo_id
    FROM account_move_line AS l
    JOIN account_move AS m ON m.id = l.move_id
    JOIN product_product AS pp ON pp.id = l.product_id
    WHERE m.company_id = 36
      AND m.move_type IN ('out_invoice', 'out_refund')
      AND m.state = 'posted'
      AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
      AND l.display_type = 'product'
      AND replace(COALESCE(pp.default_code, ''), chr(8203), '') NOT LIKE '200-01-%'
      AND COALESCE(pp.default_code, '') NOT LIKE '100-57-%'
),
costo AS (
    SELECT l.product_id AS producto_id,
           sum(l.balance) / NULLIF(sum(l.quantity), 0) * 1.20 AS costo_unitario
    FROM account_move_line AS l
    JOIN account_move AS m ON m.id = l.move_id
    WHERE m.company_id = 36
      AND m.partner_id = 1
      AND m.move_type IN ('in_invoice', 'in_refund')
      AND m.state = 'posted'
      AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
      AND l.display_type = 'product'
    GROUP BY l.product_id
),
ultima_compra AS (
    SELECT DISTINCT ON (l.product_id)
           l.product_id AS producto_id,
           l.balance / NULLIF(l.quantity, 0) * 1.20 AS costo_unitario
    FROM account_move_line AS l
    JOIN account_move AS m ON m.id = l.move_id
    WHERE m.company_id = 36
      AND m.partner_id = 1
      AND m.move_type = 'in_invoice'
      AND m.state = 'posted'
      AND m.invoice_date < '2026-10-01'
      AND l.display_type = 'product'
      AND l.quantity > 0
    ORDER BY l.product_id, m.invoice_date DESC, l.id DESC
),
lista_pos AS (
    SELECT po.account_move AS documento_id,
           min(po.pricelist_id) AS lista_id
    FROM pos_order AS po
    WHERE po.account_move IN (SELECT documento_id FROM lineas)
    GROUP BY po.account_move
),
lista_venta AS (
    SELECT r.invoice_line_id AS linea_id,
           min(so.pricelist_id) AS lista_id
    FROM sale_order_line_invoice_rel AS r
    JOIN sale_order_line AS sol ON sol.id = r.order_line_id
    JOIN sale_order AS so ON so.id = sol.order_id
    WHERE r.invoice_line_id IN (SELECT linea_id FROM lineas)
    GROUP BY r.invoice_line_id
),
tabla_madre AS (
    SELECT li.linea_id,
           li.producto_id,
           li.equipo_id,
           li.unidades,
           li.venta,
           COALESCE(lp.lista_id, lv.lista_id) AS lista_id,
           COALESCE(c.costo_unitario, u.costo_unitario) AS costo_unitario
    FROM lineas AS li
    LEFT JOIN lista_pos AS lp ON lp.documento_id = li.documento_id
    LEFT JOIN lista_venta AS lv ON lv.linea_id = li.linea_id
    LEFT JOIN costo AS c ON c.producto_id = li.producto_id
    LEFT JOIN ultima_compra AS u ON u.producto_id = li.producto_id
)
SELECT CASE
         WHEN t.equipo_id IN (42, 38, 45) THEN 'Barranquilla'
         WHEN t.equipo_id IN (44, 41) THEN 'Cartagena'
         WHEN t.equipo_id = 43 THEN 'Santa Marta'
         WHEN t.equipo_id = 46 THEN 'Ciénaga'
         ELSE 'Sin sede'
       END AS sede,
       round(sum(t.venta)) AS ventas_sin_iva,
       round(sum(t.unidades * t.costo_unitario)) AS costo,
       round(sum(t.venta) - sum(t.unidades * t.costo_unitario)) AS mc,
       round((sum(t.venta) - sum(t.unidades * t.costo_unitario)) / NULLIF(sum(t.venta), 0) * 100, 1) AS mc_pct
FROM tabla_madre AS t
GROUP BY sede
ORDER BY ventas_sin_iva DESC;

-- Resultado (helado de CONHELA, octubre 2026, por sede):
-- Barranquilla: ventas $397.226.876, Mc 44,1% (64% del margen total)
-- Cartagena:    ventas $86.600.147,  Mc 47,6%
-- Santa Marta:  ventas $67.965.659,  Mc 46,1%
-- Ciénaga:      ventas $54.143.708,  Mc 46,9%
-- Total: ventas $605.936.390, costo $332.888.711, Mc 45,1% (cuadra con la 07).
-- Barranquilla tiene el menor margen porque concentra ventas a distribuidores.
-- Es margen de contribución: falta restar los gastos de cada sede para ver la utilidad.