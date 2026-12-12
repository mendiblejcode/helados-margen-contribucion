-- 10_exportar_tabla_margen.sql
-- Fase: 6. Análisis (exportación)
-- Qué hace: exporta la tabla de hechos de margen de helado de octubre
--           (sede + canal + lista + producto: unidades, ventas, costo, margen)
--           para Excel, Python y Power BI.
-- Base: producción (Odoo 19), solo lectura
-- Fecha: 10-dic-2026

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
       CASE WHEN t.equipo_id IN (38, 41) THEN 'Líderes comerciales'
            ELSE 'Punto de venta' END AS canal,
       t.lista_id,
       COALESCE(pl.name->>'es_CO', 'Sin lista') AS lista,
       pp.default_code AS codigo,
       left(pp.default_code, 6) AS familia,
       pt.name->>'es_CO' AS producto,
       round(sum(t.unidades), 2) AS unidades,
       round(sum(t.venta), 2) AS ventas_sin_iva,
       round(sum(t.unidades * t.costo_unitario), 2) AS costo,
       round(sum(t.venta) - sum(t.unidades * t.costo_unitario), 2) AS mc
FROM tabla_madre AS t
LEFT JOIN product_pricelist AS pl ON pl.id = t.lista_id
JOIN product_product AS pp ON pp.id = t.producto_id
JOIN product_template AS pt ON pt.id = pp.product_tmpl_id
GROUP BY 1, 2, 3, 4, 5, 6, 7
ORDER BY sede, lista, codigo;

-- Exportación (10-dic-2026):
--   \pset format csv
--   \o margen_octubre_2026.csv
--   (consulta 10)
--   \o
--   \pset format aligned
-- Resultado: 1.443 filas (sede + canal + lista + producto) + encabezado.
-- Columnas: sede, canal, lista_id, lista, codigo, familia, producto,
--           unidades, ventas_sin_iva, costo, mc
-- El CSV se guarda en data/ (no se sube a GitHub: datos reales de la empresa).
