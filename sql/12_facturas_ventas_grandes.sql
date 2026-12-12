-- 12_facturas_ventas_grandes.sql
-- Origen: cuaderno python/01_margen_octubre.ipynb, pasos 17 y 18.
-- Objetivo: ver cliente, sede, vendedor y descuento de las facturas
-- con ventas grandes de Vasito Colombia (100-20-001) a precio especial:
-- 5081164 y 5081799 (28-abr-2026), 5461758 (22-oct-2026).
-- Se corre en producción en modo solo lectura.

-- 12a: encabezado de las facturas
SELECT m.id, m.name AS factura, m.invoice_date, m.partner_id, p.name AS cliente, t.name->>'es_CO' AS equipo, m.invoice_user_id AS vendedor_id
FROM account_move m
LEFT JOIN res_partner p ON p.id = m.partner_id
LEFT JOIN crm_team t ON t.id = m.team_id
WHERE m.id IN (5081164, 5081799, 5461758);
-- 12b: línea del Vasito en cada factura
SELECT l.move_id, l.quantity, l.price_unit, l.discount, l.balance
FROM account_move_line l
JOIN product_product pp ON pp.id = l.product_id
WHERE l.move_id IN (5081164, 5081799, 5461758)
AND replace(pp.default_code, chr(8203), '') = '100-20-001';

/* Resultado 12a (anonimizado):
   id      | factura   | fecha      | cliente   | equipo                                 | vendedor
   5081164 | ODBQ43181 | 2026-04-28 | Cliente A | Punto de Venta CONHELA Barranquilla 01 | 19
   5081799 | ODBQ43225 | 2026-04-28 | Cliente A | Punto de Venta CONHELA Barranquilla 01 | 19
   5461758 | ODBQ64245 | 2026-10-22 | Cliente A | Punto de Venta CONHELA Barranquilla 01 | 19

   Resultado 12b:
   move_id | quantity | price_unit | discount | balance
   5081164 |  6651.00 |     8400.0 |    20.00 | -37558588.24
   5081799 |   155.00 |     8400.0 |    20.00 |   -875294.12
   5461758 |  7227.00 |     5880.0 |     0.00 | -35709882.35
*/
-- Resultado 12a:
-- Las 3 facturas (5081164, 5081799, 5461758) son del mismo cliente (Cliente A),
-- del mismo punto de venta (Punto de Venta CONHELA Barranquilla 01) y del mismo vendedor.
-- Las tres se facturaron por caja (POS), no como pedido de venta.

-- Resultado 12b:
-- 5081164 | 6.651 und | price_unit 8.400 | discount 20% -> $5.647 sin IVA
-- 5081799 |   155 und | price_unit 8.400 | discount 20% -> $5.647 sin IVA
-- 5461758 | 7.227 und | price_unit 5.880 | discount  0% -> $4.941 sin IVA
-- En abril el descuento quedó en el campo discount. En octubre se cambió
-- el precio unitario a mano (-30%) y el descuento no queda registrado.