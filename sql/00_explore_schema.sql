-- 00_explore_schema.sql
-- Phase: 2. Understanding the data
-- Question: What tables and columns does the Odoo database have,
--           and where is the sales information?
-- Why first: before querying data you need to know where it lives
--            and what each column means.
-- Database: production (Odoo 19), read-only
-- Date: 9-Dec-2026

-- Always when entering psql:
SET default_transaction_read_only = on;

-- How many tables are there?
SELECT count(*) AS tablas
FROM information_schema.tables
WHERE table_schema = 'public';
-- Result: 1,199 tables.

-- 2.2 Which modules do they belong to?
SELECT split_part(table_name, '_', 1) AS modulo,
       count(*)                       AS tablas
FROM information_schema.tables
WHERE table_schema = 'public'
GROUP BY 1
ORDER BY 2 DESC
LIMIT 20;
-- Result:
 /*   modulo   | tablas 
-----------+--------
 account   |    171
 hr        |     81
 stock     |     75
 ir        |     59
 product   |     58
 res       |     56
 mail      |     53
 mrp       |     50
 pos       |     45
 project   |     28
 sale      |     28
 documents |     27
 sign      |     24
 base      |     22
 helpdesk  |     19
 fleet     |     19
 website   |     18
 mailing   |     17
 loyalty   |     16
 payment   |     15
(20 rows)*/
-- Result: account is the module with the most tables (171). For margins
-- the relevant ones are: account (invoices), sale (orders), pos (cash registers), product (products and pricelists) and res (customers, companies).

-- 2.3 What invoice tables are there?
SELECT relname    AS tabla,
       n_live_tup AS filas_aprox
FROM pg_stat_user_tables
WHERE relname LIKE 'account_move%'
ORDER BY n_live_tup DESC;
/*                       tabla                      | filas_aprox 
-------------------------------------------------+-------------
 account_move_line                               |    12935305
 account_move                                    |     5164045
 account_move_line_account_tax_rel               |     2473705
 account_move__account_payment                   |       36668
 account_move_purchase_order_rel                 |       11480
 account_move_deferred_rel                       |         367
 account_move_send_wizard                        |         271
 account_move_send_wizard_res_partner_rel        |         245
 account_move_reversal_new_move                  |           3
 account_move_reversal                           |           3
 account_move_reversal_move                      |           3
 account_move_validate_account_move_rel          |           2
 account_move_mrp_production_rel                 |           0
 account_move_asset_modify_rel                   |           0
 account_move_debit_move                         |           0
 account_move_account_move_send_batch_wizard_rel |           0
 account_move_line_account_payment_rel           |           0
 account_move_line_account_reconcile_wizard_rel  |           0
 account_move_line_asset_modify_rel              |           0
 account_move_account_resequence_wizard_rel      |           0
 account_move_send_batch_wizard                  |           0
(21 rows) */
-- Result: account_move (documents, 5.2 M) and account_move_line
-- (lines, 12.9 M) are the main tables. ~2.5 lines per document:
-- not all of them are products (also taxes and receivables).
-- The taxes of each line are in account_move_line_account_tax_rel.

-- 2.4 What columns does account_move have?
SELECT c.column_name AS columna,
       c.data_type   AS tipo,
       COALESCE(f.field_description->>'es_CO',
                f.field_description->>'en_US') AS descripcion
FROM information_schema.columns c
LEFT JOIN ir_model_fields f
       ON f.model = 'account.move'
      AND f.name  = c.column_name
WHERE c.table_name = 'account_move'
ORDER BY c.ordinal_position;
/*                     columna                     |            tipo             |                        descripcion                        
-------------------------------------------------+-----------------------------+-----------------------------------------------------------
 id                                              | integer                     | ID
 access_token                                    | character varying           | Token de seguridad
 message_main_attachment_id                      | integer                     | Archivo adjunto principal
 name                                            | character varying           | Número
 date                                            | date                        | Fecha
 ref                                             | character varying           | Referencia
 narration                                       | text                        | Términos y condiciones
 state                                           | character varying           | Estado
 posted_before                                   | boolean                     | Publicado antes
 move_type                                       | character varying           | Tipo
 checked                                         | boolean                     | Revisado
 journal_id                                      | integer                     | Diario
 company_id                                      | integer                     | Compañía
 currency_id                                     | integer                     | Moneda
 partner_id                                      | integer                     | Asociado
 commercial_partner_id                           | integer                     | Entidad Comercial
 is_move_sent                                    | boolean                     | Está enviado
 partner_bank_id                                 | integer                     | Banco destinatario
 payment_reference                               | character varying           | Referencia de pago
 origin_payment_id                               | integer                     | Pago
 statement_line_id                               | integer                     | Línea de extracto
 amount_untaxed                                  | numeric                     | Monto Libre de Impuestos
 amount_tax                                      | numeric                     | Impuesto
 amount_total                                    | numeric                     | Total
 amount_residual                                 | numeric                     | Importe adeudado
 amount_untaxed_signed                           | numeric                     | Base imponible firmado
 amount_tax_signed                               | numeric                     | Impuesto firmado
 amount_total_signed                             | numeric                     | Total firmado
 amount_residual_signed                          | numeric                     | Importe adeudado firmado
 payment_state                                   | character varying           | Estado de pago
 tax_cash_basis_rec_id                           | integer                     | Asiento con impuestos con criterio de caja
 tax_cash_basis_origin_move_id                   | integer                     | Origen con criterio de caja
 auto_post                                       | character varying           | Contabilizar automáticamente
 reversed_entry_id                               | integer                     | Reversión de
 fiscal_position_id                              | integer                     | Posición Fiscal
 invoice_user_id                                 | integer                     | Vendedor
 invoice_date                                    | date                        | Fecha de factura
 invoice_date_due                                | date                        | Fecha de vencimiento
 invoice_origin                                  | character varying           | Origen
 invoice_payment_term_id                         | integer                     | Condiciones de pago
 invoice_incoterm_id                             | integer                     | Incoterm
 qr_code_method                                  | character varying           | Código QR de pago
 invoice_source_email                            | character varying           | Correo electrónico de origen
 invoice_partner_display_name                    | character varying           | Nombre de la empresa a mostrar en la factura
 invoice_cash_rounding_id                        | integer                     | Método de redondeo de efectivo
 secure_sequence_number                          | integer                     | Secuencia inalterable sin espacios #
 inalterable_hash                                | character varying           | Hash de inalterabilidad
 sequence_prefix                                 | character varying           | Prefijo de secuencia
 sequence_number                                 | integer                     | Número de secuencia
 create_uid                                      | integer                     | Creado por
 create_date                                     | timestamp without time zone | Creado
 write_uid                                       | integer                     | Actualizado por
 write_date                                      | timestamp without time zone | Actualizado
 edi_state                                       | character varying           | Facturación electrónica
 extract_state                                   | character varying           | Extraer estado
 extract_document_uuid                           | character varying           | ID de la solicitud para IAP-OCR
 campaign_id                                     | integer                     | Campaña
 source_id                                       | integer                     | Origen
 medium_id                                       | integer                     | Medio
 team_id                                         | integer                     | Equipo de Ventas
 partner_shipping_id                             | integer                     | Dirección de entrega
 payment_state_before_switch                     | character varying           | Estado de pago antes del cambio
 transfer_model_id                               | integer                     | Modelo de origen
 asset_id                                        | integer                     | Activo
 asset_value_change                              | boolean                     | Cambio de valor del activo
 release_to_pay                                  | character varying           | Liberar para pago
 release_to_pay_manual                           | character varying           | Debe ser pagado
 force_release_to_pay                            | boolean                     | Forzar estado
 debit_origin_id                                 | integer                     | Factura original debitada
 l10n_co_edi_type                                | character varying           | Tipo de Documento
 l10n_co_edi_transaction                         | character varying           | ID de transacción (CO)
 l10n_co_edi_attachment_url                      | character varying           | URL para Anexos
 l10n_co_edi_cufe_cude_ref                       | character varying           | CUFE/CUDE/CUDS
 l10n_co_edi_payment_option_id                   | integer                     | Método de pago
 l10n_co_edi_description_code_credit             | character varying           | Concepto Nota de Crédito
 l10n_co_edi_description_code_debit              | character varying           | Concepto Nota de Débito
 auto_generated                                  | boolean                     | Documento generado automáticamente
 auto_invoice_id                                 | integer                     | Factura de origen 
 x_studio_documento                              | character varying           | New Campo relacionado
 x_studio_referencia_stock_move                  | character varying           | New Campo relacionado
 x_studio_related_field_liYFb                    | character varying           | New Campo relacionado
 x_studio_documento_1                            | character varying           | Documento
 x_studio_related_field_luhKS                    | character varying           | New Campo relacionado
 x_studio_producto_1                             | integer                     | Producto
 x_studio_char_field_LPsTm                       | character varying           | New Texto
 x_studio_many2one_field_rTpLC                   | integer                     | Banco
 x_studio_related_field_fwyxF                    | character varying           | New Campo relacionado
 website_id                                      | integer                     | Sitio Web
 x_studio_fecha_propuesta_de_pago                | date                        | Fecha propuesta de pago
 x_studio_diario_propuesta_de_pago               | integer                     | Diario propuesta de pago
 x_studio_many2one_field_NIOJh                   | integer                     | Almacén
 x_studio_cliente_tipo                           | character varying           | Cliente tipo
 x_studio_boolean_field_fcV1b                    | boolean                     | X Studio Boolean Field Fcv1B
 x_studio_es_preferencial                        | boolean                     | Es preferencial
 x_studio_fecha                                  | date                        | Fecha
 amount_total_in_currency_signed                 | numeric                     | Total firmado en moneda
 always_tax_exigible                             | boolean                     | Impuesto exigible siempre
 auto_post_until                                 | date                        | Contabilizar automáticamente hasta 
 auto_post_origin_id                             | integer                     | Primer asiento recurrente
 quick_edit_total_amount                         | numeric                     | Total (Impuestos incluidos)
 extract_attachment_id                           | integer                     | Extraer el archivo adjunto
 asset_depreciation_beginning_date               | date                        | Fecha del inicio de la depreciación
 asset_number_days                               | integer                     | Número de días
 depreciation_value                              | numeric                     | Depreciación
 suspense_statement_line_id                      | integer                     | Solicitar un documento de una línea del extracto bancario
 incoterm_location                               | character varying           | Ubicación del Incoterm
 delivery_date                                   | date                        | Fecha de entrega
 sending_data                                    | jsonb                       | Enviar e imprimir valores
 extract_state_processed                         | boolean                     | Estado del extracto procesado
 is_in_extractable_state                         | boolean                     | Está en estado extraíble
 extract_status                                  | character varying           | Estado del extracto
 extract_detected_layout                         | integer                     | Extraer el ID del diseño detectado
 extract_partner_name                            | character varying           | Extraer el nombre del contacto detectado
 invoice_currency_rate                           | numeric                     | Tasa de cambio
 made_sequence_gap                               | boolean                     | Dejó un hueco en la secuencia
 is_manually_modified                            | boolean                     | Modificado de forma manual
 preferred_payment_method_line_id                | integer                     | Línea de método de pago preferido
 amount_untaxed_in_currency_signed               | numeric                     | Importe sin impuestos en la moneda firmada
 signing_user                                    | integer                     | Signatario
 reversed_pos_order_id                           | integer                     | Orden del PdV revertida
 l10n_co_dian_state                              | character varying           | L10N Co Dian Estado
 l10n_co_dian_post_time                          | timestamp without time zone | L10N Co Dian Hora de Publicación
 asset_move_type                                 | character varying           | Tipo de movimiento de activo
 extract_prefill_data                            | jsonb                       | Extraer datos para el relleno automático
 generating_loan_line_id                         | integer                     | Generando línea de préstamo
 is_loan_payment_move                            | boolean                     | Es un movimiento de pago de préstamo
 taxable_supply_date                             | date                        | Fecha de suministro gravable
 closing_return_id                               | integer                     | Declaración de cierre
 extracted_words                                 | jsonb                       | Palabras extraídas
 extracted_numbers                               | jsonb                       | Números extraídos
 extracted_dates                                 | jsonb                       | Fechas extraídas
 l10n_co_edi_operation_type                      | character varying           | Tipo de operación
 l10n_co_dian_processed_by_get_event_status_cron | boolean                     | DIAN - Procesado por el cron Obtener estado del evento
 l10n_co_dian_commercial_state                   | character varying           | Estado Comercial
 l10n_co_dian_claim_reason                       | character varying           | Motivo de la Reclamación
 pos_amount_unsettled                            | numeric                     | Importe a pagar en el PdV
(136 rows)*/
-- Result: only 12 columns are useful for this analysis: 'id' - unique internal number of each document, used to join other tables,
-- 'name' - invoice number, 'move_type' - whether it is a sales invoice, credit note, purchase or journal entry, 'state' - whether it is draft, posted or cancelled,
-- 'company_id' - company, 'partner_id' - the customer, 'invoice_date' - date without time, 'create_date' - date with time in UTC, 'amount_untaxed_signed' - amount excluding VAT, positive or negative,
-- 'reversed_entry_id' - which invoice the credit note reverses, 'team_id' - which branch it belongs to, 'x_studio_es_preferencial' - preferential orders

-- 2.5 What columns does account_move_line have?
SELECT c.column_name AS columna,
       c.data_type   AS tipo,
       COALESCE(f.field_description->>'es_CO',
                f.field_description->>'en_US') AS descripcion
FROM information_schema.columns c
LEFT JOIN ir_model_fields f
       ON f.model = 'account.move.line'
      AND f.name  = c.column_name
WHERE c.table_name = 'account_move_line'
ORDER BY c.ordinal_position;

/*             columna            |            tipo             |                    descripcion                    
-------------------------------+-----------------------------+---------------------------------------------------
 id                            | integer                     | ID
 move_id                       | integer                     | Asiento contable
 move_name                     | character varying           | Número
 date                          | date                        | Fecha
 ref                           | character varying           | Referencia
 parent_state                  | character varying           | Estado
 journal_id                    | integer                     | Diario
 company_id                    | integer                     | Compañía
 company_currency_id           | integer                     | Moneda de la compañía
 account_id                    | integer                     | Cuenta
 sequence                      | integer                     | Secuencia
 name                          | character varying           | Etiqueta
 quantity                      | numeric                     | Cantidad
 price_unit                    | numeric                     | Precio Unitario
 discount                      | numeric                     | Descuento (%)
 debit                         | numeric                     | Debe
 credit                        | numeric                     | Haber
 balance                       | numeric                     | Saldo
 amount_currency               | numeric                     | Importe en moneda
 price_subtotal                | numeric                     | Subtotal
 price_total                   | numeric                     | Total
 reconciled                    | boolean                     | Conciliado
 date_maturity                 | date                        | Fecha de vencimiento
 currency_id                   | integer                     | Moneda
 partner_id                    | integer                     | Asociado
 product_uom_id                | integer                     | Unidad
 product_id                    | integer                     | Producto
 reconcile_model_id            | integer                     | Modelo de conciliación
 payment_id                    | integer                     | Pago del originador
 statement_line_id             | integer                     | Línea de extracto de cuenta del originador
 statement_id                  | integer                     | Extracto
 tax_line_id                   | integer                     | Impuesto del originador
 tax_group_id                  | integer                     | Grupo de impuestos del originador
 tax_base_amount               | numeric                     | Importe base
 tax_repartition_line_id       | integer                     | Línea de distribución de impuestos del originador
 amount_residual               | numeric                     | Importe residual
 amount_residual_currency      | numeric                     | Importe residual en moneda
 full_reconcile_id             | integer                     | Conciliación
 matching_number               | character varying           | Conciliación #
 display_type                  | character varying           | Tipo de pantalla
 create_uid                    | integer                     | Creado por
 create_date                   | timestamp without time zone | Creado
 write_uid                     | integer                     | Actualizado por
 write_date                    | timestamp without time zone | Actualizado
 followup_line_id              | integer                     | Nivel de seguimiento
 purchase_line_id              | integer                     | Línea de Orden de Compra
 can_be_paid                   | character varying           | Liberar para pago
 x_studio_related_field_86Vci  | character varying           | New Campo relacionado
 x_studio_producto             | integer                     | Producto
 x_studio_related_field_f9jDU  | character varying           | New Campo relacionado
 x_studio_related_field_VKOrC  | integer                     | New Campo relacionado
 x_studio_related_field_8antk  | character varying           | New Campo relacionado
 x_studio_documento            | character varying           | Documento
 x_studio_many2one_field_gJut2 | integer                     | Grupo de cuenta
 x_studio_many2one_field_wQrQ0 | integer                     | Contacto
 group_tax_id                  | integer                     | Grupo de impuestos del originador
 account_type                  | character varying           | Tipo interno
 analytic_distribution         | jsonb                       | Analítico
 discount_date                 | date                        | Fecha de descuento
 discount_amount_currency      | numeric                     | Importe de descuento en moneda
 discount_balance              | numeric                     | Saldo de descuento
 is_downpayment                | boolean                     | Es un anticipo
 invoice_date                  | date                        | Fecha de Factura/Recibo
 deferred_start_date           | date                        | Fecha de inicio
 deferred_end_date             | date                        | Fecha de finalización
 cogs_origin_id                | integer                     | Origen del costo de los bienes vendidos
 is_imported                   | boolean                     | Importado
 exclude_bank_lines            | boolean                     | Excluir líneas del banco
 vehicle_id                    | integer                     | Vehículo
 deductible_amount             | double precision            | Deducibilidad
 is_storno                     | boolean                     | Contabilidad Storno de la compañía
 collapse_composition          | boolean                     | Ocultar composición
 collapse_prices               | boolean                     | Ocultar precios
 no_followup                   | boolean                     | Sin seguimiento
 extra_tax_data                | jsonb                       | Datos adicionales sobre impuestos
 employee_bank_account_id      | integer                     | Cuenta bancaria del empleado
(76 rows)*/
-- Result: account_move_line has the following columns useful for this analysis:
-- 'move_id' - which document the line belongs to; it is the 'id' of account_move,
-- 'product_id' - which product was sold, 'quantity' - how many units
-- 'price_unit' - price per unit (in this company it includes VAT)
-- 'discount' - % in the discount field, 'price_subtotal' - quantity x price, minus discount, excluding taxes,
-- 'price_total' - the same but including taxes, 'balance' - debit/credit; negative for sales
-- 'company_id', 'date', 'partner_id' - company, date and customer (repeated here for easy filtering)
-- Finding: there are also unnamed x_studio fields ("New Campo relacionado").

-- 2.6 Which companies are in the database and what is their id?
SELECT id, name
FROM res_company
ORDER BY id;
/* id |          name           
----+-------------------------
  1 | HELADOS COLOMBIA S.A.S.
  2 | HELACOL S.A.S.
 35 | CONHELA G.
 36 | CONHELA S.A.S
(4 rows)*/
-- Result: there are 4 companies; the ones we care about are CONHELA (id=36) and HELADOS COLOMBIA (id=1).




-- 2.7 What line types (display_type) are there at CONHELA in October?
SELECT display_type AS tipo_linea,
       count(*) AS lineas
FROM account_move_line
WHERE company_id = 36 
  AND date BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY 1
ORDER BY 2 DESC;
/*
  tipo_linea  | lineas
--------------+--------
 product      | 131853
 payment_term |   8933
 tax          |   8029
 line_note    |     46
 cogs         |      6
 line_section |      1
(6 rows)
*/
-- Result: in 'display_type' the only value of interest is 'product' - lines of products sold or purchased: these are the ones used for sales by product
-- Note: this query includes every document type (sales, purchases, journal entries), because it does not filter move_type.

-- 2.7b How many distinct products appear on CONHELA's lines in October?
SELECT count(*) AS lineas,
       count(DISTINCT product_id) AS productos_distintos
FROM account_move_line
WHERE company_id = 36 
  AND date BETWEEN '2026-10-01' AND '2026-10-31'
  AND display_type = 'product'; 
/*lineas | productos_distintos 
--------+---------------------
 131853 |                 286
(1 row)*/
-- Result: 286 distinct products sold or purchased at CONHELA in October.

-- 2.8 How many sales invoices does each company have in October 2026?
SELECT company_id,
       count(*) AS facturas
FROM account_move
WHERE move_type = 'out_invoice'
  AND state = 'posted'
    AND invoice_date BETWEEN '2026-10-01' AND '2026-10-31'
GROUP BY 1
ORDER BY company_id;
 /*company_id | facturas 
------------+----------
          1 |       10
         36 |     7715
(2 rows)*/
-- Result (posted sales invoices, October 2026): company 1 (HC): 10 invoices | company 36 (CONHELA): 7,715 invoices
-- HELACOL (2) and CONHELA G. (35) have no invoices: filtering only 36 is enough.
-- HC has few invoices because it sells to CONHELA in a few large invoices (to be checked).
