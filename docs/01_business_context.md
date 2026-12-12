# Business context

*English version. [Leer en español](01_business_context.es.md).*

This document covers what you need to understand the analysis: who sells to whom, how cost is calculated and how sales are organized.

## The two companies

| Company | Role | In Odoo |
|---|---|---|
| **Helados Colombia (HC)** | Factory. Produces the ice cream in Barranquilla. | `company_id = 1` |
| **CONHELA S.A.S.** | Distributor. Buys the ice cream from HC and sells it to its customers. | `company_id = 36` |

They are two companies owned by the same family that run as a single operation. **This analysis is about CONHELA**: its sales are what it invoices to customers, and its cost is what it pays HC.

```
HC (factory)  ──invoice──▶  CONHELA (distributor)  ──invoice──▶  Customers
                 cost                                   sales
```

## Cost: why the ICUI matters

When HC invoices CONHELA, the invoice carries two taxes:

| Tax | Rate | Is it a cost for CONHELA? |
|---|---|---|
| **VAT** (IVA) | 19% | **No.** CONHELA deducts it from its own VAT payable. |
| **ICUI** (tax on ultra-processed products) | 20% | **Yes.** It cannot be deducted, so it is part of the cost. |

That is why, in this analysis:

> **Unit cost = HC base price × 1.20**

The previous report removed VAT from the invoice total (÷ 1.19), which mixed the ICUI in incorrectly. With cost underestimated, the margin came out inflated.

## Branches

CONHELA sells through 4 branches (*sedes*). In Odoo, every sale has a sales team (`crm_team`) that identifies its branch:

| Branch | Teams (`team_id`) |
|---|---|
| Barranquilla | 42, 38, 45 |
| Cartagena | 44, 41 |
| Santa Marta | 43 |
| Ciénaga | 46 |

Barranquilla is the largest branch, since it is where the factory is.

## Pricelists

Each customer buys with a **pricelist** according to its type. A pricelist is a **special price**, not a discount. In this analysis, "discount" means only what is entered in the discount field of the invoice.

| Pricelist | For whom |
|---|---|
| **Tarifa Mayorista** (wholesale) | Shops and businesses that buy to resell. The most used. |
| **Distributor group** | Distributors, sub-distributors, *cremeros* (street vendors), Fitness and Horeca. Lower price, because they buy in volume or resell in turn. |
| **Full Service** | Customers with special service conditions. |
| **Público** (retail) | Price for the end consumer at the points of sale. |

The pricelist is taken from where the sale came from:
- **Point-of-sale (POS) sale**: the pricelist of the POS order.
- **Sales order**: the pricelist of the order.
- **Credit note**: inherits the pricelist of the invoice it reverses.

## Products

Products are identified by their code (`default_code`):

| Code | What it is | Included in the analysis? |
|---|---|---|
| `100-` | Ice cream (popsicles, cups, cones, tubs, etc.) | **Yes** |
| `100-57-` | Resale products: loose cones, spoons, dry ice | No |
| `200-01-` | Home deliveries | No |
| `400-` | Plastic bag tax | No |

Some codes contain an invisible character (`​`) that has to be removed before comparing them.

**Special case:** *Balón Colombia Paq x12* (`100-20-008`) is a box of 12 *Balón Colombia X Und* (`100-20-009`). When the box has no purchase of its own, its cost is calculated as 12 × the unit cost.

## Glossary

| Term (Spanish in the data) | Meaning |
|---|---|
| **Sales** (`venta`) | Invoiced amount excluding VAT, net of credit notes. |
| **Cost** (`costo`) | Units × unit cost (HC base price × 1.20). |
| **CM** (`mc`, contribution margin) | Sales − cost, in pesos. |
| **CM %** (`mc_pct`, `Mc %`) | CM / sales. |
| **Pricelist** (`lista`) | The price table a customer buys with. |
| **Branch** (`sede`) | One of the 4 points of sale. |
| **Units** (`unidades`) | Quantity sold, net of returns. |
| **Credit note** (*nota crédito*) | Document that fully or partially reverses an invoice. It is subtracted in the month of the note (accounting criterion). |
| **POS** | Point of sale: the cash registers at the branches. |
| **Odoo** | The company's ERP. Upgraded from version 18 to 19 on November 27, 2026. |
