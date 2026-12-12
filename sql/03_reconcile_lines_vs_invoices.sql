-- 03_reconcile_lines_vs_invoices.sql
-- Phase: 3. Data quality
-- Question: Do the product lines add up to the same net sales as the
--           invoice totals (COP 628,483,850, accounting criterion)?
-- Database: production (Odoo 19), read-only
-- Date: 10-Dec-2026
SELECT m.move_type,
        count(DISTINCT m.id) AS documentos,
        round(sum(-l.balance), 2) AS ventas_sin_iva
FROM account_move_line AS l
JOIN account_move AS m ON l.move_id = m.id
WHERE m.company_id = 36
    AND m.move_type IN ('out_invoice', 'out_refund')
  AND m.state = 'posted'
  AND m.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
  AND l.display_type = 'product'
GROUP BY m.move_type;
/*  move_type  | documentos | ventas_sin_iva 
-------------+------------+----------------
 out_invoice |       7715 |   645755266.95
 out_refund  |        158 |   -17271416.82
(2 rows)*/
-- Result (CONHELA, October 2026, product lines only):
-- out_invoice: 7,715 documents, COP 645,755,267
-- out_refund:  158 documents,  -COP 17,271,417
-- Matches the header totals exactly (queries 01 and 02):
-- the product lines are reliable for the analysis by product.
-- Net sales = COP 628,483,850.