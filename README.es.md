# Margen de contribución real · Helados Colombia

*[Read in English](README.md)*

Análisis del margen de contribución de la venta de helado de una distribuidora familiar (CONHELA S.A.S.), a partir de los datos de su ERP (Odoo), con **SQL**, **Python (pandas)** y **Power BI**.

> **En una línea:** el reporte que usaba la empresa mostraba un margen del **57,7%** para octubre de 2026. Reconstruyendo el cálculo desde los datos crudos, el margen real fue **45,1%**.

![Tablero de margen](powerbi/dashboard_summary.png)


## Contexto

Helados Colombia es una fábrica de helados de Barranquilla (Colombia). Su distribuidora, CONHELA, le compra el producto y lo vende en 4 sedes (Barranquilla, Cartagena, Santa Marta y Ciénaga), con distintas listas de precios (mayorista, distribuidores, etc.).

Llegué a la empresa a inicios de septiembre de 2026 a apoyar el área de datos. La gerencia tomaba decisiones con un reporte mensual de margen hecho en Excel, y al revisarlo encontré que no coincidía con la contabilidad.

Más detalle del negocio en [`docs/01_business_context.es.md`](docs/01_business_context.es.md) (también [en inglés](docs/01_business_context.md)).

## El problema

El reporte anterior calculaba el margen con supuestos que no correspondían a la realidad:

- **Costo mal calculado:** tomaba el valor facturado por la fábrica y le quitaba el IVA (÷ 1,19), pero dejaba por fuera el **ICUI** (impuesto del 20% a ultraprocesados), que para la distribuidora sí es costo.
- **Precios teóricos en lugar de precios facturados:** usaba bloques de descuento fijos (0%, 20%, 25%) y no las listas de precios reales con las que se vendió cada factura.

## Qué hice

| Etapa | Herramienta | Qué se hizo |
|---|---|---|
| 1. Explorar | SQL (PostgreSQL) | Entender el esquema de Odoo: facturas, líneas, notas crédito, listas de precios y punto de venta. |
| 2. Validar | SQL | Cuadrar las líneas de venta contra el total contable y decidir el tratamiento de las notas crédito. |
| 3. Calcular octubre | SQL | Margen por lista de precios, por producto y por sede. |
| 4. Automatizar el año | Python (pandas) | Exportar los datos crudos y armar una función que calcula cualquier mes. Resultado: enero a noviembre de 2026. |
| 5. Investigar | Python + SQL | Explicar por qué sube el margen en abril y por qué baja en octubre, hasta llegar a las facturas puntuales. |
| 6. Visualizar | Power BI | Tablero con resumen, tendencia, sedes, listas y productos. |

Todo el proceso, paso a paso y con los errores que cometí y cómo los corregí, está en la [**bitácora**](logbook.es.md) (también [en inglés](logbook.md)).

### Reglas de cálculo

- **Venta** = valor facturado sin IVA, neto de notas crédito (criterio contable).
- **Costo** = precio de compra a la fábrica × 1,20 (ICUI). El IVA no es costo, porque es descontable.
- Se usa el costo de las compras del mes; si un producto no se compró ese mes, se toma su última compra anterior.
- **Mc %** = (venta − costo) / venta.
- Solo helado (códigos `100-`), sin productos de reventa como conos o cucharas.

### Comprobaciones

- SQL y Python dan el mismo resultado para octubre: 32.077 líneas, venta $605,9 M y Mc% 45,1%.
- La tabla final exportada para Power BI suma exactamente lo mismo que el cálculo mes a mes de Python.
- Power BI reproduce los mismos porcentajes por mes, sede y lista.

## Hallazgos

1. **El margen real de enero a noviembre fue 46,1%**, no cercano al 58% que sugería el reporte anterior.
2. **Abril fue el mejor mes (49,7%)** por un aumento de precios el 1 de abril. Por ejemplo, el producto más vendido subió 27% ($5.546 → $7.059 sin IVA). El costo de compra se mantuvo casi constante todo el año.
3. **La baja de octubre (45,1%) no vino del costo.** Se explica en parte por **una sola factura** a un cliente institucional (Cliente A), con 7.227 unidades a un precio 30% por debajo de la lista. Esa venta fue casi la mitad de las unidades del mes de ese producto.
4. **Hallazgo de control:** en abril, al mismo cliente se le dio 20% de descuento registrado en el campo "descuento". En octubre, el 30% se aplicó **cambiando el precio unitario a mano**, así que en el sistema no aparece como descuento.
5. **Por sede:** Cartagena tiene el mayor margen (49,0%) y Barranquilla el menor (44,5%). Pero en la lista mayorista Barranquilla está al nivel de las demás (52,5%): su margen total es más bajo por la **mezcla**, porque vende más a listas de distribuidor.
6. **Por producto:** de los cuatro productos que más venden, tres dejan menos margen que el promedio (46,1%): Vaso 200g ($1.243 M, 43,3%), Helado 10 Lts Sencillo ($696 M, 40,9%) y Mini Choqui ($691 M, 43,7%). El único grande con buen margen es el Vasito Colombia (52,0%). Por su volumen, una mejora pequeña en el precio o el costo de esos tres mueve mucho el margen total.
![Página de productos](powerbi/dashboard_products.png)

## Estructura del repositorio

```
├── sql/          Consultas SQL numeradas, con el resultado comentado debajo de cada una
├── python/       Cuaderno Jupyter con el cálculo de todos los meses
├── powerbi/      Tema de colores y capturas del tablero
├── docs/         Contexto del negocio (en español e inglés)
├── logbook.es.md Bitácora del proyecto: qué hice, qué aprendí y qué comprobé en cada paso
├── logbook.md    La misma bitácora en inglés
└── data/         (no se sube) Datos crudos exportados de Odoo
```

## Herramientas

- **SQL**: PostgreSQL (base de datos de Odoo 19), en modo solo lectura.
- **Python 3**: pandas, Jupyter (VS Code).
- **Power BI Desktop**: medidas en DAX, formato condicional, tema propio.
- **Git / GitHub**.

## Privacidad

Los datos crudos y el archivo de Power BI no se publican. El nombre del cliente de las ventas grandes está anonimizado ("Cliente A"). La empresa aprobó la publicación del tablero y las cifras de este repositorio.

## Sobre mí y el uso de IA

Soy ingeniero civil con maestría en ingeniería ambiental, en transición al análisis de datos de manera autodidacta y junto a Bootcamps y cursos. Este es mi primer proyecto con datos reales de una empresa.

Usé IA (Claude) como tutor: me guiaba en cada paso y yo escribía y ejecutaba las consultas y el código, verificaba los resultados y tomaba las decisiones. Mi regla fue no avanzar con nada que no pudiera explicar. Por eso la bitácora registra, en cada paso, qué apliqué, qué aprendí y qué comprobé.

[LinkedIn](https://linkedin.com/in/jlopez-2a3a84243) · [juanferlopezmendible@gmail.com](mailto:juanferlopezmendible@gmail.com).