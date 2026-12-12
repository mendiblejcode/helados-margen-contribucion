-- 09_margin_by_branch.sql
-- Phase: 6. Analysis
-- Question: What is the ice cream contribution margin at each branch?
-- Database: production (Odoo 19), read-only
-- Date: 10-Dec-2026
-- 09a Which sales teams (branches) have invoices and credit notes in October?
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

-- Result: 7 sales teams. Total COP 628,483,851 (matches 03).
-- Branches: Barranquilla = 42 + 38 (Barranquilla sales leads) + 45 (Sede Norte, closed) = COP 413,065,546 (66%)
--           Cartagena = 44 + 41 (Cartagena sales leads) = COP 87,670,946 (14%)
--           Santa Marta = 43 = COP 72,004,407 (11%)
--           Ciénaga = 46 = COP 55,742,952 (9%)

-- 09b Ice cream contribution margin by branch, October 2026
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

-- Result (CONHELA ice cream, October 2026, by branch):
-- Barranquilla: sales COP 397,226,876, CM 44.1% (64% of the total margin)
-- Cartagena:    sales COP 86,600,147,  CM 47.6%
-- Santa Marta:  sales COP 67,965,659,  CM 46.1%
-- Ciénaga:      sales COP 54,143,708,  CM 46.9%
-- Total: sales COP 605,936,390, cost COP 332,888,711, CM 45.1% (matches 07).
-- Barranquilla has the lowest margin because it concentrates sales to distributors.
-- This is contribution margin: each branch's expenses still have to be subtracted to see the profit.