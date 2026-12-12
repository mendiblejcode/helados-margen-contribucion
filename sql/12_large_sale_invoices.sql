-- 12_large_sale_invoices.sql
-- Origin: notebook python/01_contribution_margin.ipynb, logbook steps P19 and P20.
-- Goal: see the customer, branch, salesperson and discount of the invoices
-- with large sales of Vasito Colombia (100-20-001) at a special price:
-- 5081164 and 5081799 (28-Apr-2026), 5461758 (22-Oct-2026).
-- Run in production in read-only mode.

-- 12a: invoice headers
SELECT m.id, m.name AS factura, m.invoice_date, m.partner_id, p.name AS cliente, t.name->>'es_CO' AS equipo, m.invoice_user_id AS vendedor_id
FROM account_move m
LEFT JOIN res_partner p ON p.id = m.partner_id
LEFT JOIN crm_team t ON t.id = m.team_id
WHERE m.id IN (5081164, 5081799, 5461758);
-- 12b: the Vasito line on each invoice
SELECT l.move_id, l.quantity, l.price_unit, l.discount, l.balance
FROM account_move_line l
JOIN product_product pp ON pp.id = l.product_id
WHERE l.move_id IN (5081164, 5081799, 5461758)
AND replace(pp.default_code, chr(8203), '') = '100-20-001';

/* Result 12a (anonymized):
   id      | invoice   | date       | customer   | team                                   | salesperson
   5081164 | ODBQ43181 | 2026-04-28 | Customer A | Punto de Venta CONHELA Barranquilla 01 | 19
   5081799 | ODBQ43225 | 2026-04-28 | Customer A | Punto de Venta CONHELA Barranquilla 01 | 19
   5461758 | ODBQ64245 | 2026-10-22 | Customer A | Punto de Venta CONHELA Barranquilla 01 | 19

   Result 12b:
   move_id | quantity | price_unit | discount | balance
   5081164 |  6651.00 |     8400.0 |    20.00 | -37558588.24
   5081799 |   155.00 |     8400.0 |    20.00 |   -875294.12
   5461758 |  7227.00 |     5880.0 |     0.00 | -35709882.35
*/
-- Result 12a:
-- The 3 invoices (5081164, 5081799, 5461758) belong to the same customer (Customer A),
-- the same point of sale (Punto de Venta CONHELA Barranquilla 01) and the same salesperson.
-- All three were invoiced at the register (POS), not as a sales order.

-- Result 12b:
-- 5081164 | 6,651 units | price_unit 8,400 | discount 20% -> COP 5,647 excl. VAT
-- 5081799 |   155 units | price_unit 8,400 | discount 20% -> COP 5,647 excl. VAT
-- 5461758 | 7,227 units | price_unit 5,880 | discount  0% -> COP 4,941 excl. VAT
-- In April the discount was recorded in the discount field. In October the
-- unit price was changed by hand (-30%) and the discount is not recorded.