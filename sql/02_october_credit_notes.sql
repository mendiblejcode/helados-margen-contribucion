-- 02_october_credit_notes.sql
-- Phase: 3. Data quality
-- Question: How many credit notes were there in October and how much do they subtract from sales?
-- Database: production (Odoo 19), read-only
-- Date: 10-Dec-2026

SELECT count(*) AS notas_credito,
        round(sum(amount_untaxed_signed)) AS total_notas_credito
FROM account_move
WHERE company_id = 36
  AND move_type = 'out_refund'
  AND state = 'posted'
  AND invoice_date BETWEEN '2026-10-01' AND '2026-10-31';
  /*notas_credito | total_notas_credito 
---------------+---------------------
           158 |           -17271417
(1 row)*/
-- Result: 158 credit notes totaling COP 17,271,417 subtracted from sales.
-- It is negative because amount_untaxed_signed is signed (credit notes subtract).

-- 02b Which month are the invoices reversed by October's credit notes from?

SELECT to_char(fac.invoice_date, 'YYYY-MM') AS mes_factura_original,
       count(*) AS notas_credito,
       round(sum(nc.amount_untaxed_signed)) AS valor_sin_iva
FROM account_move AS nc
LEFT JOIN account_move AS fac ON fac.id = nc.reversed_entry_id
WHERE nc.company_id = 36
  AND nc.move_type = 'out_refund'
  AND nc.state = 'posted'
  AND nc.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY mes_factura_original
ORDER BY mes_factura_original;
/* mes_factura_original | notas_credito | valor_sin_iva 
----------------------+---------------+---------------
 2026-10              |           157 |     -17168055
                      |             1 |       -103361
(2 rows) */
-- Result (October credit notes by month of the invoice they reverse):
-- 2026-10: 157 notes, -COP 17,168,055 | no invoice (NULL): 1 note, -COP 103,361
-- Total 158, same as query 02: the LEFT JOIN did not lose any note.
-- All October notes reverse October invoices; 1 is not linked to any invoice.
-- With a plain JOIN, the note without an invoice would have been lost.

-- 02c Are there October invoices reversed by credit notes from later months?
SELECT to_char(nc.invoice_date, 'YYYY-MM') AS mes_nota_credito,
       count(*) AS notas_credito,
       round(sum(nc.amount_untaxed_signed)) AS valor_sin_iva
FROM account_move AS nc
JOIN account_move AS fac ON fac.id = nc.reversed_entry_id
WHERE nc.company_id = 36
  AND nc.move_type = 'out_refund'
  AND nc.state = 'posted'
  AND fac.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
  AND nc.invoice_date > '2026-10-31'
GROUP BY mes_nota_credito
ORDER BY mes_nota_credito;
/* mes_nota_credito | notas_credito | valor_sin_iva 
------------------+---------------+---------------
 2026-11          |             5 |      -2196866
(1 row) */
-- Result: October invoices reversed, by month of the credit note
-- 2026-10: 157 notes, -COP 17,168,055 | 2026-11: 5 notes, -COP 2,196,866
-- There are 5 October invoices reversed in November that query 02 does not see.

-- 02d Detail of the October invoices reversed in November
SELECT nc.name AS nota_credito,
       nc.invoice_date AS fecha_nota_credito,
       fac.name AS factura_anulada,
       fac.invoice_date AS fecha_factura_anulada,
       fac.partner_id AS cliente_id,
       round(nc.amount_untaxed_signed) AS valor_factura_anulada,
       nc.l10n_co_edi_description_code_credit AS motivo_nota_credito
FROM account_move AS nc
JOIN account_move AS fac ON fac.id = nc.reversed_entry_id
WHERE nc.company_id = 36
  AND nc.move_type = 'out_refund'
  AND nc.state = 'posted'
  AND fac.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
  AND nc.invoice_date > '2026-10-31'
ORDER BY nc.invoice_date;
/* nota_credito | fecha_nota_credito | factura_anulada | fecha_factura_anulada | cliente_id | valor_factura_anulada | motivo_nota_credito 
--------------+--------------------+-----------------+-----------------------+------------+-----------------------+---------------------
 NC1467       | 2026-11-01         | ODBQ65453       | 2026-10-31            |     134541 |                -64471 | 2
 NC1475       | 2026-11-03         | ODCA27775       | 2026-10-31            |     126095 |                -55462 | 2
 NC1473       | 2026-11-03         | ODBQ65101       | 2026-10-29            |     134404 |                -65504 | 2
 NC1491       | 2026-11-11         | ODBQ65076       | 2026-10-29            |      12571 |               -332773 | 2
 NC1492       | 2026-11-11         | ODBQ65079       | 2026-10-29            |      12571 |              -1678655 | 2
(5 rows)*/
-- Result: 5 October invoices reversed in November, all with DIAN reason 2 (cancellation).
-- Three were cancelled 1-3 days after invoicing (typical correction pattern).
-- Customer 12571 has 2 cancelled invoices for COP 2,011,428 (92% of the total).

-- 02e Invoices of the customers with cancellations, 29-Oct to 30-Nov
SELECT partner_id AS cliente_id,
        name AS factura,
        invoice_date AS fecha_factura,
        round(amount_untaxed_signed) AS valor_factura_sin_iva,
        state AS estado_factura,
        payment_state AS estado_pago
FROM account_move
WHERE company_id = 36
  AND move_type = 'out_invoice'
  AND state IN ('posted', 'cancel')
  AND partner_id IN (12571, 126095, 134404, 134541)
  AND invoice_date BETWEEN '2026-10-29' AND '2026-11-30'
ORDER BY partner_id, invoice_date;
/* cliente_id |  factura  | fecha_factura | valor_factura_sin_iva | estado_factura | estado_pago 
------------+-----------+---------------+-----------------------+----------------+-------------
      12571 | ODBQ65076 | 2026-10-29    |                332773 | posted         | reversed
      12571 | ODBQ65079 | 2026-10-29    |               1678655 | posted         | reversed
      12571 | ODBQ66652 | 2026-11-11    |               1678655 | posted         | paid
      12571 | ODBQ66650 | 2026-11-11    |                332773 | posted         | paid
      12571 | ODBQ66756 | 2026-11-12    |               1109244 | posted         | paid
     126095 | ODCA27775 | 2026-10-31    |                 55462 | posted         | reversed
     134404 | ODBQ65101 | 2026-10-29    |                 65504 | posted         | paid
     134404 | ODBQ65784 | 2026-11-03    |                 36933 | posted         | reversed
     134541 | ODBQ65453 | 2026-10-31    |                 64471 | posted         | reversed
     134541 | ODBQ65550 | 2026-10-31    |                 64471 | posted         | paid
(10 rows)*/

-- Result for the 5 October invoices reversed in November:
-- 12571: 2 invoices re-issued the same day for the same amount (correction, COP 2,011,428)
-- 134541: duplicate invoice on 31-Oct; one was cancelled and the other kept (COP 64,471)
-- 126095: real cancellation, no new invoice (COP 55,462)
-- 134404: inconsistency: the note points to ODBQ65101 (paid) but the reversed one is ODBQ65784 (check in Odoo)
-- Conclusion: 92% were corrections; the sale did happen in October.

-- 02f Invoices and credit notes of customer 134404, 25-Oct to 30-Nov
SELECT m.name AS documento,
       m.move_type AS tipo_documento,
       m.invoice_date AS fecha_documento,
       round(m.amount_untaxed_signed) AS valor_sin_iva,
       m.payment_state AS estado_pago,
       fac.name AS anula_a
FROM account_move AS m
LEFT JOIN account_move AS fac ON fac.id = m.reversed_entry_id
WHERE m.company_id = 36
  AND m.partner_id = 134404
  AND m.move_type IN ('out_invoice', 'out_refund')
  AND m.state = 'posted'
  AND m.invoice_date BETWEEN '2026-10-25' AND '2026-11-30'
ORDER BY m.invoice_date, m.name;
/*documento | tipo_documento | fecha_documento | valor_sin_iva | estado_pago |  anula_a  
-----------+----------------+-----------------+---------------+-------------+-----------
 ODBQ65101 | out_invoice    | 2026-10-29      |         65504 | paid        | 
 NC1473    | out_refund     | 2026-11-03      |        -65504 | paid        | ODBQ65101
 ODBQ65784 | out_invoice    | 2026-11-03      |         36933 | reversed    | 
(3 rows)*/
-- Explanation (confirmed with accounting):
-- Invoice exchange with a partial return. ODBQ65101 (COP 77,950 incl. VAT) was paid in cash on 30-Oct.
-- On 3-Nov it was cancelled with NC1473, ODBQ65784 was issued (COP 43,950 incl. VAT) and
-- COP 34,000 was refunded in cash (CM01/2026/20007). 77,950 - 43,950 = 34,000.
-- NC1473 was matched against the new invoice instead of the cancelled one: that is why ODBQ65784
-- shows 'reversed' and ODBQ65101 'paid'. In cash terms it balances; the payment state is misleading.

-- 02g October credit notes whose invoice was redone in November?
SELECT CASE 
        WHEN EXISTS(
            SELECT 1
            FROM account_move AS nueva
            WHERE nueva.company_id = 36
            AND nueva.move_type = 'out_invoice'
            AND nueva.state = 'posted'
            AND nueva.partner_id = fac.partner_id
            AND nueva.amount_untaxed_signed = fac.amount_untaxed_signed
            AND nueva.invoice_date BETWEEN '2026-11-01' AND '2026-11-15'
        )
        THEN 'refacturada en noviembre'
        ELSE 'no refacturada en noviembre'
    END AS caso,
    count(*) AS notas_credito,
    round(sum(nc.amount_untaxed_signed)) AS valor_sin_iva
FROM account_move AS nc
JOIN account_move AS fac ON fac.id = nc.reversed_entry_id
WHERE nc.company_id = 36
  AND nc.move_type = 'out_refund'
  AND nc.state = 'posted'
  AND nc.invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY caso;
/*            caso             | notas_credito | valor_sin_iva 
-----------------------------+---------------+---------------
 no refacturada en noviembre |           123 |     -15884442
 refacturada en noviembre    |            34 |      -1283613
(2 rows)*/

-- Result (157 October credit notes with an invoice):
-- not re-invoiced in November: 123 notes, -COP 15,884,442
-- re-invoiced in November (same customer and same amount, 1-15 Nov): 34 notes, -COP 1,283,613
-- It is an upper bound: some may be normal purchases repeated for the same amount.
-- Worst case: the accounting criterion understates October by COP 1.28 M (0.2%). Accounting criterion confirmed.