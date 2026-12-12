-- 01_validate_october_sales.sql
-- Phase: 3. Data quality
-- Question: Does the value of CONHELA's October sales match the accounting records?
-- Database: production (Odoo 19), read-only
-- Date: 10-Dec-2026
-- 01 CONHELA invoices and sales excluding VAT, October 2026
SELECT count(*) AS facturas,
        round(sum(amount_untaxed_signed)) AS ventas_sin_iva
FROM account_move
WHERE company_id = 36
  AND move_type = 'out_invoice'
  AND state = 'posted'
  AND invoice_date BETWEEN '2026-10-01' AND '2026-10-31';
/* facturas | ventas_sin_iva 
----------+----------------
     7715 |      645755267
(1 row)*/
-- Result: 7,715 invoices and sales excluding VAT of COP 645,755,267, matching accounting.
-- Conclusion: the production data is reliable for analyzing CONHELA's October 2026 sales.

