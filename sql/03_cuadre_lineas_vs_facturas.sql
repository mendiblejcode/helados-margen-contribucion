-- 03_cuadre_lineas_vs_facturas.sql
-- Fase: 3. Calidad de datos
-- Pregunta: ¿La suma de las líneas de producto da la misma venta neta que los
--           totales de las facturas ($628.483.850, criterio contable)?
-- Base: producción (Odoo 19), solo lectura
-- Fecha: 10-dic-2026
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
-- Resultado (CONHELA, octubre 2026, solo líneas de producto):
-- out_invoice: 7.715 documentos, $645.755.267
-- out_refund:  158 documentos,  -$17.271.417
-- Cuadra exacto con los totales de los encabezados (consultas 01 y 02):
-- las líneas de producto son confiables para el análisis por producto.
-- Venta neta = $628.483.850.