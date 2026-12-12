-- 01_validacion_ventas_octubre.sql
-- Fase: 3. Calidad de datos
-- Pregunta: ¿El valor de las ventas de CONHELA en octubre cuadra con la contabilidad?
-- Base: producción (Odoo 19), solo lectura
-- Fecha: 10-dic-2026
-- 01 Facturas y ventas sin IV de CONHELA, octubre 2026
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
-- Resultado: 7715 facturas y ventas sin IVA de $645.755.267 cuadra con contabilidad.
-- Conclusion: los datos de produccion son confiables para el analisis de ventas de CONHELA en octubre 2026.

