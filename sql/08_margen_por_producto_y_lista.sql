-- 08_margen_por_producto_y_lista.sql
-- Fase: 6. Análisis
-- Pregunta: ¿Cuál es el margen de cada producto dentro de cada lista de precios?
--           (columnas del reporte anterior: unidades, % del producto, precio, costo,
--            Mc unitario, Mc%, participación y ponderación)
-- Base: producción (Odoo 19), solo lectura
-- Fecha: 10-dic-2026

-- 08 Margen por producto y lista. Muestra: Mayorista
WITH lineas AS (
    SELECT l.id AS linea_id,
           l.move_id AS documento_id,
           l.product_id AS producto_id,
           -l.balance AS venta,
           CASE WHEN m.move_type = 'out_refund' THEN -l.quantity ELSE l.quantity END AS unidades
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
           li.unidades,
           li.venta,
           COALESCE(lp.lista_id, lv.lista_id) AS lista_id,
           COALESCE(c.costo_unitario, u.costo_unitario) AS costo_unitario
    FROM lineas AS li
    LEFT JOIN lista_pos AS lp ON lp.documento_id = li.documento_id
    LEFT JOIN lista_venta AS lv ON lv.linea_id = li.linea_id
    LEFT JOIN costo AS c ON c.producto_id = li.producto_id
    LEFT JOIN ultima_compra AS u ON u.producto_id = li.producto_id
),
por_producto_lista AS (
    SELECT lista_id,
           producto_id,
           sum(unidades) AS unidades,
           sum(venta) AS venta,
           sum(unidades * costo_unitario) AS costo
    FROM tabla_madre
    GROUP BY lista_id, producto_id
),
con_ventanas AS (
    SELECT x.*,
           sum(x.unidades) OVER (PARTITION BY x.producto_id) AS unidades_producto_total,
           sum(x.venta) OVER (PARTITION BY x.lista_id) AS venta_lista_total
    FROM por_producto_lista AS x
)
SELECT pp.default_code AS codigo,
       pt.name->>'es_CO' AS producto,
       round(v.unidades) AS unidades,
       round(v.unidades / NULLIF(v.unidades_producto_total, 0) * 100, 1) AS pct_unidades_producto,
       round(v.venta / NULLIF(v.unidades, 0), 2) AS precio_sin_iva,
       round(v.costo / NULLIF(v.unidades, 0), 2) AS costo_unitario,
       round((v.venta - v.costo) / NULLIF(v.unidades, 0), 2) AS mc_unitario,
       round((v.venta - v.costo) / NULLIF(v.venta, 0) * 100, 1) AS mc_pct,
       round(v.venta / NULLIF(v.venta_lista_total, 0) * 100, 2) AS participacion_pct,
       round((v.venta - v.costo) / NULLIF(v.venta_lista_total, 0) * 100, 2) AS ponderacion_pct
FROM con_ventanas AS v
JOIN product_product AS pp ON pp.id = v.producto_id
JOIN product_template AS pt ON pt.id = pp.product_tmpl_id
WHERE v.lista_id = 1
ORDER BY v.venta DESC;

/*  codigo   |          producto           | unidades | pct_unidades_producto | precio_sin_iva | costo_unitario | mc_unitario | mc_pct | participacion_pct | ponderacion_pct 
------------+-----------------------------+----------+-----------------------+----------------+----------------+-------------+--------+-------------------+-----------------
 100-20-001 | Vasito Colombia Paq X 6     |    15111 |                  72.0 |        6046.04 |        2864.46 |     3181.58 |   52.6 |             31.97 |           16.82
 100-40-003 | Mini Choqui                 |    20187 |                  40.9 |        1300.65 |         621.58 |      679.06 |   52.2 |              9.19 |            4.80
 100-40-001 | Choqui Cono                 |     7151 |                  26.7 |        1762.59 |         776.98 |      985.61 |   55.9 |              4.41 |            2.47
 100-01-004 | Paleta de agua              |    14729 |                  51.5 |         499.87 |         302.16 |      197.72 |   39.6 |              2.58 |            1.02
 100-01-002 | Paleta de agua              |    14601 |                  50.4 |         499.68 |         310.79 |      188.88 |   37.8 |              2.55 |            0.97
 100-01-005 | Paleta de agua              |    13355 |                  56.6 |         499.58 |         302.16 |      197.42 |   39.5 |              2.33 |            0.92
 100-01-001 | Paleta de agua              |    11469 |                  55.9 |         498.53 |         302.16 |      196.37 |   39.4 |              2.00 |            0.79
 100-01-006 | Paleta de agua              |    10935 |                  52.6 |         498.03 |         319.42 |      178.61 |   35.9 |              1.91 |            0.68
 100-01-003 | Paleta de agua              |     9488 |                  63.0 |         497.56 |         319.42 |      178.13 |   35.8 |              1.65 |            0.59
 100-37-037 | Vaso 200g                   |     1849 |                  32.1 |        2514.74 |        1312.23 |     1202.51 |   47.8 |              1.63 |            0.78
 100-37-036 | Vaso 200g                   |     1816 |                  24.5 |        2496.90 |        1286.33 |     1210.57 |   48.5 |              1.59 |            0.77
 100-37-031 | Vaso 200g                   |     1555 |                  25.2 |        2508.96 |        1294.96 |     1213.99 |   48.4 |              1.37 |            0.66
 100-37-029 | Vaso 200g                   |     1524 |                  31.4 |        2421.87 |        1200.00 |     1221.87 |   50.5 |              1.29 |            0.65
 100-37-032 | Vaso 200g                   |     1375 |                  38.5 |        2434.59 |        1200.00 |     1234.59 |   50.7 |              1.17 |            0.59
 100-43-002 | Galleta con Helado          |     1738 |                  33.7 |        1847.77 |         820.14 |     1027.63 |   55.6 |              1.12 |            0.63
 100-37-028 | Vaso 200g                   |     1236 |                  37.2 |        2511.49 |        1398.56 |     1112.93 |   44.3 |              1.09 |            0.48
 100-43-006 | Galleta con Helado          |     1597 |                  28.3 |        1848.74 |         820.14 |     1028.60 |   55.6 |              1.03 |            0.57
 100-13-001 | Paleta de Coco              |     2002 |                  49.5 |        1434.03 |         733.81 |      700.22 |   48.8 |              1.00 |            0.49
 100-34-003 | Vaso 100g                   |     2138 |                  57.7 |        1312.13 |         733.81 |      578.31 |   44.1 |              0.98 |            0.43
 100-04-003 | Paleta de Agua Fruta        |     2481 |                  77.8 |        1092.44 |         517.99 |      574.45 |   52.6 |              0.95 |            0.50
 100-37-033 | Vaso 200g                   |     1068 |                  28.8 |        2437.37 |        1200.00 |     1237.37 |   50.8 |              0.91 |            0.46
 100-47-011 | Helado 5 Lts                |       81 |                  60.9 |       31932.77 |       16489.21 |    15443.56 |   48.4 |              0.91 |            0.44
 100-37-025 | Vaso 200g                   |     1002 |                  38.0 |        2438.06 |        1200.00 |     1238.06 |   50.8 |              0.85 |            0.43
 100-37-034 | Vaso 200g                   |      957 |                  35.1 |        2521.62 |        1200.00 |     1321.62 |   52.4 |              0.84 |            0.44
 100-49-009 | Helado 10 Lts Sencillo      |       40 |                  13.6 |       58571.43 |       32201.44 |    26369.99 |   45.0 |              0.82 |            0.37
 100-04-009 | Paleta de Agua Fruta        |     1926 |                  59.6 |        1184.19 |         604.32 |      579.88 |   49.0 |              0.80 |            0.39
 100-43-001 | Galleta con Helado          |     1142 |                  21.1 |        1847.42 |         820.14 |     1027.27 |   55.6 |              0.74 |            0.41
 100-37-035 | Vaso 200g                   |      801 |                  36.3 |        2521.01 |        1208.63 |     1312.38 |   52.1 |              0.71 |            0.37
 100-20-009 | Balón Colombia X Und        |      805 |                  66.7 |        2503.47 |        1243.17 |     1260.31 |   50.3 |              0.71 |            0.36
 100-37-027 | Vaso 200g                   |      813 |                  26.3 |        2438.32 |        1200.00 |     1238.32 |   50.8 |              0.69 |            0.35
 100-34-006 | Vaso 100g                   |     1613 |                  60.0 |        1220.33 |         733.81 |      486.52 |   39.9 |              0.69 |            0.27
 100-37-030 | Vaso 200g                   |      752 |                  42.5 |        2425.80 |        1200.00 |     1225.80 |   50.5 |              0.64 |            0.32
 100-47-007 | Helado 5 Lts                |       57 |                  66.3 |       31932.77 |       16489.21 |    15443.56 |   48.4 |              0.64 |            0.31
 100-43-007 | Galleta con Helado          |      941 |                  50.6 |        1846.24 |         949.64 |      896.60 |   48.6 |              0.61 |            0.30
 100-47-014 | Helado 5 Lts                |       44 |                  84.6 |       37815.13 |       18474.82 |    19340.31 |   51.1 |              0.58 |            0.30
 100-47-008 | Helado 5 Lts                |       52 |                  54.2 |       31932.77 |       16618.71 |    15314.07 |   48.0 |              0.58 |            0.28
 100-47-016 | Helado 5 Lts                |       42 |                  67.7 |       37815.13 |       20676.26 |    17138.87 |   45.3 |              0.56 |            0.25
 100-07-007 | Paleta de Crema             |     1783 |                  63.1 |         840.57 |         431.65 |      408.92 |   48.6 |              0.52 |            0.26
 100-25-003 | Vaso Sorpresa 45gr          |      532 |                  61.3 |        2687.18 |        1165.47 |     1521.71 |   56.6 |              0.50 |            0.28
 100-47-013 | Helado 5 Lts                |       43 |                  57.3 |       31932.77 |       16877.70 |    15055.07 |   47.1 |              0.48 |            0.23
 100-07-001 | Paleta de Crema             |     1578 |                  69.1 |         840.60 |         388.49 |      452.11 |   53.8 |              0.46 |            0.25
 100-37-041 | Vaso 200g                   |      543 |                  33.7 |        2437.28 |        1200.00 |     1237.28 |   50.8 |              0.46 |            0.24
 100-10-002 | Paleta Forrada              |     1033 |                  52.5 |        1262.13 |         604.32 |      657.81 |   52.1 |              0.46 |            0.24
 100-47-010 | Helado 5 Lts                |       37 |                  72.5 |       34794.46 |       18129.50 |    16664.96 |   47.9 |              0.45 |            0.22
 100-10-004 | Paleta Forrada              |      974 |                  62.2 |        1260.50 |         604.32 |      656.19 |   52.1 |              0.43 |            0.22
 100-40-005 | Mini Pasas                  |      805 |                  54.1 |        1508.48 |         733.81 |      774.67 |   51.4 |              0.42 |            0.22
 100-47-017 | Helado 5 Lts                |       32 |                  61.5 |       37815.13 |       18992.81 |    18822.32 |   49.8 |              0.42 |            0.21
 100-49-013 | Helado 10 Lts Sencillo      |       20 |                  11.6 |       60168.07 |       32676.26 |    27491.81 |   45.7 |              0.42 |            0.19
 100-07-003 | Paleta de Crema             |     1404 |                  53.2 |         840.34 |         388.49 |      451.85 |   53.8 |              0.41 |            0.22
 100-47-012 | Helado 5 Lts                |       36 |                  62.1 |       31932.77 |       16532.37 |    15400.40 |   48.2 |              0.40 |            0.19
 100-37-045 | Vaso 200g                   |      469 |                  27.9 |        2436.97 |        1200.00 |     1236.97 |   50.8 |              0.40 |            0.20
 100-37-026 | Vaso 200g                   |      465 |                  26.1 |        2440.23 |        1200.00 |     1240.23 |   50.8 |              0.40 |            0.20
 100-43-005 | Galleta con Helado          |      601 |                  36.3 |        1846.78 |         949.64 |      897.14 |   48.6 |              0.39 |            0.19
 100-49-010 | Helado 10 Lts Sencillo      |       18 |                  18.6 |       60410.83 |       32805.76 |    27605.07 |   45.7 |              0.38 |            0.17
 100-07-005 | Paleta de Crema             |     1268 |                  59.8 |         840.34 |         431.65 |      408.68 |   48.6 |              0.37 |            0.18
 100-07-002 | Paleta de Crema             |     1211 |                  54.9 |         840.34 |         431.65 |      408.68 |   48.6 |              0.36 |            0.17
 100-40-002 | Cono Pasas                  |      482 |                  53.4 |        2020.99 |        1001.44 |     1019.55 |   50.4 |              0.34 |            0.17
 100-10-003 | Paleta Forrada              |      761 |                  52.5 |        1260.50 |         604.32 |      656.19 |   52.1 |              0.34 |            0.17
 100-07-006 | Paleta de Crema             |     1129 |                  54.6 |         840.34 |         388.49 |      451.85 |   53.8 |              0.33 |            0.18
 100-43-003 | Galleta con Helado          |      510 |                  14.3 |        1849.73 |         820.14 |     1029.58 |   55.7 |              0.33 |            0.18
 100-47-006 | Helado 5 Lts                |       24 |                  70.6 |       37990.20 |       18043.17 |    19947.03 |   52.5 |              0.32 |            0.17
 100-04-001 | Paleta de Agua Fruta        |      831 |                  87.7 |        1092.44 |         431.65 |      660.78 |   60.5 |              0.32 |            0.19
 100-04-002 | Paleta de Agua Fruta        |      772 |                  91.4 |        1092.44 |         431.65 |      660.78 |   60.5 |              0.30 |            0.18
 100-51-001 | Bolis                       |     1510 |                  49.6 |         546.33 |         328.92 |      217.41 |   39.8 |              0.29 |            0.11
 100-07-004 | Paleta de Crema             |      946 |                  69.2 |         840.78 |         388.49 |      452.29 |   53.8 |              0.28 |            0.15
 100-34-001 | Vaso 100g                   |      439 |                  32.0 |        1598.55 |         733.81 |      864.74 |   54.1 |              0.25 |            0.13
 100-34-008 | Vaso 100g                   |      424 |                  16.7 |        1597.13 |         820.14 |      776.99 |   48.6 |              0.24 |            0.12
 100-01-012 | Paleta de Agua ( Especial ) |     1000 |                 100.0 |         672.27 |         319.42 |      352.84 |   52.5 |              0.24 |            0.12
 100-51-005 | Bolis                       |     1100 |                  47.3 |         546.22 |         292.66 |      253.56 |   46.4 |              0.21 |            0.10
 100-51-002 | Bolis                       |     1012 |                  42.2 |         546.22 |         281.44 |      264.78 |   48.5 |              0.19 |            0.09
 100-04-117 | Paleta de Agua Fruta        |      472 |                  78.8 |        1092.44 |         604.32 |      488.12 |   44.7 |              0.18 |            0.08
 100-34-005 | Vaso 100g                   |      320 |                  20.1 |        1597.30 |         820.14 |      777.15 |   48.7 |              0.18 |            0.09
 100-51-004 | Bolis                       |      923 |                  47.9 |         546.40 |         281.44 |      264.96 |   48.5 |              0.18 |            0.09
 100-51-003 | Bolis                       |      912 |                  49.6 |         546.22 |         281.44 |      264.78 |   48.5 |              0.17 |            0.08
 100-34-009 | Vaso 100g                   |      296 |                  24.9 |        1596.92 |         742.45 |      854.48 |   53.5 |              0.17 |            0.09
 100-34-007 | Vaso 100g                   |      286 |                  20.3 |        1598.11 |         820.14 |      777.96 |   48.7 |              0.16 |            0.08
 100-47-004 | Helado 5 Lts                |       13 |                  76.5 |       31932.77 |       16748.20 |    15184.57 |   47.6 |              0.15 |            0.07
 100-34-002 | Vaso 100g                   |      255 |                  24.3 |        1598.29 |         811.51 |      786.78 |   49.2 |              0.14 |            0.07
 100-34-013 | Vaso 100g                   |      248 |                  28.4 |        1597.32 |         733.81 |      863.50 |   54.1 |              0.14 |            0.07
 100-49-012 | Helado 10 Lts Sencillo      |        6 |                  17.1 |       64705.88 |       36086.33 |    28619.55 |   44.2 |              0.14 |            0.06
 100-37-046 | Vaso 200g                   |      150 |                  69.8 |        2521.01 |        1338.13 |     1182.88 |   46.9 |              0.13 |            0.06
 100-49-032 | Helado 10 Lts Especial      |        5 |                  13.9 |       70588.24 |       34532.37 |    36055.86 |   51.1 |              0.12 |            0.06
 100-04-115 | Paleta de Agua Fruta        |      322 |                  69.0 |        1092.44 |         561.15 |      531.29 |   48.6 |              0.12 |            0.06
 100-01-011 | Paleta de Agua ( Especial ) |      500 |                 100.0 |         672.27 |         310.79 |      361.48 |   53.8 |              0.12 |            0.06
 100-46-007 | Vaso Litro                  |       32 |                  66.7 |       10084.03 |        4964.03 |     5120.00 |   50.8 |              0.11 |            0.06
 100-46-003 | Vaso Litro                  |       30 |                  63.8 |       10140.06 |        4964.03 |     5176.03 |   51.0 |              0.11 |            0.05
 100-47-040 | Helado 5 Lts Gourmet        |        6 |                  28.6 |       50420.17 |       22446.04 |    27974.13 |   55.5 |              0.11 |            0.06
 100-46-006 | Vaso Litro                  |       26 |                  65.0 |       10148.67 |        5482.01 |     4666.66 |   46.0 |              0.09 |            0.04
 100-34-004 | Vaso 100g                   |      154 |                  27.3 |        1597.46 |         733.81 |      863.64 |   54.1 |              0.09 |            0.05
 100-49-014 | Helado 10 Lts Sencillo      |        4 |                   5.6 |       60504.20 |       32244.60 |    28259.60 |   46.7 |              0.08 |            0.04
 100-49-037 | Helado 10 Lts Sencillo      |        4 |                   8.0 |       60504.20 |       32978.42 |    27525.78 |   45.5 |              0.08 |            0.04
 100-46-008 | Vaso Litro                  |       23 |                  67.6 |       10084.03 |        5525.18 |     4558.85 |   45.2 |              0.08 |            0.04
 100-49-003 | Helado 10 Lts Sencillo      |        4 |                   8.0 |       57142.86 |       32892.09 |    24250.77 |   42.4 |              0.08 |            0.03
 100-49-004 | Helado 10 Lts Sencillo      |        4 |                   5.0 |       56302.52 |       32028.78 |    24273.75 |   43.1 |              0.08 |            0.03
 100-01-009 | Paleta de Agua ( Especial ) |      320 |                 100.0 |         672.27 |         319.42 |      352.84 |   52.5 |              0.08 |            0.04
 100-49-017 | Helado 10 Lts Especial      |        3 |                  17.6 |       70588.24 |       33841.73 |    36746.51 |   52.1 |              0.07 |            0.04
 100-04-116 | Paleta de Agua Fruta        |      190 |                  71.4 |        1092.44 |         604.32 |      488.12 |   44.7 |              0.07 |            0.03
 100-46-010 | Vaso Litro                  |       18 |                  52.9 |       10177.40 |        5956.83 |     4220.57 |   41.5 |              0.06 |            0.03
 100-46-001 | Vaso Litro                  |       17 |                  68.0 |       10182.90 |        4964.03 |     5218.87 |   51.3 |              0.06 |            0.03
 100-47-003 | Helado 5 Lts                |        4 |                  28.6 |       37815.13 |       19553.96 |    18261.17 |   48.3 |              0.05 |            0.03
 100-46-002 | Vaso Litro                  |       14 |                  66.7 |       10084.03 |        5482.01 |     4602.02 |   45.6 |              0.05 |            0.02
 100-46-011 | Vaso Litro                  |       13 |                  50.0 |       10084.03 |        5611.51 |     4472.52 |   44.4 |              0.05 |            0.02
 100-49-038 | Helado 10 Lts Sencillo      |        2 |                   6.3 |       60504.20 |       33064.75 |    27439.45 |   45.4 |              0.04 |            0.02
 100-49-015 | Helado 10 Lts Sencillo      |        2 |                   2.8 |       57142.86 |       32503.60 |    24639.26 |   43.1 |              0.04 |            0.02
 100-47-042 | Helado 5 Lts Gourmet        |        2 |                  22.2 |       50420.17 |       22446.04 |    27974.13 |   55.5 |              0.04 |            0.02
 100-47-043 | Helado 5 Lts Gourmet        |        2 |                  10.5 |       50420.17 |       27453.24 |    22966.93 |   45.6 |              0.04 |            0.02
 100-49-030 | Helado 10 Lts Especial      |        1 |                 100.0 |       75630.25 |       36431.65 |    39198.60 |   51.8 |              0.03 |            0.01
 100-49-040 | Helado 10 Lts Gourmet       |        1 |                  25.0 |       73949.58 |       43165.47 |    30784.11 |   41.6 |              0.03 |            0.01
 100-49-023 | Helado 10 Lts Especial      |        1 |                   9.1 |       70588.24 |       34618.71 |    35969.53 |   51.0 |              0.02 |            0.01
 100-49-028 | Helado 10 Lts Especial      |        1 |                   5.9 |       70588.23 |       36776.98 |    33811.25 |   47.9 |              0.02 |            0.01
 100-49-002 | Helado 10 Lts Sencillo      |        1 |                   9.1 |       64705.89 |       35136.69 |    29569.20 |   45.7 |              0.02 |            0.01
 100-49-007 | Helado 10 Lts Sencillo      |        1 |                   4.8 |       64705.88 |       34618.71 |    30087.17 |   46.5 |              0.02 |            0.01
 100-43-008 | Galleta con Helado          |        3 |                 100.0 |        1848.74 |         949.64 |      899.10 |   48.6 |              0.00 |            0.00
 100-04-004 | Paleta de Agua Fruta        |        4 |                 100.0 |        1092.44 |         442.66 |      649.78 |   59.5 |              0.00 |            0.00
 100-47-018 | Helado 5 Lts                |        0 |                       |                |                |             |        |              0.00 |            0.00/*

 -- Resultado (lista Mayorista, octubre 2026): 115 productos.
-- Comprobación: participación suma 100,0% y ponderación suma 49,64% (≈ 49,7% de la 07, por redondeo).
-- Choqui Cono: costo 776,98, igual que la 06g.
-- Vasito Colombia Paq x6: 32% de la venta y 16,8 puntos de los 49,7 del margen de la lista.
-- Paletas de agua: el menor margen entre los grandes (36-40%, a ~$500). El reporte anterior las tenía en 65%.
-- Mayor margen: Paleta de Agua Fruta 60,5%, Vaso Sorpresa 56,6%, Choqui Cono 55,9%, Galleta 55,6%.