# Data and setup

## Source

[Grocery Sales Database](https://www.kaggle.com/datasets/andrexibiza/grocery-sales-dataset) on Kaggle: simulated grocery sales data from January 1 to May 9, 2018. The CSV files are not included in this repository (`sales.csv` alone is about 517 MB, over GitHub's file size limit). Download them from Kaggle.

| File | Contents |
|---|---|
| `categories.csv` | Product categories |
| `cities.csv` | Cities with zip code and country |
| `countries.csv` | Countries and country codes |
| `customers.csv` | Customers (about 98,800 rows) |
| `employees.csv` | Salespeople, with the city each works in (23 rows) |
| `products.csv` | Products with price, category, class and shelf-life attributes (452 rows) |
| `sales.csv` | Line-item sales transactions (the largest file) |

The data is simulated, so customer and employee names and addresses are not real people.

## Setting up the database

`sql/build_dw.sql` builds the warehouse from a PostgreSQL schema named `grocery_oltp` that already holds the seven tables above. That source schema was set up in pgAdmin during the course and its script is not part of this repository. To reproduce it:

1. **Create a database and the two schemas** (PostgreSQL 12 or later, which added generated columns; the course used PostgreSQL 17):

   ```sql
   CREATE SCHEMA grocery_oltp;
   CREATE SCHEMA grocery_dw;
   ```

2. **Create the source tables in `grocery_oltp`.** One table per CSV, named `categories`, `cities`, `countries`, `customers`, `employees`, `products` and `sales`, with columns that match each CSV's header. The column types used in the course are shown in the source ERD: [`images/source-oltp-erd.png`](../images/source-oltp-erd.png). Two details matter for the build script:
   - In `products`, name the allergen column `IsAllergenic` (the CSV header is `IsAllergic`).
   - In `sales`, the build script uses `SalesPersonID`, `CustomerID`, `ProductID`, `Quantity`, `Discount` and `SalesDate`.

3. **Load each CSV**, for example with `psql`:

   ```sql
   \copy grocery_oltp.categories FROM 'categories.csv' WITH (FORMAT csv, HEADER true)
   \copy grocery_oltp.sales      FROM 'sales.csv'      WITH (FORMAT csv, HEADER true)
   ```

   (Repeat for the other five files. Loading `sales.csv` takes a few minutes.)

4. **Build the warehouse:** run `sql/build_dw.sql`. It drops and recreates the `grocery_dw` tables, then loads them. The fact-table load inserts about 6.8 million rows, so allow some time.

5. **Check the row counts** against the course results:

   | Table | Rows |
   |---|---|
   | `customers_dim` | 98,759 |
   | `employees_dim` | 23 |
   | `products_dim` | 452 |
   | `locations_dim` | 96 |
   | `time_dim` | 130 |
   | `sales_fact` | 6,758,125 |
