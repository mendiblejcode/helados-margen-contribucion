-- 06_costo_compras_a_hc.sql
-- Fase: 5. Costo
-- Pregunta: ¿Cuánto le cuesta a CONHELA cada producto (base de HC + ICUI)?
-- Base: producción (Odoo 19), solo lectura
-- Fecha: 10-dic-2026

-- 06a ¿Cuál es el contacto (partner) de cada empresa?
SELECT c.id AS empresa_id,
       c.name AS empresa,
       c.partner_id AS contacto_id
FROM res_company AS c
ORDER BY c.id;

/* empresa_id |         empresa         | contacto_id 
------------+-------------------------+-------------
          1 | HELADOS COLOMBIA S.A.S. |           1
          2 | HELACOL S.A.S.          |           8
         35 | CONHELA G.              |       86383
         36 | CONHELA S.A.S           |      115025*/

-- Resultado: HELADOS COLOMBIA S.A.S. (empresa 1) tiene contacto_id = 1.
-- En las facturas de compra de CONHELA, HC aparece como partner_id = 1.

-- 06b Compras de CONHELA a HC en octubre 2026

SELECT move_type,
       count(*) AS documentos,
       round(sum(amount_untaxed_signed)) AS valor_sin_iva
FROM account_move
WHERE company_id = 36
  AND partner_id = 1
  AND move_type IN ('in_invoice', 'in_refund')
  AND state = 'posted'
  AND invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY move_type;

/*move_type  | documentos | valor_sin_iva 
------------+------------+---------------
 in_invoice |          7 |    -417616145
(1 row)*/

-- Resultado: CONHELA registró 7 facturas de compra a HC en octubre por -$417.616.145
-- (negativo: es plata que sale). Sin notas crédito de HC.
-- No cuadra con las ventas de HC en octubre (10 facturas, ~$329,6 M): hay que conciliar.

-- 06c Ventas de HC a CONHELA en octubre 2026 (una fila por factura)
SELECT name  AS factura,
       move_type AS tipo,
       invoice_date AS fecha,
       round(amount_untaxed_signed) AS valor_sin_iva
FROM account_move
WHERE company_id = 1
  AND partner_id = 115025
  AND move_type IN ('out_invoice', 'out_refund')
  AND state = 'posted'
  AND invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
ORDER BY invoice_date, name;

/*ORDER BY invoice_date, name;
 factura  |    tipo     |   fecha    | valor_sin_iva 
----------+-------------+------------+---------------
 HCOD1350 | out_invoice | 2026-10-02 |      34101827
 HCOD1351 | out_invoice | 2026-10-10 |      64799260
 HCOD1354 | out_invoice | 2026-10-21 |      96151246
 HCOD1355 | out_invoice | 2026-10-23 |      39072683
 HCOD1356 | out_invoice | 2026-10-28 |      56646154
 HCOD1360 | out_invoice | 2026-10-31 |      36844974
(6 rows)*/

-- Resultado: HC le facturó a CONHELA 6 facturas en octubre por $327.616.144.
-- CONHELA registró 7 compras a HC por $417.616.145: diferencia de 1 factura y $90.000.001.
-- Hipótesis: un cobro fijo de HC a CONHELA (valores de manejo), no compra de helado.

-- 06d Compras de CONHELA a HC en octubre (una fila por factura)
SELECT name AS factura_conhela,
       ref AS factura_hc,
       invoice_date AS fecha,
       round(amount_untaxed_signed) AS valor_sin_iva
FROM account_move
WHERE company_id = 36
  AND partner_id = 1
  AND move_type IN ('in_invoice', 'in_refund')
  AND state = 'posted'
  AND invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
ORDER BY invoice_date, name;
/*  factura_conhela  | factura_hc |   fecha    | valor_sin_iva 
-------------------+------------+------------+---------------
 BILL/2026/10/0018 | HCOD1350   | 2026-10-02 |     -34101827
 BILL/2026/10/0149 | HCOD1351   | 2026-10-10 |     -64799260
 BILL/2026/10/0308 | HCOD1354   | 2026-10-21 |     -96151246
 BILL/2026/10/0324 | HCOD1355   | 2026-10-23 |     -39072683
 BILL/2026/10/0325 | HCOD1356   | 2026-10-28 |     -56646154
 BILL/2026/10/0322 | HCOD1359   | 2026-10-31 |     -90000000
 BILL/2026/10/0355 | HCOD1360   | 2026-10-31 |     -36844974*/

-- Resultado: 7 compras de CONHELA a HC. 6 cuadran al peso con las ventas de HC (06c).
-- La que sobra: BILL/2026/10/0322 = HCOD1359, 31-oct-2026, exactamente $90.000.000.
-- HCOD1359 no aparece en las ventas de HC a CONHELA de octubre (06c): hay que buscarla en HC.

-- 06e ¿Dónde está HCOD1359 y cómo está registrada?
SELECT m.name AS factura,
       m.company_id AS empresa,
       m.partner_id AS partner,
       m.move_type AS tipo,
       m.state AS estado,
       m.invoice_date AS fecha,
       round(m.amount_untaxed_signed) AS valor_sin_iva
FROM account_move AS m
WHERE m.name = 'HCOD1359'
   OR m.ref  = 'HCOD1359';

/*      factura      | empresa | partner |    tipo     | estado |   fecha    | valor_sin_iva 
-------------------+---------+---------+-------------+--------+------------+---------------
 HCOD1359          |       1 |  115025 | out_invoice | posted | 2026-11-01 |      90000000
 BILL/2026/10/0322 |      36 |       1 | in_invoice  | posted | 2026-10-31 |     -90000000
(2 rows)*/

-- Resultado: HCOD1359 existe en las dos empresas con el mismo valor ($90.000.000),
-- pero con fechas distintas: HC la fechó el 1-nov-2026 y CONHELA la registró el 31-oct-2026.
-- Por eso no salió en las ventas de HC de octubre (06c). Problema de corte de periodo entre empresas.

-- 06f ¿Qué productos o servicios cobra HCOD1359?
SELECT pt.name->>'es_CO' AS producto,
       l.name AS descripcion,
       pp.default_code AS codigo,
       l.quantity AS cantidad,
       round(l.price_subtotal) AS subtotal_sin_iva
FROM account_move_line AS l
JOIN account_move AS m  ON m.id  = l.move_id          
JOIN product_product AS pp ON pp.id = l.product_id          
JOIN product_template AS pt ON pt.id = pp.product_tmpl_id   
WHERE m.name = 'HCOD1359'
  AND l.display_type = 'product';
  /*          producto          |        descripcion        |   codigo   | cantidad | subtotal_sin_iva 
----------------------------+---------------------------+------------+----------+------------------
 Producto Genérico Servicio | Mantenimiento             | 200-03-302 |     1.00 |         50250000
 Producto Genérico Servicio | Servicios Administrativos | 200-03-302 |     1.00 |          3750000
 Producto Genérico Servicio | Bodegaje                  | 200-03-302 |     1.00 |         36000000
(3 rows)*/

-- Resultado: los 3 servicios de HCOD1359 son: Mantenimiento $50.250.000, Bodegaje $36.000.000 y Servicios Administrativos $3.750.000.
-- Son los "valores de manejo" que HC le cobra a CONHELA: gastos operativos, no costo de helado.

-- 06g Costo unitario de cada producto de helado (compras de CONHELA a HC, octubre)
SELECT pp.default_code AS codigo,
       pt.name->>'es_CO' AS producto,
       sum(l.quantity) AS unidades_compradas,
       round(sum(l.balance) / NULLIF(sum(l.quantity), 0), 2) AS base_unitaria,
       round(sum(l.balance) / NULLIF(sum(l.quantity), 0) * 1.20, 2) AS costo_unitario
FROM account_move_line AS l
JOIN account_move AS m ON m.id = l.move_id
JOIN product_product AS pp ON pp.id = l.product_id
JOIN product_template AS pt ON pt.id = pp.product_tmpl_id
WHERE m.company_id = 36
  AND m.partner_id = 1
  AND m.move_type IN ('in_invoice', 'in_refund')
  AND m.state = 'posted'
  AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
  AND l.display_type = 'product'
  AND replace(COALESCE(pp.default_code, ''), chr(8203), '') NOT LIKE '200-%'
  AND COALESCE(pp.default_code, '') NOT LIKE '100-57-%'
GROUP BY pp.default_code, pt.name->>'es_CO'
ORDER BY pp.default_code;

/*  codigo   |          producto           | unidades_compradas | base_unitaria | costo_unitario 
------------+-----------------------------+--------------------+---------------+----------------
 100-01-001 | Paleta de agua              |           15789.00 |        251.80 |         302.16
 100-01-002 | Paleta de agua              |           31032.00 |        258.99 |         310.79
 100-01-003 | Paleta de agua              |           16745.00 |        266.19 |         319.42
 100-01-004 | Paleta de agua              |           31200.00 |        251.80 |         302.16
 100-01-005 | Paleta de agua              |           22859.00 |        251.80 |         302.16
 100-01-006 | Paleta de agua              |           21600.00 |        266.19 |         319.42
 100-01-012 | Paleta de Agua ( Especial ) |             500.00 |        266.19 |         319.42
 100-04-001 | Paleta de Agua Fruta        |            1183.00 |        359.71 |         431.65
 100-04-002 | Paleta de Agua Fruta        |            1381.00 |        359.71 |         431.65
 100-04-003 | Paleta de Agua Fruta        |            4118.00 |        431.65 |         517.99
 100-04-009 | Paleta de Agua Fruta        |            6419.00 |        503.60 |         604.32
 100-04-115 | Paleta de Agua Fruta        |             915.00 |        467.63 |         561.15
 100-04-116 | Paleta de Agua Fruta        |             834.00 |        503.60 |         604.32
 100-04-117 | Paleta de Agua Fruta        |             805.00 |        503.60 |         604.32
 100-07-001 | Paleta de Crema             |            2889.00 |        323.74 |         388.49
 100-07-002 | Paleta de Crema             |            2961.00 |        359.71 |         431.65
 100-07-003 | Paleta de Crema             |            2540.00 |        323.74 |         388.49
 100-07-004 | Paleta de Crema             |            1371.00 |        323.74 |         388.49
 100-07-006 | Paleta de Crema             |            3493.00 |        323.74 |         388.49
 100-07-007 | Paleta de Crema             |            2897.00 |        359.71 |         431.65
 100-10-002 | Paleta Forrada              |            2605.00 |        503.60 |         604.32
 100-10-003 | Paleta Forrada              |            2174.00 |        503.60 |         604.32
 100-10-004 | Paleta Forrada              |            2171.00 |        503.60 |         604.32
 100-13-001 | Paleta de Coco              |            3891.00 |        611.51 |         733.81
 100-20-001 | Vasito Colombia Paq X 6     |           30084.00 |       2387.05 |        2864.46
 100-20-003 | Vasito Combi                |            5200.00 |        374.10 |         448.92
 100-20-004 | Vasito Combi                |            1600.00 |        374.10 |         448.92
 100-20-009 | Balón Colombia X Und        |            2400.00 |       1035.97 |        1243.17
 100-25-003 | Vaso Sorpresa 45gr          |            1200.00 |        971.22 |        1165.47
 100-34-001 | Vaso 100g                   |            1600.00 |        611.51 |         733.81
 100-34-002 | Vaso 100g                   |            1200.00 |        676.26 |         811.51
 100-34-003 | Vaso 100g                   |            3600.00 |        611.51 |         733.81
 100-34-004 | Vaso 100g                   |             800.00 |        611.51 |         733.81
 100-34-005 | Vaso 100g                   |            1600.00 |        683.45 |         820.14
 100-34-006 | Vaso 100g                   |            3200.00 |        611.51 |         733.81
 100-34-007 | Vaso 100g                   |             800.00 |        683.45 |         820.14
 100-34-008 | Vaso 100g                   |            3200.00 |        683.45 |         820.14
 100-34-009 | Vaso 100g                   |            1200.00 |        618.71 |         742.45
 100-34-013 | Vaso 100g                   |            1200.00 |        611.51 |         733.81
 100-37-025 | Vaso 200g                   |            3220.00 |       1000.00 |        1200.00
 100-37-026 | Vaso 200g                   |            2300.00 |       1000.00 |        1200.00
 100-37-027 | Vaso 200g                   |            4140.00 |       1000.00 |        1200.00
 100-37-028 | Vaso 200g                   |            3956.00 |       1165.47 |        1398.56
 100-37-029 | Vaso 200g                   |            5980.00 |       1000.00 |        1200.00
 100-37-030 | Vaso 200g                   |            2070.00 |       1000.00 |        1200.00
 100-37-031 | Vaso 200g                   |            5978.00 |       1079.14 |        1294.96
 100-37-032 | Vaso 200g                   |            4600.00 |       1000.00 |        1200.00
 100-37-033 | Vaso 200g                   |            4600.00 |       1000.00 |        1200.00
 100-37-034 | Vaso 200g                   |            2760.00 |       1000.00 |        1200.00
 100-37-035 | Vaso 200g                   |            3220.00 |       1007.19 |        1208.63
 100-37-036 | Vaso 200g                   |            8510.00 |       1071.94 |        1286.33
 100-37-037 | Vaso 200g                   |            5842.00 |       1093.53 |        1312.23
 100-37-041 | Vaso 200g                   |            1840.00 |       1000.00 |        1200.00
 100-37-045 | Vaso 200g                   |            1840.00 |       1000.00 |        1200.00
 100-40-001 | Choqui Cono                 |           22974.00 |        647.48 |         776.98
 100-40-002 | Cono Pasas                  |             636.00 |        834.53 |        1001.44
 100-40-003 | Mini Choqui                 |           58287.00 |        517.99 |         621.58
 100-40-005 | Mini Pasas                  |            1857.00 |        611.51 |         733.81
 100-43-001 | Galleta con Helado          |            4467.00 |        683.45 |         820.14
 100-43-002 | Galleta con Helado          |            5765.00 |        683.45 |         820.14
 100-43-003 | Galleta con Helado          |            4044.00 |        683.45 |         820.14
 100-43-005 | Galleta con Helado          |            1819.00 |        791.37 |         949.64
 100-43-006 | Galleta con Helado          |            6358.00 |        683.45 |         820.14
 100-43-007 | Galleta con Helado          |            2924.00 |        791.37 |         949.64
 100-46-003 | Vaso Litro                  |              72.00 |       4136.69 |        4964.03
 100-46-006 | Vaso Litro                  |              72.00 |       4568.35 |        5482.01
 100-46-007 | Vaso Litro                  |              72.00 |       4136.69 |        4964.03
 100-46-008 | Vaso Litro                  |              72.00 |       4604.32 |        5525.18
 100-47-003 | Helado 5 Lts                |              30.00 |      16294.96 |       19553.96
 100-47-006 | Helado 5 Lts                |              20.00 |      15035.97 |       18043.17
 100-47-007 | Helado 5 Lts                |              85.00 |      13741.01 |       16489.21
 100-47-008 | Helado 5 Lts                |              90.00 |      13848.92 |       16618.71
 100-47-010 | Helado 5 Lts                |              70.00 |      15107.91 |       18129.50
 100-47-011 | Helado 5 Lts                |             150.00 |      13741.01 |       16489.21
 100-47-012 | Helado 5 Lts                |              60.00 |      13776.98 |       16532.37
 100-47-013 | Helado 5 Lts                |              80.00 |      14064.75 |       16877.70
 100-47-014 | Helado 5 Lts                |              40.00 |      15395.68 |       18474.82
 100-47-016 | Helado 5 Lts                |              80.00 |      17230.22 |       20676.26
 100-47-017 | Helado 5 Lts                |              70.00 |      15827.34 |       18992.81
 100-49-003 | Helado 10 Lts Sencillo      |              80.00 |      27410.07 |       32892.09
 100-49-004 | Helado 10 Lts Sencillo      |             130.00 |      26690.65 |       32028.78
 100-49-008 | Helado 10 Lts Sencillo      |              80.00 |      26906.47 |       32287.77
 100-49-009 | Helado 10 Lts Sencillo      |             290.00 |      26834.53 |       32201.44
 100-49-010 | Helado 10 Lts Sencillo      |             120.00 |      27338.13 |       32805.76
 100-49-012 | Helado 10 Lts Sencillo      |              50.00 |      30071.94 |       36086.33
 100-49-013 | Helado 10 Lts Sencillo      |             230.00 |      27230.22 |       32676.26
 100-49-014 | Helado 10 Lts Sencillo      |             110.00 |      26870.50 |       32244.60
 100-49-015 | Helado 10 Lts Sencillo      |             120.00 |      27086.33 |       32503.60
 100-49-017 | Helado 10 Lts Especial      |              10.00 |      28201.44 |       33841.73
 100-49-023 | Helado 10 Lts Especial      |              50.00 |      28848.92 |       34618.71
 100-49-028 | Helado 10 Lts Especial      |              50.00 |      30647.48 |       36776.98
 100-49-031 | Helado 10 Lts Especial      |              40.00 |      28776.98 |       34532.37
 100-49-032 | Helado 10 Lts Especial      |              70.00 |      28776.98 |       34532.37
 100-49-037 | Helado 10 Lts Sencillo      |              80.00 |      27482.01 |       32978.42
 100-49-038 | Helado 10 Lts Sencillo      |              30.00 |      27553.96 |       33064.75
 100-51-001 | Bolis                       |            1800.00 |        274.10 |         328.92
 100-51-005 | Bolis                       |             900.00 |        243.88 |         292.66
(97 rows)
 */
 
 -- Resultado: 97 productos de helado comprados por CONHELA a HC en octubre, con su costo.
-- Costo = base unitaria x 1,20 (base de HC + ICUI 20%).
-- Comprobación: Choqui Cono base 647,48 / costo 776,98, igual que en noviembre.
-- El costo varía por sabor dentro de una familia: se calcula por producto, no por familia.
-- Paleta de agua 100-01-001: base 251,80 (la cifra que usaba el reporte anterior) / costo real 302,16.

-- 06h ¿Cuánta venta de helado de octubre no tiene costo de octubre?
WITH lineas AS (
    SELECT l.id AS linea_id,
           l.product_id AS producto_id,
           -l.balance AS venta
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
)
SELECT CASE WHEN c.costo_unitario IS NULL THEN 'sin costo de octubre'
            ELSE 'con costo de octubre' END AS tiene_costo,
       count(DISTINCT li.producto_id) AS productos,
       count(*) AS lineas,
       round(sum(li.venta)) AS ventas_sin_iva
FROM lineas AS li
LEFT JOIN costo AS c ON c.producto_id = li.producto_id
GROUP BY tiene_costo;

/*     tiene_costo      | productos | lineas | ventas_sin_iva 
----------------------+-----------+--------+----------------
 con costo de octubre |        97 |  31066 |      594313622
 sin costo de octubre |        22 |   1011 |       11622770
(2 rows)*/

-- Resultado: 97 productos con costo de octubre ($594.313.622, 98,1% de la venta de helado).
-- 22 productos vendidos sin compra en octubre ($11.622.770, 1,9%).
-- Total 32.077 líneas, $605.936.392 (cuadra con la 05c).
-- Sin costo, su margen saldría del 100% e inflaría el margen total: hay que darles un costo.

-- 06i ¿Qué productos se vendieron en octubre sin compra en octubre?
WITH lineas AS (SELECT l.id AS linea_id,
           l.product_id AS producto_id,
           -l.balance AS venta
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
costo AS ( SELECT l.product_id AS producto_id,
           sum(l.balance) / NULLIF(sum(l.quantity), 0) * 1.20 AS costo_unitario
    FROM account_move_line AS l
    JOIN account_move AS m ON m.id = l.move_id
    WHERE m.company_id = 36
      AND m.partner_id = 1
      AND m.move_type IN ('in_invoice', 'in_refund')
      AND m.state = 'posted'
      AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
      AND l.display_type = 'product'
    GROUP BY l.product_id)
SELECT pp.default_code AS codigo,
       pt.name->>'es_CO' AS producto,
       count(*) AS lineas,
       round(sum(li.venta)) AS ventas_sin_iva
FROM lineas AS li
LEFT JOIN costo AS c ON c.producto_id = li.producto_id
JOIN product_product AS pp ON pp.id = li.producto_id
JOIN product_template AS pt ON pt.id = pp.product_tmpl_id
WHERE c.costo_unitario IS NULL                      
GROUP BY pp.default_code, pt.name->>'es_CO'
ORDER BY ventas_sin_iva DESC;

/*   codigo   |          producto           | lineas | ventas_sin_iva 
------------+-----------------------------+--------+----------------
 100-07-005 | Paleta de Crema             |    295 |        1670334
 100-51-002 | Bolis                       |    151 |        1184521
 100-49-007 | Helado 10 Lts Sencillo      |     21 |        1160218
 100-51-004 | Bolis                       |    155 |         957202
 100-47-040 | Helado 5 Lts Gourmet        |     23 |         932773
 100-51-003 | Bolis                       |    146 |         917866
 100-47-043 | Helado 5 Lts Gourmet        |     19 |         815126
 100-49-002 | Helado 10 Lts Sencillo      |     11 |         612798
 100-47-004 | Helado 5 Lts                |     19 |         526889
 100-37-046 | Vaso 200g                   |     69 |         510756
 100-47-042 | Helado 5 Lts Gourmet        |      8 |         394958
 100-01-011 | Paleta de Agua ( Especial ) |      1 |         336134
 100-46-010 | Vaso Litro                  |     25 |         322689
 100-49-040 | Helado 10 Lts Gourmet       |      4 |         295798
 100-46-001 | Vaso Litro                  |     23 |         242017
 100-46-011 | Vaso Litro                  |     19 |         240336
 100-01-009 | Paleta de Agua ( Especial ) |      1 |         215126
 100-46-002 | Vaso Litro                  |     16 |         201681
 100-49-030 | Helado 10 Lts Especial      |      1 |          75630
 100-43-008 | Galleta con Helado          |      1 |           5546
 100-04-004 | Paleta de Agua Fruta        |      1 |           4370
 100-47-018 | Helado 5 Lts                |      2 |              0
(22 rows)
*/
-- Resultado: 22 productos vendidos en octubre sin compra ese mes ($11.622.770).
-- Son sabores y presentaciones de poca venta: bolis, helados de 5 y 10 Lts (sobre todo Gourmet), vasos litro y algunos sabores de paletas y vasos. Se compran por lotes que duran varias semanas.
-- 100-47-018 suma $0 (factura y nota crédito que se anulan).
-- Solución: usar el costo de la última compra antes de octubre.

-- 06j Costo de la última compra antes de octubre para los productos sin compra en octubre
WITH lineas AS (SELECT l.id AS linea_id,
           l.product_id AS producto_id,
           -l.balance AS venta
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
costo AS ( SELECT l.product_id AS producto_id,
           sum(l.balance) / NULLIF(sum(l.quantity), 0) * 1.20 AS costo_unitario
    FROM account_move_line AS l
    JOIN account_move AS m ON m.id = l.move_id
    WHERE m.company_id = 36
      AND m.partner_id = 1
      AND m.move_type IN ('in_invoice', 'in_refund')
      AND m.state = 'posted'
      AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
      AND l.display_type = 'product'
    GROUP BY l.product_id),
ultima_compra AS (
    SELECT DISTINCT ON (l.product_id)
           l.product_id AS producto_id,
           m.invoice_date AS fecha_ultima_compra,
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
)
SELECT pp.default_code AS codigo,
       pt.name->>'es_CO' AS producto,
       round(sum(li.venta)) AS ventas_sin_iva,
       u.fecha_ultima_compra,
       round(u.costo_unitario, 2) AS costo_ultima_compra
FROM lineas AS li
LEFT JOIN costo AS c ON c.producto_id = li.producto_id
LEFT JOIN ultima_compra AS u ON u.producto_id = li.producto_id
JOIN product_product AS pp ON pp.id = li.producto_id
JOIN product_template AS pt ON pt.id = pp.product_tmpl_id
WHERE c.costo_unitario IS NULL
GROUP BY pp.default_code, pt.name->>'es_CO', u.fecha_ultima_compra, u.costo_unitario
ORDER BY ventas_sin_iva DESC;

/*   codigo   |          producto           | ventas_sin_iva | fecha_ultima_compra | costo_ultima_compra 
------------+-----------------------------+----------------+---------------------+---------------------
 100-07-005 | Paleta de Crema             |        1670334 | 2026-09-23          |              431.65
 100-51-002 | Bolis                       |        1184521 | 2026-09-25          |              281.44
 100-49-007 | Helado 10 Lts Sencillo      |        1160218 | 2026-09-05          |            34618.71
 100-51-004 | Bolis                       |         957202 | 2026-09-25          |              281.44
 100-47-040 | Helado 5 Lts Gourmet        |         932773 | 2026-09-16          |            22446.04
 100-51-003 | Bolis                       |         917866 | 2026-09-17          |              281.44
 100-47-043 | Helado 5 Lts Gourmet        |         815126 | 2026-09-16          |            27453.24
 100-49-002 | Helado 10 Lts Sencillo      |         612798 | 2026-06-25          |            35136.69
 100-47-004 | Helado 5 Lts                |         526889 | 2026-08-11          |            16748.20
 100-37-046 | Vaso 200g                   |         510756 | 2026-09-22          |             1338.13
 100-47-042 | Helado 5 Lts Gourmet        |         394958 | 2026-09-16          |            22446.04
 100-01-011 | Paleta de Agua ( Especial ) |         336134 | 2026-09-25          |              310.79
 100-46-010 | Vaso Litro                  |         322689 | 2026-09-25          |             5956.83
 100-49-040 | Helado 10 Lts Gourmet       |         295798 | 2026-09-17          |            43165.47
 100-46-001 | Vaso Litro                  |         242017 | 2026-08-13          |             4964.03
 100-46-011 | Vaso Litro                  |         240336 | 2026-09-25          |             5611.51
 100-01-009 | Paleta de Agua ( Especial ) |         215126 | 2026-09-25          |              319.42
 100-46-002 | Vaso Litro                  |         201681 | 2026-09-15          |             5482.01
 100-49-030 | Helado 10 Lts Especial      |          75630 | 2026-08-13          |            36431.65
 100-43-008 | Galleta con Helado          |           5546 | 2026-08-03          |              949.64
 100-04-004 | Paleta de Agua Fruta        |           4370 | 2025-12-05          |              442.66
 100-47-018 | Helado 5 Lts                |              0 | 2026-07-30          |            17697.84
(22 rows)*/
-- Resultado: los 22 productos sin compra en octubre tienen una compra anterior.
-- La mayoría de septiembre; los de 5 y 10 Lts, de junio a agosto (rotan más lento).
-- 100-04-004 tiene la última compra en dic-2025, pero solo vendió $4.370.
-- Con esto, el 100% de la venta de helado de octubre tiene costo.
