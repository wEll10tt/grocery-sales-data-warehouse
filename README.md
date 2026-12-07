# Grocery Sales Data Warehouse

A PostgreSQL star-schema data warehouse built from a grocery point-of-sale database: line-item grain, five dimensions, and SQL ETL that loads about 6.8 million sales rows. The final design is a revision of an earlier model, reworked after design review to follow dimensional-modeling best practices.

**Course:** MIS541 Data Warehousing in Enterprise Environments, Colorado State University Global (April 2025)

![Final star schema](images/star-schema.png)

---

## Contents

- [Business process and questions](#business-process-and-questions)
- [Data](#data)
- [Design](#design)
- [From first draft to final design](#from-first-draft-to-final-design)
- [Results](#results)
- [How to run](#how-to-run)
- [Limitations](#limitations)
- [Course work vs. portfolio additions](#course-work-vs-portfolio-additions)

## Business process and questions

The warehouse models the **retail grocery sales process** at the level of individual items sold, linking each sale to the customer, product, salesperson, store location and date. It is designed to answer five business questions:

1. Which products generate the most revenue, and how do sales vary by category?
2. What are the peak sales periods across days, months and seasons?
3. Which customers are the most valuable, and how often do they shop?
4. Which store locations perform best, and which need improvement?
5. How do employee sales vary, and who are the top performers?

## Data

The source is the [Grocery Sales Database](https://www.kaggle.com/datasets/andrexibiza/grocery-sales-dataset) on Kaggle: simulated sales from January 1 to May 9, 2018, in seven normalized tables (sales, products, categories, customers, employees, cities, countries). The CSV files are not included here; see [`data/README.md`](data/README.md) for the source and setup steps.

![Source OLTP schema](images/source-oltp-erd.png)

## Design

**Grain:** one row in `sales_fact` per product sold in a transaction. This lowest-level grain supports roll-ups to any combination of product, customer, employee, location and date.

**Fact table: `sales_fact`**
- Foreign keys to all five dimensions
- Measures: `Quantity`, `Unit_Price`, `Discount`
- `Line_Total`, a PostgreSQL generated column: `(Unit_Price * Quantity) - Discount`, so totals are always calculated the same way
- Constraints: `Quantity > 0`, `Discount >= 0`, `Unit_Price >= 0`, and `NOT NULL` foreign keys

**Dimensions**

| Dimension | Key attributes | Built from |
|---|---|---|
| `customers_dim` | Name, address | customers |
| `employees_dim` | Name, hire date | employees |
| `products_dim` | Name, **category**, price, class, durability, allergen flag, shelf life | products + categories (flattened) |
| `locations_dim` | City, zip code, **country** | cities + countries (flattened) |
| `time_dim` | Full date, day, month, year, weekday | distinct sale dates |

**ETL:** a single SQL script (`sql/build_dw.sql`) drops and recreates the warehouse tables, loads the dimensions directly from the source schema, then loads the fact table by joining each sale to its dimension keys.

**Store location:** the source sales table has no store location. Each sale is assigned to the city of the employee who made it, which gives a consistent basis for store-level reporting.

## From first draft to final design

The first version (kept in [`sql/archive/v1_transaction_grain.sql`](sql/archive/v1_transaction_grain.sql)) was reworked after design review. The changes documented in the course report:

| Issue in the first draft | Resolution in the final design |
|---|---|
| Extra intermediary tables (`sales_dim`, `transaction_dim`) added to mimic real-world systems | Removed; all transaction data centralized in `sales_fact` |
| Fact grain at the transaction level, which limited analysis to sale totals | Changed to one row per product sold, enabling item-level reporting |
| Normalized dimensions spread across several tables | Flattened: categories into products, cities and countries into locations |
| Inconsistent ETL with mismatched foreign keys and derived values | Rewritten to load every table directly from the source with clear key references |
| No location context for sales | Employee's city used as the transaction location |
| Inconsistent total and discount calculations | `Line_Total` defined once as a generated column |
| Model not visually a true star | Central `sales_fact` connected directly to five dimensions |

**Lessons from the redesign:** start from the business process rather than the available data; fix the grain early; keep the star simple; and treat review feedback as part of the design process.

## Results

The warehouse was built and loaded in PostgreSQL 17 (pgAdmin). Row counts after the final load:

| Table | Rows |
|---|---|
| `sales_fact` | 6,758,125 |
| `customers_dim` | 98,759 |
| `products_dim` | 452 |
| `locations_dim` | 96 |
| `time_dim` | 130 |
| `employees_dim` | 23 |

![First 10 rows of sales_fact](images/sales-fact-sample.png)

## How to run

Requires PostgreSQL 12 or later and the Kaggle CSV files. The build script expects the source tables to be loaded into a `grocery_oltp` schema first; [`data/README.md`](data/README.md) lists the steps. Then run:

```bash
psql -d <your_database> -f sql/build_dw.sql
```

## Limitations

- **Discount handling.** In the source data, `Discount` holds values such as 0.10 and 0.20, which look like percentage rates. `Line_Total` subtracts the discount as a dollar amount, so a 10% discount on a $744.84 line reduces it by $0.10 rather than $74.48 (see row 1 of the sample above). Discounted line totals are therefore likely overstated.
- **List price as unit price.** `Unit_Price` comes from the product's list price, not a price recorded on the sale.
- **Inferred store location.** Location is the salesperson's city, an assumption made because the source has none.
- **Simulated data** covering about four months, so seasonal analysis is limited.
- **No analytical queries included.** The warehouse is designed to answer the five business questions, but the queries and their results are not part of this project.

## Course work vs. portfolio additions

- **Original course work (March–April 2025):** the warehouse design, `sql/build_dw.sql` (final script), `sql/archive/v1_transaction_grain.sql` (first draft), the diagrams and screenshots, the row counts and the redesign analysis summarized above, from the course report.
- **Added for this portfolio (December 2026):** this README, `data/README.md` with setup instructions, `.gitignore` and `LICENSE`. The SQL is unchanged.

## Author

Whitney Elliott
