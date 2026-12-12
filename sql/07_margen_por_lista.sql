-- 07_margen_por_lista.sql
-- Fase: 6. Análisis
-- Pregunta: ¿Cuál es el margen de contribución real del helado por lista de precios?
-- Base: producción (Odoo 19), solo lectura
-- Fecha: 10-dic-2026

-- 07 Margen de contribución de helado por lista de precios, octubre 2026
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
)
SELECT t.lista_id,
       pl.name->>'es_CO' AS lista,
       round(sum(t.unidades)) AS unidades,
       round(sum(t.venta)) AS ventas_sin_iva,
       round(sum(t.unidades * t.costo_unitario)) AS costo,
       round(sum(t.venta) - sum(t.unidades * t.costo_unitario)) AS mc,
       round((sum(t.venta) - sum(t.unidades * t.costo_unitario)) / NULLIF(sum(t.venta), 0) * 100, 1) AS mc_pct
FROM tabla_madre AS t
LEFT JOIN product_pricelist AS pl ON pl.id = t.lista_id
GROUP BY t.lista_id, pl.name->>'es_CO'
ORDER BY ventas_sin_iva DESC;

/* lista_id |                   lista                   | unidades | ventas_sin_iva |   costo   |    mc     | mc_pct 
----------+-------------------------------------------+----------+----------------+-----------+-----------+--------
        1 | Tarifa Mayorista                          |   177860 |      285748898 | 143793610 | 141955288 |   49.7
      149 | Tarifa Distribuidor                       |   149052 |      188101538 | 111605038 |  76496499 |   40.7
      203 | Full Service                              |    28152 |       40695287 |  23711470 |  16983818 |   41.7
      188 | Tarifa Subdistribuidor                    |    18783 |       30924852 |  18264337 |  12660515 |   40.9
      137 | Tarifa Cremeros                           |     1928 |       28457680 |  17233362 |  11224318 |   39.4
      186 | Tarifa Fitness                            |      442 |       13007899 |   8029390 |   4978509 |   38.3
      105 | Tarifa Publico                            |     2628 |        8208697 |   3633780 |   4574917 |   55.7
      206 | Tarifa Preferencial Cremeros              |      866 |        4587605 |   2809683 |   1777922 |   38.8
      189 | Tarifa Venta al Paso                      |      184 |        2051780 |   1248679 |    803101 |   39.1
      205 | Tarifa distribuidor 2                     |     3070 |        1887731 |   1222878 |    664853 |   35.2
      190 | Tarifa Horeca                             |     1025 |        1173583 |    691290 |    482293 |   41.1
          |                                           |      858 |         709664 |    397597 |    312067 |   44.0
      132 | Tarifa Socios (-20% en Todos los helados) |        8 |         381176 |    247597 |    133579 |   35.0
(13 rows)
*/
-- Resultado (helado de CONHELA, octubre 2026):
-- Ventas $605.936.390 | Costo $332.888.711 | Mc $273.047.679 | Mc% 45,1%
-- Mayorista 49,7% (52% del Mc) | Distribuidor 40,7% | Full Service 41,7% |
-- Subdistribuidor 40,9% | Cremeros 39,4% | Público 55,7% | Distribuidor 2 35,2% | Socios 35,0%.
-- El reporte anterior reportaba 57,7%: el margen real es 45,1%.
