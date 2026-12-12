-- 02_notas_credito_octubre.sql
-- Fase: 3. Calidad de datos
-- Pregunta: ¿Cuántas notas crédito hubo en octubre y cuánto restan a las ventas?
-- Base: producción (Odoo 19), solo lectura
-- Fecha: 10-dic-2026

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
-- Resultado: 158 notas crédito y un total de $17.271.417 que restan a las ventas.
-- Sale negativo porque amount_untaxed_signed tiene signo (las notas crédito restan).

-- 02b ¿De qué mes son las facturas que anulan las notas crédito de octubre?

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
-- Resultado (notas crédito de octubre según el mes de la factura que anulan):
-- 2026-10: 157 notas, -$17.168.055 | sin factura (NULL): 1 nota, -$103.361
-- Total 158, igual que la consulta 02: el LEFT JOIN no perdió ninguna nota.
-- Todas las notas de octubre anulan facturas de octubre; 1 no está ligada a ninguna factura.
-- Con JOIN normal se habría perdido la nota sin factura.

-- 02c ¿Hay facturas de octubre anuladas con notas crédito de meses posteriores?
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
-- Resultado: facturas de octubre anuladas según el mes de la nota crédito
-- 2026-10: 157 notas, -$17.168.055 | 2026-11: 5 notas, -$2.196.866
-- Hay 5 facturas de octubre anuladas en noviembre que la consulta 02 no ve.

-- 02d Detalle de las facturas de octubre anuladas en noviembre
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
-- Resultado: 5 facturas de octubre anuladas en noviembre, todas con motivo DIAN 2 (anulación).
-- Tres se anularon 1-3 días después de facturar (patrón típico de corrección).
-- El cliente 12571 tiene 2 facturas anuladas por $2.011.428 (92% del total).

-- 02e Facturas de los clientes con anulaciones, 29-oct a 30-nov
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

-- Resultado de las 5 facturas de octubre anuladas en noviembre:
-- 12571: 2 facturas re-facturadas el mismo día por el mismo valor (corrección, $2.011.428)
-- 134541: factura duplicada el 31-oct; se anuló una y quedó la otra ($64.471)
-- 126095: anulación real, sin factura nueva ($55.462)
-- 134404: inconsistencia: la nota apunta a ODBQ65101 (pagada) pero la revertida es ODBQ65784 (revisar en Odoo)
-- Conclusión: el 92% fueron correcciones; la venta sí ocurrió en octubre.

-- 02f Facturas y notas crédito del cliente 134404, 25-oct a 30-nov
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
-- Explicación (confirmada con contabilidad):
-- Cambio de factura con devolución parcial. ODBQ65101 ($77.950 con IVA) se pagó en efectivo el 30-oct.
-- El 3-nov se anuló con NC1473, se emitió ODBQ65784 ($43.950 con IVA) y se devolvieron
-- $34.000 en efectivo (CM01/2026/20007). 77.950 - 43.950 = 34.000.
-- La NC1473 se cruzó contra la factura nueva y no contra la anulada: por eso ODBQ65784
-- figura 'reversed' y ODBQ65101 'paid'. En plata cuadra; el estado de pago confunde.

-- 02g ¿Notas crédito de octubre cuya factura se rehízo en noviembre?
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

-- Resultado (157 notas crédito de octubre con factura):
-- no refacturada en noviembre: 123 notas, -$15.884.442
-- refacturada en noviembre (mismo cliente y mismo valor, 1-15 nov): 34 notas, -$1.283.613
-- Es un máximo: algunas pueden ser compras normales repetidas por el mismo valor.
-- Peor caso: el criterio contable subestima octubre en $1,28 M (0,2%). Criterio contable confirmado.