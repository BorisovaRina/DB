USE TechStorePractice;
GO

-- Удаляем таблицы DWH в правильном порядке (сначала таблицу фактов, затем измерения)
DROP TABLE IF EXISTS Fact_Sales;
DROP TABLE IF EXISTS Dim_Date;
DROP TABLE IF EXISTS Dim_Customer_Cohort;
DROP TABLE IF EXISTS Dim_Product;
DROP TABLE IF EXISTS Dim_Order_Status;
GO

-- 1. Измерение календаря
CREATE TABLE Dim_Date (
    date_key INT CONSTRAINT PK_Dim_Date PRIMARY KEY, -- формат ГГГГММДД, например 20261211
    full_date DATE NOT NULL UNIQUE,
    [year] SMALLINT NOT NULL,
    [quarter] TINYINT NOT NULL,
    [month] TINYINT NOT NULL,
    month_name NVARCHAR(20) NOT NULL,
    is_weekend BIT NOT NULL
);

-- 2. Измерение покупателей и когорт (без лишних персональных данных)
CREATE TABLE Dim_Customer_Cohort (
    customer_key INT IDENTITY(1,1) CONSTRAINT PK_Dim_Customer_Cohort PRIMARY KEY,
    customer_natural_id INT NOT NULL,
    cohort_month CHAR(7) NOT NULL, -- когорта, например '2026-01'
    segment NVARCHAR(30) NOT NULL
);

-- 3. Измерение товаров
CREATE TABLE Dim_Product (
    product_key INT IDENTITY(1,1) CONSTRAINT PK_Dim_Product PRIMARY KEY,
    product_natural_id INT NOT NULL,
    sku NVARCHAR(40) NOT NULL,
    product_name NVARCHAR(150) NOT NULL,
    category_name NVARCHAR(80) NOT NULL
);

-- 4. Измерение статусов заказа
CREATE TABLE Dim_Order_Status (
    status_key INT IDENTITY(1,1) CONSTRAINT PK_Dim_Order_Status PRIMARY KEY,
    status_name NVARCHAR(30) NOT NULL UNIQUE
);

-- 5. Центральная таблица фактов продаж
CREATE TABLE Fact_Sales (
    sales_fact_id BIGINT IDENTITY(1,1) CONSTRAINT PK_Fact_Sales PRIMARY KEY,
    date_key INT NOT NULL CONSTRAINT FK_Fact_Sales_Date REFERENCES Dim_Date(date_key),
    customer_key INT NOT NULL CONSTRAINT FK_Fact_Sales_Customer REFERENCES Dim_Customer_Cohort(customer_key),
    product_key INT NOT NULL CONSTRAINT FK_Fact_Sales_Product REFERENCES Dim_Product(product_key),
    status_key INT NOT NULL CONSTRAINT FK_Fact_Sales_Status REFERENCES Dim_Order_Status(status_key),
    order_natural_id BIGINT NOT NULL,
    quantity_sold INT NOT NULL,
    revenue_amount DECIMAL(14,2) NOT NULL,
    cost_amount DECIMAL(14,2) NOT NULL,
    margin_amount AS (revenue_amount - cost_amount) PERSISTED
);
GO

-- Пример аналитического запроса для когортного анализа LTV и маржи
SELECT
    c.cohort_month AS [Когорта],
    COUNT(DISTINCT f.order_natural_id) AS [Кол_во_заказов],
    SUM(f.revenue_amount) AS [Выручка_LTV],
    SUM(f.margin_amount) AS [Маржа]
FROM Fact_Sales f
JOIN Dim_Customer_Cohort c ON f.customer_key = c.customer_key
GROUP BY c.cohort_month
ORDER BY c.cohort_month;
GO