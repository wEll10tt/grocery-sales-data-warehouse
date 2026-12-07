
-- ==============================================
-- Removing old DW tables to start fresh
-- ==============================================

DROP TABLE IF EXISTS grocery_dw.sales_fact CASCADE;
DROP TABLE IF EXISTS grocery_dw.products_dim CASCADE;
DROP TABLE IF EXISTS grocery_dw.customers_dim CASCADE;
DROP TABLE IF EXISTS grocery_dw.employees_dim CASCADE;
DROP TABLE IF EXISTS grocery_dw.locations_dim CASCADE;
DROP TABLE IF EXISTS grocery_dw.time_dim CASCADE;

-- ==============================================
-- Creating Dimension Tables
-- ==============================================

-- Customers Dimension
CREATE TABLE grocery_dw.customers_dim (
    CustomerID INT PRIMARY KEY,
    FirstName VARCHAR(100),
    MiddleInitial CHAR(1),
    LastName VARCHAR(100),
    Address TEXT
);

-- Employees Dimension
CREATE TABLE grocery_dw.employees_dim (
    EmployeeID INT PRIMARY KEY,
    FirstName VARCHAR(100),
    LastName VARCHAR(100),
    HireDate DATE
);

-- Locations Dimension
CREATE TABLE grocery_dw.locations_dim (
    LocationID SERIAL PRIMARY KEY,
    CityName VARCHAR(100),
    Zipcode VARCHAR(20),
    CountryName VARCHAR(100),
    CountryCode VARCHAR(10)
);

-- Products Dimension
CREATE TABLE grocery_dw.products_dim (
    ProductID SERIAL PRIMARY KEY,
    ProductName VARCHAR(255),
    CategoryName VARCHAR(100),
    Price NUMERIC(10,2),
    Class VARCHAR(50),
    ModifyDate TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    Resistant VARCHAR(20),
    IsAllergenic VARCHAR(50),
    VitalityDays INT
);

-- Time Dimension
CREATE TABLE grocery_dw.time_dim (
    TimeID SERIAL PRIMARY KEY,
    FullDate DATE NOT NULL UNIQUE,
    Day INT NOT NULL,
    Month INT NOT NULL,
    Year INT NOT NULL,
    Weekday VARCHAR(10) NOT NULL
);

-- ==============================================
-- Creating Fact Table
-- ==============================================

-- Sales Fact Table (line-item grain, one row per item sold)
CREATE TABLE grocery_dw.sales_fact (
    SalesID SERIAL PRIMARY KEY,
    CustomerID INT NOT NULL REFERENCES grocery_dw.customers_dim(CustomerID),
    EmployeeID INT NOT NULL REFERENCES grocery_dw.employees_dim(EmployeeID),
    ProductID INT NOT NULL REFERENCES grocery_dw.products_dim(ProductID),
    LocationID INT NOT NULL REFERENCES grocery_dw.locations_dim(LocationID),
    TimeID INT NOT NULL REFERENCES grocery_dw.time_dim(TimeID),
    Quantity INT CHECK (Quantity > 0),
    Discount NUMERIC(10,2) DEFAULT 0 CHECK (Discount >= 0),
    Unit_Price NUMERIC(10,2) NOT NULL CHECK (Unit_Price >= 0),
    Line_Total NUMERIC(10,2) GENERATED ALWAYS AS ((Unit_Price * Quantity) - Discount) STORED
);


-- =======================================
/*  Populating the tables from OLTP DB */
-- =======================================

/* Populating Products_dim from oltp.Categories and oltp.Products */

INSERT INTO grocery_dw.products_dim (ProductID, ProductName, CategoryName, Price, Class, ModifyDate, Resistant, IsAllergenic, VitalityDays)
SELECT p.ProductID, p.ProductName, c.CategoryName, p.Price, p.Class, p.ModifyDate, p.Resistant, p.IsAllergenic, p.VitalityDays
FROM grocery_oltp.products p
JOIN grocery_oltp.categories c ON p.CategoryID = c.CategoryID;

/* Populating Locations_dim from oltp.cities and oltp.countries */

INSERT INTO grocery_dw.locations_dim (LocationID, CityName, Zipcode, CountryName, CountryCode)
SELECT c.CityID, c.CityName, c.Zipcode, co.CountryName, co.CountryCode
FROM grocery_oltp.cities c
JOIN grocery_oltp.countries co ON c.CountryID = co.CountryID;

/* Populating Customers_dim from oltp.Customers */

INSERT INTO grocery_dw.customers_dim (CustomerID, FirstName, MiddleInitial, LastName, Address)
SELECT CustomerID, FirstName, MiddleInitial, LastName, Address 
FROM grocery_oltp.customers;

/* Populating Employees_dim from oltp.Employees */

INSERT INTO grocery_dw.employees_dim (EmployeeID, FirstName, LastName, HireDate)
SELECT EmployeeID, FirstName, LastName, HireDate 
FROM grocery_oltp.employees;

/* Populating Time_dim from oltp.Sales */

INSERT INTO grocery_dw.time_dim (FullDate, Day, Month, Year, Weekday)
SELECT DISTINCT SalesDate, EXTRACT(DAY FROM SalesDate), EXTRACT(MONTH FROM SalesDate), EXTRACT(YEAR FROM SalesDate), TO_CHAR(SalesDate, 'Day')
FROM grocery_oltp.sales;


-- =======================================
/*  Populating Sales_fact table from _dim tables */
-- =======================================

/* Populating Sales_fact from _dim tables - using employee location ID to update location */

INSERT INTO grocery_dw.sales_fact (
    CustomerID, EmployeeID, ProductID, LocationID, TimeID,
    Quantity, Discount, Unit_Price
)
SELECT
    c.CustomerID,
    e.EmployeeID,
    p.ProductID,
    l.LocationID,
    t.TimeID,
    s.Quantity,
    s.Discount,
    p.Price
FROM grocery_oltp.sales s

-- Join to DIM tables
JOIN grocery_dw.customers_dim c ON s.CustomerID = c.CustomerID
JOIN grocery_dw.employees_dim e ON s.SalesPersonID = e.EmployeeID
JOIN grocery_dw.products_dim p ON s.ProductID = p.ProductID
JOIN grocery_dw.time_dim t ON s.SalesDate = t.FullDate

-- Use employee's city to find location
JOIN grocery_oltp.employees emp ON s.SalesPersonID = emp.EmployeeID
JOIN grocery_dw.locations_dim l ON emp.CityID = l.LocationID;