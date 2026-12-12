-- 04_ventas_por_tipo_de_producto.sql
-- Fase: 3. Calidad de datos
-- Pregunta: ¿Cuánto de la venta neta de octubre es helado, conos/accesorios y domicilios?
-- Base: producción (Odoo 19), solo lectura
-- Fecha: 10-dic-2026

-- 04a ¿Qué familias de códigos de producto hay y qué contienen?

SELECT left(pp.default_code, 6) AS familia_codigo,
       count(*) AS productos,
       min(pt.name->>'es_CO') AS ejemplo
FROM product_product AS pp
JOIN product_template AS pt ON pp.product_tmpl_id = pt.id
WHERE pp.default_code IS NOT NULL
GROUP BY familia_codigo
ORDER BY familia_codigo;
/* familia_codigo | productos |                                         ejemplo                                          
----------------+-----------+------------------------------------------------------------------------------------------
 000-00         |         2 | Item de prueba
 100-01         |        13 | Oferta Paleta paga 2 lleve 3 ( 1Paleta de limon - 1Paleta de chicle - 1Paleta de fresa )
 100-04         |        17 | Oferta Mango Biche + Paleta de Agua Chicle
 100-07         |         7 | Paleta de Crema
 100-10         |         5 | Paleta Forrada
 100-13         |         1 | Paleta de Coco
 100-15         |         1 | Paleta de Mango
 100-20         |         9 | Balón Colombia Paq X 12
 100-22         |         3 | Cariñito Postre
 100-25         |         3 | Oferta Vaso Sorpresa x 45gr pague 10 lleve 12
 100-29         |         1 | Vaso Veteado Paq X 4
 100-32         |         2 | Oferta Amor y Amistad Vaso Especial
 100-34         |        14 | Oferta Amor y Amistad Vaso 100
 100-37         |        47 | Kit 3 Vaso 200gr ( Compra 10und y lleve 12und )
 100-40         |         6 | Choqui Cono
 100-43         |        13 | Galleta con Helado
 100-46         |        29 | Kit Vaso Litro
 100-47         |        45 | Helado 5 Lts
 100-48         |        11 | Helado 7 Lts
 100-49         |        44 | Helado 10 Lts Especial
 100-50         |        28 | Helado 18 Lts Especial
 100-51         |         5 | Bolis
 100-54         |        95 | Acido Citrico X 25Kg
 100-55         |       125 | Bolsas 15,75+2,5+2,5*16 Cms Baja Blanco Sin Impr (5 L)
 100-56         |        75 | Balón Semielaborado
 100-57         |        39 | Azúcar (comercializado)
 100-58         |        62 | (Chem-Aqua)Tratamiento Para Caldera X Kg.
 100-59         |        33 | Aditivo
 100-60         |        44 | AFiches Balones
 100-61         |       918 | #0 del Fechador
 100-62         |       115 | AZ tamaño carta
 200-01         |       424 | Domicilio Origen Barranquilla
 200-02         |        58 | Banda antiplagas (Burlete)
 200-03         |       317 | Absorbente de humedad
 200-04         |         1 | Canastilla 001
 300-14         |        43 | AIRE ACONDICIONADO MINISPLIT 24000BTU
 400-01         |         2 | Impuesto bolsa plástica
 ADM            |         1 | Administracion
 Delive         |         1 | Envío estándar
 IMP            |         1 | Imprevistos
 TIPS           |         1 | Propinas
 UTI            |         1 | Utilidad
 ​200-0          |         1 | Domicilio Origen Barranquilla
(43 rows)*/

-- Resultado: 43 familias de códigos (ver tabla).
-- Hay familias de materias primas, insumos y activos (100-54 a 100-62, 300-14) y códigos raros (ADM, TIPS, UTI, IMP, 000-00).
-- Hallazgo: la última fila "200-0" es un domicilio con un carácter invisible delante del código;
-- por eso queda fuera de orden. LIKE '200-%' no lo detectaría.

-- 04b ¿Qué familias de producto aparecen en la venta neta de octubre?
SELECT left(pp.default_code, 6) AS familia_codigo,
       min(pt.name->>'es_CO') AS ejemplo,
       count(*) AS lineas,
       round(sum(-l.balance)) AS ventas_sin_iva
FROM account_move_line AS l
JOIN account_move AS m ON l.move_id = m.id
JOIN product_product AS pp ON l.product_id = pp.id
JOIN product_template AS pt ON pp.product_tmpl_id = pt.id
WHERE m.company_id = 36
  AND m.state = 'posted'
  AND m.move_type IN ('out_invoice', 'out_refund')
  AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
  AND l.display_type = 'product'
GROUP BY familia_codigo
ORDER BY ventas_sin_iva DESC;

 /*familia_codigo |            ejemplo            | lineas | ventas_sin_iva 
----------------+-------------------------------+--------+----------------
 100-20         | Balón Colombia X Und          |   1722 |      131542287
 100-37         | Vaso 200g                     |   8622 |      115771511
 100-40         | Choqui Cono                   |   2680 |      101403493
 100-01         | Paleta de Agua ( Especial )   |   7422 |       67048827
 100-49         | Helado 10 Lts Especial        |   1026 |       61696368
 100-43         | Galleta con Helado            |   2585 |       35766019
 100-47         | Helado 5 Lts                  |    803 |       25511909
 100-34         | Vaso 100g                     |   2051 |       22896422
 100-57         | Cono Dafi Pirulin             |    983 |       18218459
 100-07         | Paleta de Crema               |   2202 |       12230652
 100-04         | Paleta de Agua Fruta          |    770 |       10242345
 100-10         | Paleta Forrada                |    649 |        5861555
 100-51         | Bolis                         |    817 |        5737563
 100-13         | Paleta de Coco                |    405 |        5391633
 200-01         | Domicilio Origen Barranquilla |    681 |        4317000
 100-46         | Vaso Litro                    |    237 |        2631932
 100-25         | Vaso Sorpresa 45gr            |     86 |        2203877
 ​200-0          | Domicilio Origen Barranquilla |      2 |          12000
(18 rows)*/
-- Resultado: 18 familias con ventas en octubre.
-- Helado: 15 familias (100-01 a 100-51) = $605.936.393
-- Reventa (100-57, solo conos): $18.218.459
-- Domicilios (200-01): $4.317.000 + "200-0" invisible: $12.000 = $4.329.000
-- Total = $628.483.852 (cuadra con la 03, diferencia de redondeo).
-- En noviembre el helado dio $605.948.391: incluía por error el domicilio invisible de $12.000. 

-- 04c Venta neta de octubre por tipo de producto 

SELECT CASE 
        WHEN replace(pp.default_code, chr(8203), '') LIKE '200-01-%' THEN 'domicilios'
        WHEN pp.default_code LIKE '100-57-%' THEN 'reventa'
        ELSE 'helado'
    END AS grupo,
    count(*) AS lineas,
    round(sum(-l.balance)) AS ventas_sin_iva
FROM account_move_line AS l
JOIN account_move AS m ON l.move_id = m.id
JOIN product_product AS pp ON l.product_id = pp.id
WHERE m.company_id = 36
  AND m.state = 'posted'
  AND m.move_type IN ('out_invoice', 'out_refund')
  AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
  AND l.display_type = 'product'
GROUP BY grupo
ORDER BY ventas_sin_iva DESC;
/*   grupo    | lineas | ventas_sin_iva 
------------+--------+----------------
 helado     |  32077 |      605936391
 reventa    |    983 |       18218459
 domicilios |    683 |        4329000
(3 rows)*/
-- Resultado (CONHELA, octubre 2026, venta neta por tipo de producto):
-- helado:     32.077 líneas, $605.936.391 (96,4%)
-- reventa:       983 líneas,  $18.218.459 (2,9%)
-- domicilios:    683 líneas,   $4.329.000 (0,7%)
-- Total = $628.483.850 (cuadra exacto con la 03).
-- El replace(..., chr(8203), '') clasificó bien el domicilio con carácter invisible.
-- Base del margen de helado: $605.936.391.