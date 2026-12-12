# The Real Contribution Margin · Helados Colombia

*[Leer en español](README.es.md)*

An analysis of the contribution margin on ice cream sales at a family-owned distributor (CONHELA S.A.S.), built from its ERP data (Odoo) with **SQL**, **Python (pandas)** and **Power BI**.

> **In one line:** the report the company relied on showed a **57.7%** margin for October 2026. Rebuilding the calculation from the raw data, the real margin was **45.1%**.

![Margin dashboard](powerbi/dashboard_summary.png)

## Context

Helados Colombia is an ice cream factory in Barranquilla, Colombia. Its distributor, CONHELA, buys the product from the factory and sells it through 4 branches (Barranquilla, Cartagena, Santa Marta and Ciénaga), using different pricelists (wholesale, distributors, etc.).

I joined the company in early September 2026 to support the data area. Management was making decisions based on a monthly margin report built in Excel, and when I reviewed it I found it did not match the accounting records.

More detail on the business in [`docs/01_business_context.md`](docs/01_business_context.md) (also available [in Spanish](docs/01_business_context.es.md)).

## The problem

The previous report calculated the margin on assumptions that did not reflect reality:

- **Cost was miscalculated:** it took the amount invoiced by the factory and removed VAT (÷ 1.19), but left out the **ICUI** (Colombia's 20% tax on ultra-processed products), which *is* a cost for the distributor because it cannot be deducted.
- **Theoretical prices instead of invoiced prices:** it used fixed discount bands (0%, 20%, 25%) instead of the actual pricelists each invoice was sold with.

## What I did

| Stage | Tool | What was done |
|---|---|---|
| 1. Explore | SQL (PostgreSQL) | Understand the Odoo schema: invoices, lines, credit notes, pricelists and point of sale. |
| 2. Validate | SQL | Reconcile sales lines against the accounting totals and decide how to treat credit notes. |
| 3. Compute October | SQL | Margin by pricelist, by product and by branch. |
| 4. Automate the year | Python (pandas) | Export the raw data and build a function that computes any month. Result: January to November 2026. |
| 5. Investigate | Python + SQL | Explain why the margin rises in April and drops in October, down to the individual invoices. |
| 6. Visualize | Power BI | Dashboard with summary, trend, branches, pricelists and products. |

The whole process, step by step, including the mistakes I made and how I fixed them, is in the [**project logbook**](logbook.md) (also available [in Spanish](logbook.es.md)).

### Calculation rules

- **Sales** = invoiced amount excluding VAT, net of credit notes (accounting criterion).
- **Cost** = purchase price from the factory × 1.20 (ICUI). VAT is not a cost, because it is deductible.
- The cost of the month's purchases is used; if a product was not purchased that month, its last previous purchase is used.
- **CM %** = (sales − cost) / sales.
- Ice cream only (codes `100-`), excluding resale products such as cones or spoons.

All amounts are in Colombian pesos (COP). "M" means millions of pesos.

### Checks

- SQL and Python give the same result for October: 32,077 lines, sales of COP 605.9 M and a 45.1% CM.
- The final table exported to Power BI adds up exactly to Python's month-by-month calculation.
- Power BI reproduces the same percentages by month, branch and pricelist.

## Findings

1. **The real margin from January to November was 46.1%**, nowhere near the ~58% the previous report suggested.
2. **April was the best month (49.7%)** because of a price increase on April 1. For example, the best-selling product went up 27% (COP 5,546 → 7,059 before VAT). The purchase cost stayed almost flat all year.
3. **October's drop (45.1%) did not come from cost.** It is partly explained by **a single invoice** to an institutional customer (Customer A): 7,227 units at a price 30% below the pricelist. That sale was almost half of that product's units for the month.
4. **Internal-control finding:** in April, the same customer got a 20% discount recorded in the "discount" field. In October, the 30% was applied by **manually changing the unit price**, so the system does not show it as a discount.
5. **By branch:** Cartagena has the highest margin (49.0%) and Barranquilla the lowest (44.5%). But on the wholesale pricelist Barranquilla is on par with the others (52.5%): its overall margin is lower because of the **mix** — it sells more through distributor pricelists.
6. **By product:** of the four best-selling products, three earn less than the average margin (46.1%): Vaso 200g (COP 1,243 M, 43.3%), Helado 10 Lts Sencillo (COP 696 M, 40.9%) and Mini Choqui (COP 691 M, 43.7%). The only large product with a strong margin is Vasito Colombia (52.0%). Given their volume, a small improvement in the price or cost of those three moves the total margin significantly.

![Products page](powerbi/dashboard_products.png)

## Repository structure

```
├── sql/          Numbered SQL queries, each with its result commented underneath
├── python/       Jupyter notebook with the calculation for every month
├── powerbi/      Color theme and dashboard screenshots
├── docs/         Business context (English and Spanish)
├── logbook.md    Project logbook: what I applied, learned and checked at each step
├── logbook.es.md Spanish version of the logbook
└── data/         (not uploaded) Raw data exported from Odoo
```

**About the language of the data:** the source system, the dashboards and the column and variable names in the code are in Spanish, because that is the language of the company's data. The main ones are: `venta` = sales, `costo` = cost, `mc` = contribution margin, `lista` = pricelist, `sede` = branch, `producto` = product, `unidades` = units, `mes` = month. The [business context](docs/01_business_context.md) includes a full glossary.

## Tools

- **SQL**: PostgreSQL (Odoo 19 database), read-only.
- **Python 3**: pandas, Jupyter (VS Code).
- **Power BI Desktop**: DAX measures, conditional formatting, custom theme.
- **Git / GitHub**.

## Privacy

The raw data and the Power BI file are not published. The name of the customer behind the large sales is anonymized ("Customer A"). The company approved publishing the dashboard and the figures in this repository.

## About me and my use of AI

I am a civil engineer with a master's degree in environmental engineering, transitioning into data analytics through self-study, bootcamps and courses. This is my first project with a real company's data.

I used AI (Claude) as a tutor: it guided me through each step, while I wrote and ran the queries and the code, verified the results and made the decisions. My rule was not to move forward with anything I could not explain. That is why the logbook records, for every step, what I applied, what I learned and what I checked.

[LinkedIn](https://linkedin.com/in/jlopez-2a3a84243) · [juanferlopezmendible@gmail.com](mailto:juanferlopezmendible@gmail.com)
