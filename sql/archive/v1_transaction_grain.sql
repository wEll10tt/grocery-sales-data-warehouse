-- ==============================================
/* Removing original tables to avoid conflicts */
-- ==============================================

DROP TABLE IF EXISTS grocery_dw.sales_fact CASCADE;
DROP TABLE IF EXISTS grocery_dw.sales_dim CASCADE;
DROP TABLE IF EXISTS grocery_dw.transaction_dim CASCADE;
DROP TABLE IF EXISTS grocery_dw.products_dim CASCADE;
DROP TABLE IF EXISTS grocery_dw.customers_dim CASCADE;
DROP TABLE IF EXISTS grocery_dw.employees_dim CASCADE;
DROP TABLE IF EXISTS grocery_dw.locations_dim CASCADE;
DROP TABLE IF EXISTS grocery_dw.time_dim CASCADE;

-- ==============================================
/* Creating dimension tables in correct order: Customers_dim, Employees_dim, 
Locations_dim, Products_dim, Time_dim, Transaction_dim, Sales_dim, Sales_fact */
-- ==============================================

/* Customers_dim table */

CREATE TABLE grocery_dw.customers_dim (
    CustomerID INT PRIMARY KEY,
    FirstName VARCHAR(100),
    MiddleInitial CHAR(1),
    LastName VARCHAR(100),
    Address TEXT
);

/* Employees_dim table */

CREATE TABLE grocery_dw.employees_dim (
    EmployeeID INT PRIMARY KEY,
    FirstName VARCHAR(100),
    LastName VARCHAR(100),
    HireDate DATE
);

/* Locations_dim table */

CREATE TABLE grocery_dw.locations_dim (
    LocationID SERIAL PRIMARY KEY,
    CityName VARCHAR(100),
    Zipcode VARCHAR(20),
    CountryName VARCHAR(100),
    CountryCode VARCHAR(10)
);

/* Products_dim table */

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

/* Time_dim table */

CREATE TABLE grocery_dw.time_dim (
    TimeID SERIAL PRIMARY KEY,
    FullDate DATE NOT NULL UNIQUE,
    Day INT NOT NULL,
    Month INT NOT NULL,
    Year INT NOT NULL,
    Weekday VARCHAR(10) NOT NULL
);

/* Transaction_dim table */

CREATE TABLE grocery_dw.transaction_dim (
    TransactionID SERIAL PRIMARY KEY,
    CustomerID INT NOT NULL REFERENCES grocery_dw.customers_dim(CustomerID),
    EmployeeID INT NOT NULL REFERENCES grocery_dw.employees_dim(EmployeeID),
    LocationID INT NOT NULL REFERENCES grocery_dw.locations_dim(LocationID),
    SalesDateID INT NOT NULL REFERENCES grocery_dw.time_dim(TimeID),
    Total_Sale_Amount NUMERIC(10,2) NOT NULL
);

/* Sales_dim table */

CREATE TABLE grocery_dw.sales_dim (
    SalesNumber VARCHAR(50) PRIMARY KEY,
    TransactionID INT,
    ProductID INT NOT NULL REFERENCES grocery_dw.products_dim(ProductID),
    CustomerID INT NOT NULL,
    EmployeeID INT NOT NULL,
    SalesDate DATE NOT NULL,
    Quantity INT CHECK (Quantity > 0),
    Discount NUMERIC(10,2) DEFAULT 0 CHECK (Discount >= 0),
    Unit_Price NUMERIC(10,2) NOT NULL CHECK (Unit_Price >= 0),
    Line_Total NUMERIC(10,2) NOT NULL CHECK (Line_Total >= 0)
);

/* Sales_fact table */

CREATE TABLE grocery_dw.sales_fact (
    SalesID SERIAL PRIMARY KEY,
    TransactionID INT NOT NULL REFERENCES grocery_dw.transaction_dim(TransactionID),
    CustomerID INT NOT NULL REFERENCES grocery_dw.customers_dim(CustomerID),
    EmployeeID INT NOT NULL REFERENCES grocery_dw.employees_dim(EmployeeID),
    LocationID INT NOT NULL REFERENCES grocery_dw.locations_dim(LocationID),
    SalesDateID INT NOT NULL REFERENCES grocery_dw.time_dim(TimeID),
	SalesNumbers TEXT,
	ProductIDs TEXT,
    Total_Quantity INT CHECK (Total_Quantity > 0),
    Total_Discount NUMERIC(10,2) DEFAULT 0 CHECK (Total_Discount >= 0),
    Total_Sale_Amount NUMERIC(10,2) NOT NULL CHECK (Total_Sale_Amount >= 0)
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
/*  Populating the Transaction_dim, Sales_dim, and Sales_fact tables from OLTP and _dim tables */
-- =======================================

/* Serious issues with this section - the original OLTP DB had every item in a transaction separated into single items by line with a unique transactionnumber. Getting actual transactions required grouping items by customer, employeeID and date and then summing the purchases to get a transaction total in the new transaction table. There was also an issue finding the correct location id. The OLTP sales table doesn't reference location at all, only employees and customers tables do. I decided to use the employee location to represent a specific store where the transaction took place */

/* Populating Transaction_dim - Matching SalesPersonID to EmployeeID, Summing total prices as Total_Sale_Amount, Getting TimeID as a FullDate, Getting CityID as a LocationID */

INSERT INTO grocery_dw.transaction_dim (CustomerID, EmployeeID, LocationID, SalesDateID, Total_Sale_Amount)
SELECT  
    s.CustomerID, 
    s.SalesPersonID AS EmployeeID, 
    e.CityID AS LocationID,  
    t.TimeID, 
    SUM(s.TotalPrice) AS Total_Sale_Amount
FROM grocery_oltp.sales s
JOIN grocery_oltp.employees e ON s.SalesPersonID = e.EmployeeID  
JOIN grocery_dw.locations_dim l ON e.CityID = l.LocationID
JOIN grocery_dw.time_dim t ON s.SalesDate = t.FullDate
GROUP BY s.CustomerID, s.SalesPersonID, e.cityid, t.TimeID;



/* Populating Sales_dim with data from oltp.Sales - Setting negative prices to 0 to avoid errors. */

INSERT INTO grocery_dw.sales_dim (SalesNumber, ProductID, CustomerID, EmployeeID, SalesDate, Quantity, Discount, Unit_Price, Line_Total)
SELECT s.TransactionNumber, s.ProductID, s.CustomerID, s.SalesPersonID, s.SalesDate, s.Quantity, s.Discount, p.Price, GREATEST((p.Price * s.Quantity) - s.Discount, 0)
FROM grocery_oltp.sales s
JOIN grocery_oltp.products p ON s.ProductID = p.ProductID;


/* Updating Sales_dim with appropriate TransactionID column so that Transaction_dim and Sales_dim are related for Sales_fact */

UPDATE grocery_dw.sales_dim s
SET TransactionID = t.TransactionID
FROM grocery_dw.transaction_dim t
WHERE s.CustomerID = t.CustomerID
AND s.EmployeeID = t.EmployeeID
AND s.SalesDate = (SELECT FullDate FROM grocery_dw.time_dim WHERE TimeID = t.SalesDateID);



/* Populating Sales_fact from _dim tables - aggregating totals for quantity of items sold, total discount, and line_total from sales_dim information */

INSERT INTO grocery_dw.sales_fact (
    TransactionID, CustomerID, EmployeeID, LocationID, SalesDateID, 
    Total_Quantity, Total_Discount, Total_Sale_Amount, ProductIDs, SalesNumbers
)
SELECT  
    s.TransactionID, 
    t.CustomerID,
    t.EmployeeID,
    t.LocationID,
    t.SalesDateID,
    SUM(s.Quantity) AS Total_Quantity,
    SUM(s.Discount) AS Total_Discount,
    SUM(s.Line_Total) AS Total_Sale_Amount,
    STRING_AGG(DISTINCT CAST(s.ProductID AS TEXT), ', ') AS ProductIDs, -- Ensures all product IDs are stored correctly
    STRING_AGG(DISTINCT s.SalesNumber, ', ') AS SalesNumbers  -- Ensures all sales numbers are included
FROM grocery_dw.sales_dim s
JOIN grocery_dw.transaction_dim t 
    ON s.TransactionID = t.TransactionID
GROUP BY s.TransactionID, t.CustomerID, t.EmployeeID, t.LocationID, t.SalesDateID;



