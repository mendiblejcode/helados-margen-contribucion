# Contexto del negocio

*Versión en español. [Read in English](01_business_context.md).*

Este documento explica lo necesario para entender el análisis: quién vende a quién, cómo se calcula el costo y cómo se organizan las ventas.

## Las dos empresas

| Empresa | Rol | En Odoo |
|---|---|---|
| **Helados Colombia (HC)** | Fábrica. Produce el helado en Barranquilla. | `company_id = 1` |
| **CONHELA S.A.S.** | Distribuidora. Le compra el helado a HC y lo vende a sus clientes. | `company_id = 36` |

Son dos empresas de la misma familia que funcionan como una sola operación. **Este análisis es de CONHELA**: su venta es lo que factura a los clientes, y su costo es lo que le paga a HC.

```
HC (fábrica)  ──factura──▶  CONHELA (distribuidora)  ──factura──▶  Clientes
                 costo                                    venta
```

## El costo: por qué el ICUI importa

Cuando HC le factura a CONHELA, la factura lleva dos impuestos:

| Impuesto | Tarifa | ¿Es costo para CONHELA? |
|---|---|---|
| **IVA** | 19% | **No.** CONHELA lo descuenta de su propio IVA por pagar. |
| **ICUI** (impuesto a los productos ultraprocesados) | 20% | **Sí.** No se puede descontar, así que es parte del costo. |

Por eso, en este análisis:

> **Costo unitario = precio base de HC × 1,20**

El reporte anterior quitaba el IVA del total de la factura (÷ 1,19), y con eso el ICUI quedaba mezclado de forma incorrecta. Con el costo subestimado, el margen salía inflado.

## Sedes

CONHELA vende en 4 sedes. En Odoo, cada venta tiene un equipo de ventas (`crm_team`) que indica su sede:

| Sede | Equipos (`team_id`) |
|---|---|
| Barranquilla | 42, 38, 45 |
| Cartagena | 44, 41 |
| Santa Marta | 43 |
| Ciénaga | 46 |

Barranquilla es la sede más grande, porque es donde está la fábrica.

## Listas de precios

Cada cliente compra con una **lista de precios** según su tipo. Una lista de precios es un **precio especial**, no un descuento. En este análisis, "descuento" es solo lo que se escribe en la casilla de descuento de la factura.

| Lista | Para quién |
|---|---|
| **Tarifa Mayorista** | Tiendas y negocios que compran para revender. Es la más usada. |
| **Grupo distribuidor** | Distribuidores, subdistribuidores, cremeros (vendedores ambulantes), Fitness y Horeca. Precio más bajo, porque compran en volumen o revenden a su vez. |
| **Full Service** | Clientes con condiciones de servicio especiales. |
| **Público** | Precio al consumidor final en los puntos de venta. |

La lista se toma de dónde vino la venta:
- **Venta en caja (POS)**: la lista de la orden del punto de venta.
- **Pedido de venta**: la lista del pedido.
- **Nota crédito**: hereda la lista de la factura que anula.

## Productos

Los productos se identifican por su código (`default_code`):

| Código | Qué es | ¿Entra al análisis? |
|---|---|---|
| `100-` | Helado (paletas, vasitos, conos, litros, etc.) | **Sí** |
| `100-57-` | Productos de reventa: conos sueltos, cucharas, hielo seco | No |
| `200-01-` | Domicilios | No |
| `400-` | Impuesto a las bolsas plásticas | No |

Algunos códigos tienen un carácter invisible (`\u200b`) que hay que limpiar antes de compararlos.

**Caso especial:** el *Balón Colombia Paq x12* (`100-20-008`) es una caja de 12 *Balón Colombia X Und* (`100-20-009`). Cuando la caja no tiene compra propia, su costo se calcula como 12 × el costo de la unidad.

## Glosario

| Término | Significado |
|---|---|
| **Venta** | Valor facturado sin IVA, neto de notas crédito. |
| **Costo** | Unidades × costo unitario (precio base de HC × 1,20). |
| **Mc** (margen de contribución) | Venta − costo, en pesos. |
| **Mc %** | Mc / venta. |
| **Nota crédito** | Documento que anula total o parcialmente una factura. Se resta en el mes de la nota (criterio contable). |
| **POS** | Punto de venta: las cajas de las sedes. |
| **Odoo** | El ERP de la empresa. Se actualizó de la versión 18 a la 19 el 27 de noviembre de 2026. |