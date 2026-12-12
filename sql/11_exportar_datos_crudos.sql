-- 11_exportar_datos_crudos.sql
-- Fase: 7. Exportación para Python
-- Qué hace: exporta los datos crudos de ene-nov 2026 (ventas) y desde ene-2025
--           (compras) para reconstruir el análisis de margen en pandas.
-- Cómo correrlo: en psql, en modo solo lectura, con \pset format csv.
-- Base: producción (Odoo 19), solo lectura
-- Fecha: 11-dic-2026

-- 1) Líneas de producto de facturas y notas crédito de CONHELA, ene-nov 2026
\o ventas_lineas.csv
SELECT l.id AS linea_id,
       l.move_id AS documento_id,
       m.name AS documento,
       m.move_type AS tipo,
       m.invoice_date AS fecha,
       m.team_id AS equipo_id,
       l.product_id AS producto_id,
       l.quantity AS cantidad,
       l.balance AS balance
FROM account_move_line AS l
JOIN account_move AS m ON m.id = l.move_id
WHERE m.company_id = 36
  AND m.move_type IN ('out_invoice', 'out_refund')
  AND m.state = 'posted'
  AND m.invoice_date BETWEEN '2026-01-01' AND '2026-11-30'
  AND l.display_type = 'product';

-- 2) Líneas de compra de CONHELA a HC, desde ene-2025
\o compras_lineas.csv
SELECT l.id AS linea_id,
       m.name AS documento,
       m.ref AS factura_hc,
       m.move_type AS tipo,
       m.invoice_date AS fecha,
       l.product_id AS producto_id,
       l.quantity AS cantidad,
       l.balance AS balance
FROM account_move_line AS l
JOIN account_move AS m ON m.id = l.move_id
WHERE m.company_id = 36
  AND m.partner_id = 1
  AND m.move_type IN ('in_invoice', 'in_refund')
  AND m.state = 'posted'
  AND m.invoice_date BETWEEN '2025-01-01' AND '2026-11-30'
  AND l.display_type = 'product';

-- 3) Facturas del POS con su lista de precios
\o pos_facturas.csv
SELECT po.account_move AS documento_id,
       po.pricelist_id AS lista_id
FROM pos_order AS po
JOIN account_move AS m ON m.id = po.account_move
WHERE m.company_id = 36
  AND m.invoice_date BETWEEN '2026-01-01' AND '2026-11-30';

-- 4) Puente: línea de factura -> línea de orden de venta
\o puente_ventas.csv
SELECT r.invoice_line_id AS linea_id,
       r.order_line_id
FROM sale_order_line_invoice_rel AS r
JOIN account_move_line AS l ON l.id = r.invoice_line_id
JOIN account_move AS m ON m.id = l.move_id
WHERE m.company_id = 36
  AND m.invoice_date BETWEEN '2026-01-01' AND '2026-11-30';

-- 5) Líneas de orden de venta -> orden
\o ordenes_lineas.csv
SELECT sol.id AS order_line_id,
       sol.order_id
FROM sale_order_line AS sol
WHERE sol.company_id = 36;

-- 6) Órdenes de venta -> lista de precios
\o ordenes.csv
SELECT so.id AS order_id,
       so.pricelist_id AS lista_id
FROM sale_order AS so
WHERE so.company_id = 36;

-- 7) Productos
\o productos.csv
SELECT pp.id AS producto_id,
       pp.default_code AS codigo,
       pt.name->>'es_CO' AS producto
FROM product_product AS pp
JOIN product_template AS pt ON pt.id = pp.product_tmpl_id;

-- 8) Listas de precios
\o listas.csv
SELECT pl.id AS lista_id,
       pl.name->>'es_CO' AS lista
FROM product_pricelist AS pl;

-- 9) Equipos de ventas (sedes)
\o equipos.csv
SELECT t.id AS equipo_id,
       COALESCE(t.name->>'es_CO', t.name->>'en_US') AS equipo
FROM crm_team AS t;

\o

-- Exportación (11-dic-2026) con \copy, una línea por archivo:
-- ventas_lineas 383.470 | compras_lineas 9.162 | pos_facturas 65.556 |
-- puente_ventas 136.335 | ordenes_lineas 249.898 | ordenes 39.974 |
-- productos 3.442 | listas 129 | equipos 27
-- Se comprimieron en datos_crudos_2026.zip y se guardaron en data/ (no se sube a GitHub).