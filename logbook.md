# Project logbook

*English version. [Leer en español](logbook.es.md).*

Project: the real contribution margin of an ice cream distributor,
using SQL and Python on its ERP database (Odoo 19).
Database: production, always in read-only mode.

Format: for each step I record what I applied, what I learned and what I
checked. Amounts are in Colombian pesos (COP), excluding VAT unless stated
otherwise. Dates are written day-month-year.

---

## 9-Dec-2026

### Setup
- Did: created the GitHub repository (private) and the folder structure
  (sql, resultados, img, python, docs, data, excel).
- Why: I want to document the project from the start for my portfolio.
- Learned: .gitignore prevents uploading the company's data; Git does not
  upload empty folders.
- Decided: the first thing in SQL is to explore the schema (tables and
  columns) before running any data query.

### Phase 2: Understanding the data
- Opened the Odoo.sh terminal with psql and enabled
  SET default_transaction_read_only = on so nothing can be modified.
# 2.1: the database has 1,199 tables. Many are relation tables (_rel) or
  wizards; only a few are used for the analysis.
# 2.2: the module with the most tables is account (171). For margins the
  relevant ones are account (invoices), sale (sales orders), pos (cash
  registers), product (products and pricelists) and res (customers and
  companies).
# 2.3: account_move (documents, 5.2 M rows) and account_move_line (lines,
  12.9 M rows) are the main tables. There are ~2.5 lines per document:
  not every line is a product (there are also taxes and receivables).
  The taxes of each line are in account_move_line_account_tax_rel.
- Problem: psql keeps accumulating text until it finds ";". I ended a
  line with ":" and it merged with the next query → syntax error.
  Fix: check that the prompt shows "=>" before pasting, and use Ctrl+C
  to clear.
- Applied: GROUP BY (grouping, like a pivot table) and LIKE with %
  (pattern search).
- Learned: split_part (splitting text), pg_stat_user_tables (table
  statistics) and that psql does not execute until it finds ";".

---

## 10-Dec-2026

### Phase 2: Understanding the data (continued)
# 2.4: account_move has 136 columns. The useful ones for margins are
  id, name, move_type, state, company_id, partner_id, invoice_date,
  amount_untaxed_signed, reversed_entry_id, team_id and
  x_studio_es_preferencial.
- Checked: "signed" = with sign; invoices are positive and credit notes
  negative, so the sum gives net sales. invoice_date has no time;
  create_date does, and it is in UTC.
- Applied: LEFT JOIN to join two tables (like VLOOKUP) and COALESCE
  to use a fallback value when the first one is empty.
- Learned: ->> to extract text from a JSON field (Odoo stores display
  names in several languages) and that in Odoo the model is written with a
  dot (account.move) and the table with an underscore (account_move).
- Data-quality finding: several x_studio fields without a name
  ("New Campo relacionado", "New Texto"), created with Odoo Studio for no
  clear reason. Noted for the Odoo cleanup.
# 2.5: account_move_line has 76 columns. The useful ones are move_id,
  product_id, quantity, price_unit, discount, price_subtotal, price_total,
  balance and display_type.
- Checked: the two tables join on account_move.id = account_move_line.move_id.
  It is a one-to-many relationship: one invoice has many lines.
- Learned: the Odoo model is the table name with EVERY "_" replaced by
  "." (account_move_line → account.move.line).
- Problem: I misspelled the model ('account.move_line.line'). The query
  did not fail, but the description would have come out empty. Lesson: a
  query can run and still give a wrong result; always check that the
  result makes sense.
- Data-quality finding: there are also unnamed x_studio fields on the lines.
# 2.6: checked which companies exist in the database (res_company table):
  1 = HELADOS COLOMBIA S.A.S., 2 = HELACOL S.A.S., 35 = CONHELA G.,
  36 = CONHELA S.A.S.
- Why: I was using company_id = 36 for CONHELA only because I had been
  told so; an analyst should verify the numbers before filtering.
- Checked: the company_id column of each table points to the id in
  res_company (same idea as move_id → account_move.id).
- Problem: when writing the line-type query I typed company_id = 2
  by mistake. Company 2 exists (HELACOL), so the query would have returned
  another company's data without any warning. Lesson: verify ids before
  using them as filters.
- Pending: understand what HELACOL (2) and CONHELA G. (35) are and check
  whether they have invoices in October, so no sales are lost by filtering
  only company 36.
# 2.7 Line types (display_type) at CONHELA, October
- Result: 131,853 product lines; the rest are taxes, receivables and notes.
- Conclusion: for sales by product you have to filter
  display_type = 'product'; otherwise taxes would be summed as sales.
# 2.7b Distinct products at CONHELA, October
- Result: 131,853 product lines and 286 distinct products.
- Checked: the lines match 2.7.
- Learned: count(*) counts rows; count(DISTINCT column) counts distinct
  values. Lines ≠ products: a product appears on many lines.
- Note: 286 includes products from purchases and other documents; when
  filtering only sales the number should go down.
# 2.8 Sales invoices by company, October
- Result: HC (1) = 10 invoices, CONHELA (36) = 7,715. HELACOL (2) and
  CONHELA G. (35) have no invoices in October.
- Conclusion: for CONHELA's sales, filtering company_id = 36 is enough,
  without losing sales from other companies.
- Learned: account_move has two dates: invoice_date (invoice date) and
  date (accounting date). For sales I use invoice_date.
- Pending: find out why HC has only 10 invoices (it probably invoices
  CONHELA in a few large invoices).

### Phase 3: Data quality
## 01 Validation of CONHELA's sales, October
- Result: 7,715 invoices and COP 645,755,267 excluding VAT.
- Checked: it matches exactly the figure validated in November. Nobody
  cancelled or modified October invoices since then.
- Applied: sum() to add up and round() to drop decimals; no GROUP BY
  because there are only aggregate functions.
- Why it matters: before analyzing margins, you have to confirm the
  starting total is correct. Everything else is compared against this number.

## 02 CONHELA credit notes, October
- Result: 158 credit notes for -COP 17,271,417 excluding VAT.
- Checked: the value is negative because the column is signed.
  October net sales = COP 628,483,850.
- Learned: sales credit notes are move_type = 'out_refund'. A difference
  of 1 peso against November is due to rounding, not an error.
- Pending: check that these notes reverse October invoices and not
  invoices from other months.

## 02b Month of the invoices reversed by October's credit notes
- Result: 157 notes reverse October invoices (-COP 17,168,055) and 1 note
  is not linked to any invoice (-COP 103,361).
- Checked: 157 + 1 = 158, same as query 02.
- Learned: self-join (joining a table to itself with two aliases) and
  to_char(date, 'YYYY-MM') to group by month.
- Recalled: JOIN drops rows without a match; LEFT JOIN keeps them with NULL.
  With JOIN, the note without an invoice would have been lost without warning.
- Data-quality finding: 1 credit note with no associated invoice (check in
  Odoo why it was done that way).

## 02c October invoices reversed in later months
- Result: 5 October invoices were reversed in November for -COP 2,196,866.
- Finding: net sales change depending on the criterion:
  - Accounting (by credit-note date): COP 628,483,850
  - Commercial (by month of the sale): COP 626,390,346
- Decided: use the commercial criterion: each credit note is subtracted in
  the month of the invoice it reverses, because a cancelled sale is not a
  real sale. The note without an invoice stays in October, its own date.
- Reconciliation with accounting (bridge):
  - Accounting net sales (by credit-note date): COP 628,483,850
  - − 5 October invoices reversed in November: −COP 2,196,866
  - = Commercial net sales: COP 626,286,985 (cut-off 10-Dec-2026)
- Reflection: an analyst does not have to match accounting, but has to
  reconcile with it and explain the difference.
- Pending: check whether those 5 invoices were real cancellations or
  corrections (cancelled and re-invoiced to the same customer in
  November). If it was a correction, the sale did happen in October.
- Learned: filter by the date of the original invoice (fac.invoice_date),
  not only by the credit note's date. Data in a live system changes:
  you have to record the cut-off date (10-Dec-2026).

## 02d Detail of the 5 October invoices reversed in November
- Result: all with DIAN reason 2 (cancellation), none were returns.
  Three were cancelled 1 to 3 days after being invoiced. Customer 12571
  accounts for 2 invoices totaling COP 2,011,428 (92% of the value).
- Hypothesis: they might be corrections (cancelled and re-invoiced), not
  lost sales. Still to be checked.

### 02e Were the 5 cancelled invoices re-invoiced?
- Result: customer 12571 received 2 new invoices the same day for the
  same amount (COP 2,011,428, 92%): they were corrections, not lost sales.
  134541 was a duplicate invoice (COP 64,471); 126095 a real cancellation
  (COP 55,462); 134404 has an inconsistency: the note points to a paid
  invoice and the reversed one is a different invoice.
- Conclusion: the commercial criterion would have removed from October
  sales that did happen. The accounting criterion reflects reality better:
  in November the note and the new invoice cancel each other out. The sale
  truly lost is ~COP 185,000 (0.03%).
- Learned: do not assume what a data point means ("cancelled = not sold")
  without checking it. payment_state = 'reversed' marks invoices cancelled
  with a credit note; their state is still 'posted'.
- Data-quality finding: NC1473 points to ODBQ65101 but the reversed invoice
  is ODBQ65784. Check in Odoo.

### 02f The odd case of customer 134404
- Result: NC1473 (-COP 65,504) reverses ODBQ65101 (29-Oct) on paper, but
  that invoice shows as paid. ODBQ65784 (3-Nov, COP 36,933) shows as
  'reversed' and no credit note reverses it.
- Learned: payment_state = 'reversed' means the invoice was settled with a
  credit note, not necessarily that a note reverses it on paper.
- Solved: it was an invoice exchange with a partial return.
  - 29-Oct: sale with ODBQ65101 for COP 77,950 including VAT.
  - 30-Oct: the customer pays in cash (CM01/2026/19694).
  - 3-Nov: ODBQ65101 is cancelled with NC1473 and ODBQ65784 is issued for
    COP 43,950 including VAT (the customer kept less product).
  - 3-Nov: COP 34,000 is refunded in cash (CM01/2026/20007).
  - The figures match exactly: 77,950 - 43,950 = 34,000.
- Why the payment state is confusing: NC1473 was matched against the new
  invoice (ODBQ65784) instead of the cancelled one (ODBQ65101). In cash
  terms it balances.
- Conclusion for the analysis: it was not a lost sale. October's real
  sale was COP 36,933, not COP 65,504.
- Source: CONHELA's daily reviews of 3 and 10-Nov-2026 (the case had
  already been logged as pending).
- Learned: before concluding that a data point is wrong, check whether the
  business already explained it. Context solved what the database alone
  could not.
- Process finding: in invoice exchanges, the credit note should be matched
  against the invoice it cancels, not against the new one.

### Decision: criterion for October net sales
- Decided: use the accounting criterion (each credit note is subtracted in
  the month of its own date). October net sales = COP 628,483,850.
- Why: of the 5 October invoices reversed in November, 92%
  (COP 2,011,428) were re-invoiced corrections: the sale did happen in
  October. The commercial criterion would have removed it. With the
  accounting criterion, in November the note and the new invoice cancel
  out. The sale truly lost was ~COP 185,000 (0.03%).
- Also: it matches accounting exactly and is simpler to repeat every month.
- Remaining risk: October credit notes whose invoice was redone in
  November (the accounting criterion would subtract them from October).

## 02g October credit notes re-invoiced in November
- Result: of 157 notes, 34 (-COP 1,283,613) have an invoice to the same
  customer for the same amount in the first half of November.
- It is an upper bound: some customers buy the same thing every week, so
  part of them may be normal purchases.
- Conclusion: in the worst case, the accounting criterion understates
  October by COP 1.28 M (0.2%), versus COP 2.0 M for the commercial one.
  Accounting criterion confirmed. The effect repeats every month and tends
  to even out.
- Recalled: CASE WHEN (like Excel's IF()) and EXISTS with a subquery
  (does at least one row meet this condition?).
- Problem: the first time I left the date filter on fac instead of nc and
  got 162 notes instead of 157. I caught it because it did not match
  02b. Lesson: always compare the total with an earlier query.
- Limitation: it only detects re-invoices for the exact same amount.

### 03 Reconciling product lines against invoice totals
- Result: product lines add up to COP 645,755,267 in invoices and
  -COP 17,271,417 in credit notes, same as the headers (01 and 02).
- Conclusion: the lines are reliable for the margin by product.
  October net sales = COP 628,483,850.
- Applied: JOIN between lines and documents (account_move.id = move_id).
- Learned: on the lines, revenue is negative (it is a credit), which is
  why I sum -balance.
- Problem: the first time I forgot the company filter and got 7,725
  invoices (HC's 10 extra). I caught it because it did not match 01.
- Note for later: HC's 10 October invoices add up to ~COP 329.6 M:
  HC invoices CONHELA in a few large invoices.

### 04a Product code families
- Result: 43 families. 200-01 = home deliveries, but 200-02 and 200-03 are
  expenses (pest control, absorbents). 100-57 = traded products
  (sugar, cones, cups): bought and resold. Many families are raw
  materials, supplies or assets (100-54 to 100-62, 300-14).
- Checked: the rules I had ("200- = deliveries", "100-57 = cones")
  were incomplete. That is why a rule has to be verified before using it.
- Data-quality finding: one delivery has an invisible character in front
  of its code (it shows up as "200-0" at the end of the list). With
  LIKE '200-%' it would not be caught and would be counted as ice cream.
- Finding for the Odoo cleanup: codes with no format (ADM, TIPS,
  UTI, IMP, Delive) and a "test item" (000-00).
- Learned: left(text, n) to take the first characters and
  min() as a trick to see one example per group.

### 04b Product families in October's sales
- Result: sales only include 15 ice cream families (COP 605,936,393),
  100-57 with cones only (COP 18,218,459) and deliveries 200-01
  (COP 4,317,000) plus the delivery with the invisible character (COP 12,000).
- Checked: the total matches 03 (COP 628,483,852, rounding).
- Finding: in November, ice cream came to COP 605,948,391 because the
  invisible COP 12,000 delivery was counted as ice cream. The error was
  caught by verifying the codes (04a) before using the rules.
- Conclusion for the rules: deliveries = 200-01 (including the invisible
  one), resale = 100-57, everything else sold = ice cream.

### 04c Net sales by product type (corrected rules)
- Result: ice cream COP 605,936,391 (96.4%), resale (cones)
  COP 18,218,459 (2.9%), deliveries COP 4,329,000 (0.7%). Total
  COP 628,483,850, exact.
- Conclusion: the base for the ice cream margin is COP 605,936,391.
  It corrects November's figure (COP 605,948,391), which included a delivery.
- Learned: chr(8203) is the "zero-width space" (invisible) and
  replace(text, find, replace_with) removes it before comparing.
- Lesson: the initial rule ("200- = deliveries") seemed obvious, but
  when I verified it with data a case appeared that broke it. Verifying
  rules before using them prevented a silent error.

## Phase 4: Exploration

### 05a Origin of October's invoices (POS or sales order)
- Result: sales orders 2,027 invoices (26%) and COP 420,259,411 (65%);
  POS 5,687 invoices (74%) and COP 225,161,571 (35%); 1 invoice with no
  origin (COP 334,286). The total matches 01.
- Conclusion: 74% of invoices come from the cash registers, but 65% of
  revenue comes from wholesale (sales orders).
- Learned: the pricelist is not on the invoice but on its origin
  (pos_order or sale_order). Sales orders connect to the invoice through
  the bridge table sale_order_line_invoice_rel.
- Problem: I wrote sale_order_line instead of sale_order_line_invoice_rel.
  I checked the columns of the bridge table (05a-1) to rule out a wrong
  column name; the error was the table name.

### 05b Invoice with no origin
- Result: ODCA27461 (Cartagena journal), 25-Oct, COP 334,286, customer
  5567, created by user 101. It does not come from the POS or a sales
  order, so it has no pricelist.
- Learned: NOT EXISTS in the WHERE to filter what has NO match.
  EXISTS in the SELECT is for classifying; in the WHERE, for filtering.

### 05b-1 Who created the invoice with no origin
- Result: it was created by the user "Sucursal Cartagena" directly in
  Accounting. Customer: an individual (customer 5567, name not published).
- Process finding: the branch invoiced outside the POS and sales orders,
  so the sale ended up with no pricelist.
- Decided: keep it in the analysis in a "no pricelist" group (0.05% of the
  value) so the total still reconciles.
- Learned: customer and user names are in res_partner. To get a user's
  name you have to go through res_users.partner_id. I used res_partner
  twice with different aliases.
- Privacy: do not publish customer names in the repository.

### 05c October ice cream lines with a CTE (step 1)
- Result: 32,077 lines and COP 605,936,391, same as the ice cream in 04c.
- Checked: the first step of the CTE is built correctly; the pricelists
  are added on top of it.
- Learned: CTEs (WITH name AS (...)) create named temporary tables to
  build a query step by step, like a helper sheet in Excel.
- Learned: NULL NOT LIKE '...' returns NULL and the WHERE drops the row
  silently. I use COALESCE(column, '') so products without a code are not lost.

### 05d Ice cream sales by pricelist
- Result: Wholesale (Mayorista) 47.2%, Distributor 31.0%, Full Service
  6.7%, Sub-distributor 5.1%, Cremeros 4.7%, Fitness 2.1%, Public 1.4%, the
  rest under 1% each. No origin: 30 lines, COP 709,664 (0.1%).
- Checked: the total matches 05c (32,077 lines, COP 605,936,390); no lines
  were duplicated or lost in the join.
- Finding: the Public pricelist (suggested retail price) is only 1.4%.
  Almost everything is sold at special prices; that is why valuing sales
  at a reference price (the previous report's method) inflates the margin.
- Finding: the real mix (Wholesale 47.2%, Distributor group 43.2%,
  Full Service 6.7%, rest 2.9%) matches November's budget target
  (48/43/6/3).
- Cleanup finding: the duplicate pricelist "Tarifa Mayorista" (id 200) had
  no sales in October.
- Learned: multi-step CTEs; "group before joining" (min + GROUP BY) so
  each line has a single pricelist and sales are not duplicated; IN
  (SELECT ...) to restrict a query to what I had already filtered.
- Pending: find out what the 30 lines with no origin are (besides ODCA27461).

## Phase 5: Cost

### 06a Each company's contact
- Result: HC (company 1) has contact 1; CONHELA (36) has contact 115025.
- Learned: in Odoo each company has its own contact in res_partner
  (res_company.partner_id); that contact is the one that appears as vendor
  or customer on intercompany invoices.

### 06b CONHELA's purchases from HC in October
- Result: 7 vendor bills (in_invoice) for -COP 417,616,145; no credit
  notes from HC.
- Learned: on purchases, amount_untaxed_signed is negative (money going
  out). The vendor bill lives in the buyer's books (CONHELA).
- Finding: it does not match HC's October sales (10 invoices,
  ~COP 329.6 M). Possible causes: different dates, HC sales to other
  customers, or invoices recorded twice. It needs reconciling.

### 06c HC's sales to CONHELA in October (the other side)
- Result: 6 invoices (HCOD1350 to HCOD1360) for COP 327,616,144.
- Finding: CONHELA recorded 7 purchases from HC for COP 417,616,145.
  Difference: 1 invoice and COP 90,000,001, almost a round number.
- Hypothesis: it is a fixed charge from HC to CONHELA (handling fees), not
  an ice cream purchase. If so, it must not go into the ice cream cost.
- Learned: intercompany reconciliation = comparing the same document from
  the seller's books and the buyer's books. company_id is whose books it
  is in; partner_id is the other party.
- Problem: the first time I left company_id = 36 and partner_id = 1, which
  looked for CONHELA's sales to HC (the wrong way round).

### 06d CONHELA's purchases from HC, one by one
- Result: 6 of the 7 invoices match HC's sales to the peso.
  The difference is HCOD1359 (31-Oct), for exactly COP 90,000,000.
- Finding: HCOD1359 is recorded at CONHELA but did not show up in HC's
  October sales to CONHELA. Still to see how it is recorded at HC and what
  it charges for.
- Learned: on vendor bills, ref stores the vendor's invoice number; it is
  useful for matching documents between companies.

### 06e HCOD1359 in both companies
- Result: it is the same invoice in both companies, with the same amount,
  but HC dated it 1-Nov and CONHELA recorded it on 31-Oct.
- Finding (for accounting): a period cut-off problem. The same
  intercompany invoice should have the same date in both companies;
  otherwise October and November do not reconcile between them by COP 90 M.
- Learned: look up a document by its number (name) and by its reference
  (ref), with no company or date filters, to see where it really is.

### 06f What HCOD1359 charges for
- Result: 3 lines of "Producto Genérico Servicio" (generic service, 200-03-302):
  - Maintenance: COP 50,250,000
  - Storage: COP 36,000,000
  - Administrative services: COP 3,750,000
  - Total: COP 90,000,000
- Conclusion: these are the handling fees HC charges CONHELA. It is not
  ice cream: it does not go into the cost per product (contribution
  margin). It is an operating expense of CONHELA for the profit analysis.
- October purchases reconciliation: COP 417,616,145 in total =
  COP 327,616,145 of ice cream (6 invoices, matching HC to the peso) +
  COP 90,000,000 of services (HCOD1359).
- Learned: the name column of account_move_line stores the description
  typed on each line; it helps understand what was charged when the
  product is generic.
- Lesson: a round number in a reconciliation is almost never merchandise.
  Investigating it avoided inflating the ice cream cost by COP 90 M.

### 06g Unit cost of each ice cream product
- Result: 97 products with an October cost. Cost = HC base x 1.20
  (base + 20% ICUI).
- Checked: Choqui Cono base 647.48 / cost 776.98, same as in November.
- Finding: cost varies by flavor within the same family (for example,
  some Vaso 200g and the 10 Lts Especial are more expensive); that is why
  it is calculated per product.
- Finding: Paleta de agua 100-01-001 has a base of 251.80, the figure the
  previous report used; the real cost for CONHELA, with ICUI, is 302.16.
- Learned: NULLIF(x, 0) to avoid division-by-zero errors, and
  round(value, 2) to keep 2 decimals.
- Learned: \pset pager off in psql so long results are shown without
  being cut off.

### 06h October ice cream sales with no cost
- Result: 97 products with an October cost cover COP 594,313,622 (98.1%);
  22 products sold without an October purchase add up to COP 11,622,770 (1.9%).
- Checked: the total matches 05c.
- Why it matters: without a cost, those products would have a 100% margin
  and inflate the total margin, the same kind of error as the previous report.
- Proposed decision: use the cost of the last purchase before October.
- Learned: joining two CTEs (sales and cost) with LEFT JOIN to find
  sales with no match (NULL cost).

### 06i Products sold without a purchase in October
- Result: 22 products (COP 11,622,770): bolis, 5 and 10 Lts tubs
  (mostly Gourmet), liter cups and a few popsicle and cup flavors.
- Why it happens: they are low-volume products bought in batches; one
  month's batch is sold over several weeks.
- Decided: give them the cost of their last purchase before October.
- Detail: 100-47-018 adds up to COP 0 (an invoice and a credit note that
  cancel out).

### 06j Cost of the last purchase before October
- Result: the 22 products with no October purchase all have an earlier
  purchase: most in September, the liters between June and August, and one
  in Dec-2025 (only COP 4,370 in sales).
- Conclusion: with October's cost + the last purchase's cost, 100% of ice
  cream sales have a cost. Final rule:
  cost = October cost; if there is none, cost of the last previous purchase.
- Learned: DISTINCT ON (column) with ORDER BY ... DESC to keep the most
  recent record of each group.
- Problem: a comma was missing between two steps of the WITH; the steps of
  a CTE are separated by commas, like columns.

## Phase 6: Analysis

### 07 Contribution margin by pricelist
- Result: sales COP 605,936,390, cost COP 332,888,711, CM COP 273,047,679,
  CM% 45.1%. The previous report showed 57.7%.
- By pricelist: Wholesale 49.7% (47% of sales and 52% of the margin),
  Distributor 40.7%, Full Service 41.7%, Sub-distributor 40.9%,
  Cremeros 39.4%, Fitness 38.3%, Public 55.7% (only 1.4% of sales),
  Distributor 2 35.2%, Partners (Socios) 35.0%.
- Conclusions:
  - Wholesale is the engine of the business.
  - The distributor group earns ~9 points less than wholesale.
  - The public price has the best margin but is barely used; it is the
    closest thing to the previous report's number.
  - Distributor 2 and Partners have the lowest margin (~35%): check
    whether they make sense.
- Learned: build a "master table" with a CTE that brings together sales,
  pricelist and cost per line; signed units (returns subtract units and
  cost); cost = units x unit cost.
- Checked: total sales match 05c and the margin matches November's (45.1%).

### 08 Margin by product and pricelist (the previous report's columns)
- Result (sample: Wholesale pricelist): 115 products with units,
  % of product, price, cost, unit CM, CM%, share and weighting.
- Checked: the share adds up to 100% and the weighting adds up to 49.64%,
  which matches Wholesale's CM% in 07 (49.7%, rounding difference).
- Findings:
  - Vasito Colombia Paq x6 = 32% of wholesale sales and a third of its
    margin.
  - Water popsicles (paletas de agua) earn 36-40% (the previous report had
    them at 65%).
  - The highest margins (55-60%): Paleta de Agua Fruta, Vaso Sorpresa,
    Choqui Cono, Galleta con Helado, Helado 5 Lts Gourmet. Candidates for
    promotion.
- Learned: window functions sum() OVER (PARTITION BY ...) so every row
  knows its group's total without collapsing rows; x.* to bring all
  columns; windows are computed in a CTE before filtering, because WHERE
  runs before window functions.

### 09a Sales teams (branches) in October
- Result: 7 teams; total COP 628,483,851 (matches 03).
- Branch rule (decided in November): Sede Norte → Barranquilla;
  Líderes Comerciales (sales leads) → the branch of their city (with a
  separate channel column).
- By branch: Barranquilla 66%, Cartagena 14%, Santa Marta 11%, Ciénaga 9%.
- Learned: the branch is in account_move.team_id → crm_team.

### 09b Contribution margin by branch
- Result: Barranquilla 44.1% (66% of sales and 64% of the margin),
  Cartagena 47.6%, Ciénaga 46.9%, Santa Marta 46.1%.
- Checked: sales, cost and total margin match 07 (45.1%).
- Conclusion: Barranquilla has the lowest margin because it concentrates
  sales to distributors (pricelists around 40%).
- Caution: this is contribution margin, before branch expenses. A higher
  margin does not mean more profit; that requires subtracting payroll,
  rent, energy and HC's services (profit analysis, pending).
- Learned: CASE with IN (...) to group several codes into one category.

### 10 Exporting the fact table to CSV
- Result: margen_octubre_2026.csv with 1,443 rows (one per branch + channel
  + pricelist + product) and columns for units, sales, cost and margin.
- Why a fact table: percentages are calculated afterwards in Excel,
  Python and Power BI; exporting pre-calculated percentages would make it
  impossible to add them up correctly again.
- Learned: \pset format csv and \o file to send the result to a file;
  \! to run terminal commands from psql (wc -l to count lines, head to see
  the first ones).
- The CSV was saved in data/, which is not uploaded to GitHub.

## 11-Dec-2026

## Phase 7: Exporting for Python

### 11 Raw data export (Jan-Nov 2026)
- Result: 9 CSV files. Sales: 383,470 product lines (Jan-Nov 2026).
  Purchases from HC: 9,162 lines (since Jan-2025, for the last purchase).
  Plus the tables needed for joins: POS, bridge, orders, products,
  pricelists and teams.
- Checked: each file has its rows + 1 header line.
- Why raw: the joins and calculations will be done in pandas to validate
  the SQL analysis independently.
- Problem: when pasting the file with several \o, the web terminal merged
  it into one line and nothing ran. Fix: \copy (query) TO 'file'
  CSV HEADER, one export per line.
- Learned: \copy to export in one step; \! python3 -m zipfile -c to
  compress; ls -lh to see a file's size.

## Phase 8: Python (pandas)

### Setup
- Did: installed Python 3.14 (Python install manager), pandas and
  ipykernel, and VS Code's Python and Jupyter extensions.
- Problem: the pip command was not recognized. Fix: py -m pip install,
  which installs into the same Python being used. The "not on PATH"
  warnings do not matter.
- Decided: do the Python work on my computer, from the raw CSVs, and not
  in the Jupyter on the Odoo.sh server.

### P1 Loading the sales
- Result: ventas_lineas.csv loaded: 383,470 rows and 9 columns, same as
  psql's COPY.
- Learned: pd.read_csv() turns a CSV into a DataFrame (a pandas table);
  .shape gives rows and columns (like count(*)); .head() shows the first
  rows (like LIMIT 5); .dtypes gives each column's type.

### P2 Checking the data and its types
- Result: the columns have the expected types, except two:
  - fecha (date) comes as text (str): it has to be converted to a date.
  - producto_id comes with decimals (float64) instead of integer: it
    means there are rows with no product (NaN).
- Learned: in pandas, an integer column with any empty value (NaN, SQL's
  NULL) is automatically converted to decimal.
- Why it matters: in SQL, the JOIN with product_product would have
  silently removed lines with no product. pandas reveals it in the types.

### P3 Converting the date and counting empty values
- Result: fecha converted to a date type. Only producto_id has empty
  values: 3 of 383,470 lines. The other columns are complete.
- Learned: pd.to_datetime() converts text to a date; df.isna().sum()
  counts empty values per column; ventas['column'] selects a column.

### P4 Lines with no product
- Result: 3 lines with no producto_id, all with balance 0: ODCA27461 and
  NC1448 (Cartagena, 25-Oct) and ODSM17638 (Santa Marta, 7-Mar).
- Conclusion: they do not affect sales or margin. They can be kept or
  excluded without changing any total.
- Coincidence: ODCA27461 is the same "no origin" invoice from SQL query
  05b (created by hand by the Cartagena branch).
- Learned: df[df['column'].isna()] filters empty rows; it is SQL's
  WHERE column IS NULL.

### P5 Validating October net sales
- Result: invoices COP 645,755,267, credit notes -COP 17,271,417, net
  COP 628,483,850. Same as in SQL (01, 02 and 03).
- Learned: filtering with two conditions using & (SQL's AND), each one in
  parentheses; creating a new column (octubre['venta'] = ...);
  groupby('column')['value'].sum() is SQL's GROUP BY; .copy() to work on
  an independent table.

### P6 Sales by product type
- Result: ice cream COP 605,936,391, resale COP 18,218,459, deliveries
  COP 4,329,000. Same as SQL's 04c.
- Learned: merge(..., on=..., how='left') is pandas' LEFT JOIN;
  fillna('') is COALESCE; .str.replace('​', '') removes the invisible
  character (SQL's chr(8203)); .str.startswith() is LIKE 'text%';
  df.loc[condition, 'column'] = value replaces piece by piece, like a CASE WHEN.

### P7 Pricelist of each ice cream sale
- Result: sales by pricelist identical to SQL's 05d (Wholesale
  COP 285,748,898, Distributor COP 188,101,538, ..., no pricelist COP 709,664).
- Checked: the merge did not duplicate rows (32,079 before and after).
- Finding: Python has 32,079 ice cream lines and SQL 32,077. The 2 extra
  are October's lines with no product: SQL's JOIN dropped them silently
  and pandas' left merge kept them. They are worth 0, so they do not
  change any amounts. Doing the analysis with two tools makes these
  differences visible.
- Learned: chaining several merges; groupby(..., as_index=False) and
  .min() to get a single row per group ("group before joining");
  .rename(columns={...}) like an AS; fillna(other_column) is a two-column
  COALESCE; dropna=False so empty values are not hidden when grouping;
  len() to count rows.

### P8 Cost of each product
- Result: 32,079 lines; only 2 without cost (the ones with no product,
  value COP 0). All ice cream sales have a cost (from October or from the
  last purchase).
- Important finding: the first time, 0 lines came out without cost, when
  there should have been 2. The purchases file has 31 lines with no product
  (HC services). pandas.merge matches NaN with NaN (SQL does not: NULL = NULL
  is not true), so sales with no product were getting a multi-million
  service as their cost. In October it cancelled out (invoice +1 and credit
  note -1), but in another month it would have inflated the cost. Fix:
  compras.dropna(subset=['producto_id']) before calculating.
- Problem: when re-running only this cell I got KeyError: 'costo_oct'.
  The repeated merge created costo_oct_x and costo_oct_y. Fix: run from
  step 6 (or Run All). In Jupyter, the order in which cells are run matters.
- Learned: sort_values() + drop_duplicates(keep='last') is SQL's DISTINCT
  ON; groupby with two columns [['a', 'b']]; KeyError = no column with
  that name exists; dropna(subset=[...]) drops rows with empty values.

### P9 Contribution margin by pricelist (Python)
- Result: sales COP 605,936,391, cost COP 332,888,711, CM COP 273,047,680,
  CM% 45.1%. Every pricelist matches SQL query 07.
- Conclusion: Python reproduces the SQL analysis exactly from the raw
  data. It is the strongest validation in the project: two tools, same number.
- Learned: .where(condition, other) is a CASE WHEN; .reset_index() turns
  the grouping column back into a normal column; percentages are
  calculated after summing, never by averaging rows;
  pd.options.display.float_format to show numbers without scientific
  notation.

### P10 Contribution margin by branch (Python)
- Result: Barranquilla 44.1%, Cartagena 47.6%, Ciénaga 46.9%,
  Santa Marta 46.1%. Same as SQL's 09b; no sale was left without a branch.
- Learned: a dictionary {key: value} as a lookup table and .map() to
  apply it (like a VLOOKUP or a CASE WHEN).
- Detail: the format '{:,.0f}' shows 0 decimals everywhere, including
  percentages; with '{:,.1f}' one decimal is shown.

### P11 A function to compute the margin for any month
- Result: lineas_helado_mes(inicio, fin) bundles steps 4 to 8. Tested
  with October: 45.1%, same as before.
- Learned: def to define a function (a recipe that takes data and returns
  a result); indentation marks what belongs to the function; return gives
  back the result; ~ is NOT; str.startswith((a, b)) checks several options
  at once; # for comments.
- Why it matters: with the function, one month's analysis can be repeated
  for any other without rewriting code.

### P12 Month-by-month margin (Jan-Nov 2026)
- Result: CM% between 43.7% (March) and 49.7% (April). First quarter
  43.7%-44.9%; May-September 46.1%-47.2%; October-November ~45%.
  April: highest sales (COP 788 M) and highest margin.
- Controls: January has COP 4,992,202 of sales with no cost (no earlier
  purchases recorded; purchases start in May-2025), which inflates its
  margin by ~0.4 points. August has -COP 1,815,966 of credit notes with no
  pricelist.
- Checked: October again gives 45.1% inside the loop.
- Method note: cost per unit x units sold is not affected by the
  early-year *preferential* sales (deliveries that were not invoiced).
- Learned: pd.date_range(..., freq='MS') to generate the months; a for
  loop; pd.offsets.MonthEnd(0) for the last day of the month;
  list.append() to accumulate results; pd.DataFrame(list of dictionaries)
  to build the final table; strftime to format a date.
- Pending: investigate January's sales with no cost and explain April and
  the first quarter.

### P13 January products with no cost
- Result: Balón Colombia Paq X 12 (212 packs, COP 4,992,000) and the plastic
  bag tax (COP 201.68).
- Finding 1: the x12 pack was never purchased under that code. Hypothesis:
  it is bought by the unit (100-20-009) and sold as a pack. Estimated cost
  12 x COP 1,243.17 = COP 14,918; margin ~37% (today it counts as 100%).
  Pending: confirm with the company how that pack is put together.
- Finding 2: the bag tax (400-) slipped in as ice cream. The rule
  "everything except deliveries and resale" lets any new code through.
- Decided: switch to a rule that includes instead of excluding: ice cream =
  codes 100- except 100-57-. Safer when new codes appear.
- Learned: groupby with two columns (['codigo', 'producto']).

### P14 Corrected ice cream rule
- Result: with the rule "100- except 100-57-", October gives 32,077 lines
  (same as SQL), COP 605,936,391 in sales and 45.1%.
- Checked: the change did not move a single peso in October; it only
  removed the 2 lines with no product (value COP 0), which now match SQL.
- Learned: combining conditions with & (AND) and ~ (NOT) in a filter.

### P15 Monthly summary with the corrected rule
- Result: same margins by month. January is left with COP 4,992,000 of
  sales with no cost (only the x12 balón pack); the bag tax is gone.
- Pending: confirm the cost of the x12 pack and check the sales with no
  cost in February and March.

### P16 Pricelist mix and margin by group, month by month
- Result: April combined more Wholesale sales (51.6% vs. 41-45% in
  Jan-Mar) and a higher margin in every group (Wholesale 55.1%, distributor
  44.0%). The first quarter had more weight from the distributor group (up
  to 57%) and lower margins per group.
- Finding: the margin per group rises in April and holds until September;
  from October it drops across every pricelist at the same time.
- Hypothesis: a price increase in April and an increase in HC's cost in
  October. Still to be confirmed by separating price and cost.
- Learned: pd.concat() to stack tables on top of each other; pivot_table()
  is Excel's pivot table; .sum(axis=1) sums by row; .div(..., axis=0)
  divides each row by its total; display() to show several tables in one cell.

### P17 Average price and cost by month (Wholesale pricelist)
- Result: HC's cost is almost flat all year. In April the price of the 4
  products goes up (Vasito +27%, Mini Choqui +15%, Choqui Cono +5%,
  Paleta +25%). In October the Vasito drops to COP 6,046 (it recovers in
  November) and the water popsicle keeps falling all year down to COP 500.
- Conclusion: the margin moves with selling prices, not with cost.
  The hypothesis of a cost increase in October was ruled out by the data.
- Business finding: the water popsicle is sold cheaper today than in
  January, at the same cost; its margin fell from ~64% to ~40%.
- Questions for the company: the April price increase, the Vasito promotion
  in October and the price drop of the water popsicle.
- Learned: .isin(list) is SQL's IN; == to compare; isolating one variable
  (a single pricelist) so the comparison is fair; a hypothesis is confirmed
  or ruled out with data.

### P18 Cost of Balón Colombia Paq x12
- Rule (confirmed with the company): the x12 pack is the box of 12 balones
  that are also sold by the unit (100-20-009). Pack cost = 12 x the unit
  balón cost of the month (or of its last purchase).
- Result: January 44.9% → 44.3% and February 44.0% → 43.9%. There are no
  more sales with no cost in January or March. COP 3,503 remains in February
  (Paleta de Agua Fruta Especial, no recorded purchase); it is documented.
- Lesson: a sale with no cost counts as a 100% margin and inflates the
  result; the quality controls in the monthly summary caught it.
- Learned: merge with how='outer' (FULL OUTER JOIN); .iloc[0] to take the
  first value; if to do something only when a condition is met.
- Problem: when pasting the function I got IndentationError (spaces before
  def). In Python, indentation is part of the code.

### P19 Daily price of the Vasito

**Applied:** created the function `precio_diario()` (daily price). It uses `lineas_helado_mes()`, filters one product and one pricelist, groups by date and calculates the average price per day. I ran it for two periods: 20-Mar to 10-May and 25-Sep to 10-Nov.

**Learned:**
- A function can use another one I already wrote, so I do not repeat code.
- A monthly average can be misleading: a single large sale moves everything. Drilling down to the daily level shows what happened.

**Checked:**
- The price increase was on 1-Apr-2026: from COP 5,546 to 7,059 before VAT (+27.3%).
- In October the list price stayed at COP 7,059. On 22-Oct there was a sale of 7,329 units at COP 4,971, which is 48% of the month's units and pulls the average down to COP 6,046, the same value as in step P17.
- On 28-Apr there was another similar sale: 7,096 units at COP 5,701.
- Compared with the list price, that 22-Oct sale left about COP 15.3 million uninvoiced.

**Pending:** find out whether the 28-Apr and 22-Oct sales went to the same customer, and ask the company whether that special price is authorized.

### P20 The invoices behind the large sales

**Applied:** created the function `ventas_del_dia()` (sales of the day), which groups a day's lines by `documento_id` and sorts them from largest to smallest with `sort_values(ascending=False)` and `head(5)`.

**Learned:** grouping by document takes me from "that day had an odd price" to "which invoice caused it", so I know exactly what to look up in Odoo.

**Checked:**
- 28-Apr: invoice 5081164 has 6,651 units at COP 5,647, and 5081799 has 155 units at the same special price.
- 22-Oct: invoice 5461758 has 7,227 units at COP 4,941.
- On both days, the other invoices are at the list price (COP 7,059).

**Pending:** look up in Odoo the customer, salesperson and discount of those 3 invoices, without publishing names.

### P21 The large-sale invoices in Odoo

**Applied:** a SQL query in production (read-only), `sql/12_large_sale_invoices.sql`: invoice headers (customer, team, salesperson) and the Vasito line (`price_unit`, `discount`).

**Learned:**
- A discount can be given in two ways in Odoo: with the `discount` field or by changing `price_unit`. Both lower the sale, but only the first leaves a clear trail.
- To review discounts it is not enough to look at `discount`: you have to compare the price charged with the list price.

**Checked:**
- All 3 invoices belong to the same customer, the same register and the same salesperson.
- April: COP 8,400 with a 20% discount = COP 5,647 before VAT, same as step P20.
- October: COP 5,880 with no discount = COP 4,941 before VAT, same as step P20.
- Revenue not invoiced compared with the list price: about COP 9.6 M (April) and COP 15.3 M (October).

**Pending:** ask whether this customer's price is authorized and whether the register allows changing prices by hand.

### P22 Margin of the large Vasito sales

**Applied:** created the function `margen_vasito()`, which splits Wholesale Vasito sales into two groups ("Customer A" and "Rest of Wholesale") with `isin()` and `map()`, and calculates price, cost and CM% for each group.

**Learned:**
- With `isin()` I can flag rows based on a list of values, and with `map()` turn that True/False into readable labels.
- A large discount does not always cause a loss, but it does cut the profit per unit a lot: in October Customer A left COP 2,077 per unit, against COP 4,195 for the rest.

**Checked:**
- Same cost per unit in both groups (~COP 2,862): the difference is price only.
- Customer A's CM%: 49.3% in April and 42.0% in October. Rest of Wholesale: 58.7% and 59.4%.
- Had the 22-Oct sale been at the list price, there would be COP 15.3 M more margin and October's CM% would be ~46.4% instead of 45.1%.

**Pending:** ask the company whether Customer A's price is authorized and why it went from 20% to 30%.

### P23 Fact table for Power BI

**Applied:** a loop over the 11 months that calls `lineas_helado_mes()`, combines everything with `pd.concat`, assigns the branch with a dictionary (`map`) and the pricelist name with `merge`, and summarizes with `groupby` by month, branch, pricelist and product. I checked the odd case with `loc` and with `equipos.csv`.

**Learned:**
- A fact table stores quantities that can be added up (units, sales, cost). Percentages do not go there, because they cannot be summed: they are calculated in the visualization tool.
- With `fillna('Otra')` (other), cases that do not fit the dictionary show up instead of being lost without me noticing.
- When two data points contradict each other (the team says Santa Marta/Ciénaga and the journal says Barranquilla), it is better to leave it flagged than to invent a branch.

**Checked:**
- The monthly totals are the same as step P12 (for example, October: COP 605,936,391, CM% 45.1%).
- Result: 14,045 rows.
- 1 line ended up as "Otra": team 47 on an ODBQ invoice from 27-Nov-2026, for COP 46,387 (0.01% of November).

**Pending:** ask why a Barranquilla invoice ended up with the team of the Santa Marta and Ciénaga sales leads. It may come from the Odoo 19 migration or from the salesperson assigned.

### P24 Exporting the fact table

**Applied:** `to_csv` with `index=False` and `encoding='utf-8-sig'`. I rounded the amounts to integers with `round(0).astype('int64')` and added a `fecha` (date) column with the first day of the month.

**Learned:**
- The decimal separator can break an import: in Colombia it is a comma and in Python a period. Exporting whole numbers avoids the problem.
- `utf-8-sig` makes Excel and Power BI read accented characters correctly.

**Checked:**
- 14,045 rows and 9 columns.
- Sales COP 6,517,369,204 and cost COP 3,515,073,832, equal to the sum of the 11 months in step P12. CM% for the year: 46.1%.

### P25 Loading the fact table into Power BI

**Applied:** installed Power BI Desktop (free, from the Microsoft Store). Loaded `data/hechos_margen_2026.csv` with Get data → Text/CSV and checked the data types in Power Query (Transform data). Saved the file as `powerbi/margen_2026.pbix` and added `*.pbix` to `.gitignore`.

**Learned:**
- Power Query is the editor where data is checked and cleaned before being used in the report.
- Power BI guesses each column's type and can get it wrong: it turned `mes` (month, `2026-01`) into a date. I corrected it to text with **Replace current**, which fixes the step where it guessed wrong. With "Add new step" it would have converted the already-broken date to text.
- A `.pbix` stores the data inside, so it has to be treated like the CSVs: it is not uploaded to GitHub.

**Checked:** fecha = Date; mes, sede, lista, codigo_limpio and producto = Text; unidades, venta and costo = Whole number. Ciénaga shows its accent (UTF-8).

### P26 First DAX measures

**Applied:** created 4 measures with New measure:
- `Ventas = SUM(hechos_margen_2026[venta])` (sales)
- `Costo total = SUM(hechos_margen_2026[costo])` (total cost)
- `Mc = [Ventas] - [Costo total]` (contribution margin)
- `Mc % = DIVIDE([Mc], [Ventas])`

**Learned:**
- A measure is recalculated according to the filters (month, branch, pricelist). That is why CM% is a measure and not a column in the CSV.
- `DIVIDE` is like dividing with `/`, but it does not error out when the denominator is zero.
- In DAX, columns are written `table[column]` and measures `[measure]`.
- A measure cannot have the same name as a column, even with different capitalization: "Costo" clashed with the `costo` column, so I named it "Costo total".

**Checked:** the monthly table in Power BI gives the same CM% as Python (October 45.1%, April 49.7%) and the January–November total is the same: sales COP 6,517,369,204, cost COP 3,515,073,832, CM% 46.1%. Monthly amounts differ by a few pesos because each CSV row was rounded to an integer.

### P27 First chart and branch filter

**Applied:** line chart of `Mc %` by `mes`, sorted by month ascending, with a straight (Linear) line and data labels. Added a `sede` (branch) slicer.

**Learned:**
- Power BI sorts by the measure's value unless told otherwise. Always check the axis order (… → Sort axis).
- A smoothed line draws values between months that do not exist. With monthly data a straight line is better.
- A slicer filters every visual on the page, and the measures recalculate on their own.

**Checked:**
- Cartagena in October gives 47.6%, same as Python step P10.
- Cartagena January–November: 49.0%; April: 53.2%.
- Cartagena also drops in October (50.5% → 47.6%), even though the sale to Customer A was in Barranquilla: October's drop has more than one cause.

### P28 Summary cards

**Applied:** a Card with three measures: Ventas, Mc and Mc %. Ventas and Mc are shown in millions; Mc % stays as a percentage. Changed the branch slicer to a dropdown.

**Learned:**
- Power BI's new card accepts several measures in a single visual. "Apply settings to" chooses which measure each format applies to.
- Units (millions) can be set on the visual or on the measure with a custom format (`#,0,,"M"`). On the measure, the format changes across the whole report.

**Checked:** with Barranquilla filtered, the cards show COP 3,915 M in sales, COP 1,743 M of CM and 44.5%, equal to the table total. Barranquilla in October: 44.1%, same as Python step P10.

### P29 CM % bars by branch

**Applied:** horizontal bar chart with `sede` and `Mc %`, with data labels. With **Edit interactions** I disconnected the branch slicer from the bar chart, so it always shows the 4 branches. I excluded "Otra" with a visual-level filter (Filters on this visual).

**Learned:**
- A slicer filters every visual on the page. Edit interactions lets you choose which ones it filters.
- Clicking a bar also filters the page (cross-filter). If it stays selected and I then pick another branch in the slicer, the two filters combine and no data is left. To clear it, click the bar again.
- Filters can apply to a visual, a page or all pages. To remove "Otra" only from the chart, the filter goes on the visual.

**Checked:** the bars show the 4 branches regardless of the slicer, with Cartagena the highest margin (49.0%) and Barranquilla the lowest (44.5%), same as in Python.

### P30 Helados Colombia branding

**Applied:** a custom theme in `powerbi/helados_colombia_theme.json` (blue #1551CC, red #E3000F, yellow #FFD800), imported with Design → Import theme. A title band with a blue rectangle, a text box, the logo and the branch slicer built in. A yellow accent line, chart titles in Spanish and Mc % in red on the card.

**Learned:**
- A Power BI theme is a JSON file. `dataColors` defines the series colors, `textClasses` those of titles and numbers, and `visualStyles` the page background. The theme holds no data, so it can be uploaded to GitHub.
- A dashboard's identity comes from the header (logo, title, colors) and the layout of the elements. Random colors do not give it one.
- Yellow on a white background is hard to read: it works as an accent, not for data.
- View → Selection handles the layer order (Bring to front) and lets you select hidden elements.
- Power BI adds automatic titles in English ("by mes"); they have to be changed by hand.

**Checked:** with the full design applied, the figures did not change: Ventas 6,517 M, Mc 3,002 M, Mc % 46.1%.

### P31 Highlighting the maximum and minimum

**Applied:** a `Color punto` (point color) measure with variables (`VAR`), `ALLSELECTED`, `MAXX`, `MINX` and `SWITCH(TRUE(), ...)`, which returns green for the month with the highest Mc %, red for the lowest and blue for the rest. I applied it to the line's marker color with conditional formatting (fx → Field value). Added accent bars to the cards (blue on Ventas and Mc, red on Mc %).

**Learned:**
- A measure can return text (a color code), and Power BI uses it for conditional formatting.
- `ALLSELECTED` respects the slicer's filters: if I pick a branch, the maximum and minimum are calculated for that branch only.
- `SWITCH(TRUE(), ...)` works like an "if… else if…" with several conditions.

**Checked:** the maximum is April (49.7%) and the minimum is March (43.7%), not October. With Cartagena filtered, the colors move to its own maximum (April, 53.2%) and minimum (March, 45.9%).

**Approval:** the company approved the dashboard screenshot (with logo and figures) for the repository.

### P32 Pricelist slicer

**Applied:** copied the branch slicer, changed its field to `lista` and turned on search. I left it connected to every visual, including the branch bars, to compare branches within the same pricelist.

**Learned:**
- Copying a visual that is already formatted and changing its field is faster than creating a new one.
- Each slicer has its own interactions: the branch slicer does not filter the bars and the pricelist slicer does.
- Comparing branches within the same pricelist separates the price effect from the mix effect.

**Checked:**
- Tarifa Mayorista (wholesale) in October: 49.7%, same as Python step P9. January–November: 52.1%.
- On Wholesale, Barranquilla gets 52.5%, similar to the other branches. Its lower overall CM% (44.5%) comes from the pricelist mix, not from the wholesale price.
- Ciénaga has the lowest Wholesale CM% (49.2%). Pending: find out why.

### P33 Products page

**Applied:** a "Productos" page with the header copied and the slicers synced. New measures: `Unidades total` (total units), `Precio prom = DIVIDE([Ventas], [Unidades total])` (average price) and `Costo prom = DIVIDE([Costo total], [Unidades total])` (average cost). A table by product with conditional formatting (red-to-blue gradient on Mc %) and a scatter chart of Ventas against Mc %, with size by units and an average line.

**Learned:**
- Slicers copied between pages can be synced: a filter on one page also applies on the other.
- A scatter chart crosses two measures and splits products into quadrants. The ones at the bottom right (high sales, low margin) are the ones most worth reviewing.
- The Analytics average line is a simple average across products; it is not the same as the total Mc %, which is weighted by sales.

**Checked:**
- Vasito Colombia on Wholesale: average cost COP 2,857, same as Python.
- On Wholesale, Vaso 200g (49.5%) and Mini Choqui (48.5%) sell a lot and sit below the average. Bolis (44.9%) and Helado 18 Lts Sencillo (~38%) have the lowest margin, but little volume.

### P34 Margin colors on the scatter chart

**Applied:** conditional formatting on the scatter chart's markers (Markers → Color → fx), with a three-color gradient based on `Mc %`: red #E3000F, gray #B3B3B3 and blue #1551CC. Fixed thresholds: 45%, 52% and 56%.

**Learned:**
- In the fx dialog you have to check which field was selected. The first time a different field was picked (the scale went from 2 to 696) and the colors came out reversed.
- With automatic thresholds (minimum and maximum), a single extreme product (Paleta de Agua Fruta Especial, 66.7%) makes almost everything look washed out. Fixing the thresholds as numbers concentrates the scale where the products are.
- In a table, the background color must be soft so the number can be read. In a chart, the color is the data and can be strong.
- The fixed thresholds were designed for Wholesale. With lower-margin pricelists, everything will come out red.
- Update (12-Dec): I changed the thresholds to 42%, 46% and 50% so the chart works for all pricelists (the total), which is the view shown in the README. With the Wholesale thresholds, almost every product came out red.

**Checked:** the red products (Bolis 44.9%, Helado 10 Lts Sencillo 45.6%, Mini Choqui 48.5%, Vaso 200g 49.5%) and the blue ones (Vasito 55.6%, Paleta de Crema 55.9%) match the table.

### P35 README

**Applied:** a README with the story of the project: context, problem, process (SQL → Python → Power BI), calculation rules, checks, findings, structure and privacy.

**Learned:** the README is the first thing anyone sees in the repository. It has to state the result in one line and show the dashboard at the top, leaving the technical detail to the logbook.

### P36 Business context document

**Applied:** `docs/01_business_context.md` with the two companies, the cost calculation (VAT vs ICUI), the branches, the pricelists, the product codes and a glossary.

**Learned:** an analysis cannot be understood without the business context. Why the ICUI is a cost and VAT is not is exactly what explains the difference with the previous report. Writing it forced me to organize rules that were scattered across the logbook.

### P37 Final screenshots and adjustments for publishing

**Applied:**
- New dashboard screenshots with all branches and pricelists (`dashboard_summary.png` and `dashboard_products.png`), with nothing selected. Deleted the previous screenshots.
- Products table sorted by Ventas, so the products that weigh the most are at the top.
- Scatter chart with color thresholds for the total: 42%, 46% and 50%.
- Decided: a yellow center color (#FFD800) instead of gray, because gray blended into the white background and yellow is a brand color. The scale goes red → yellow → blue.
- Anonymized what was left: the customer's name in `sql/12`, an individual's name in `sql/05`, and replaced the name of the person behind the previous report with "the previous report".
- README: duplicate title, email, structure, cover image and product finding.

**Learned:**
- Before taking a dashboard screenshot, click on the background. Otherwise a visual shows up selected or a row highlighted.
- A screenshot must show the same thing the text says. The version filtered by Wholesale (52.1%) contradicted the README's 46.1%.
- The fixed thresholds of conditional formatting depend on the filter. If the view changes, they have to be reviewed.
- Editing a file does not erase what stayed in earlier commits. Before making the repository public, the history has to be cleaned.

**Checked:**
- With all pricelists, three of the four best-selling products sit below the average: Vaso 200g (43.3%), Helado 10 Lts Sencillo (40.9%) and Mini Choqui (43.7%). Vasito Colombia is above it (52.0%).
- Repository review: 0 matches for customer or personal names.

### P38 Publishing with a clean history and translating to English

**Applied:**
- Renamed the original private repository to `helados-margen-contribucion-historial` (backup with the full history) and published a new public repository with a single commit, so no private data remains in the history.
- Translated the whole repository to English: README (with a Spanish version in `README.es.md`), business context, logbook, SQL comments and the notebook's explanations. File names were translated too; column and variable names stay in Spanish because they come from the company's data.

**Learned:**
- To publish a repository whose history contained private data, the simplest approach is a new repository with a single commit, keeping the old one private as a backup.
- If I want to apply for jobs in English, the repository has to be readable in English; the README explains the Spanish names that remain in the data.

**Checked:** the public repository has one commit, 0 matches for private names in the whole history, and every link and image in the README works.
