-- Создаём отдельную базу данных для Практической работы №3
IF DB_ID(N'OnlineStorePractice3') IS NULL
BEGIN
    CREATE DATABASE OnlineStorePractice3;
END;
GO

USE OnlineStorePractice3;
GO

-- Удаляем старые представления, индексы и таблицы при повторном запуске
DROP VIEW IF EXISTS dbo.v_TopProductsMonthly;
DROP VIEW IF EXISTS dbo.v_SafeOrders;
DROP TABLE IF EXISTS dbo.Order_Items;
DROP TABLE IF EXISTS dbo.Orders;
DROP TABLE IF EXISTS dbo.Products;
DROP TABLE IF EXISTS dbo.Customers;
GO

-- 1. Покупатели (с чувствительными полями phone и delivery_address)
CREATE TABLE dbo.Customers (
    customer_id INT IDENTITY(1,1) CONSTRAINT PK_Customers PRIMARY KEY,
    full_name NVARCHAR(120) NOT NULL,
    email NVARCHAR(120) NOT NULL CONSTRAINT UQ_Customers_Email UNIQUE,
    phone NVARCHAR(20) NOT NULL,
    delivery_address NVARCHAR(250) NOT NULL,
    registered_at DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);

-- 2. Товары
CREATE TABLE dbo.Products (
    product_id INT IDENTITY(1,1) CONSTRAINT PK_Products PRIMARY KEY,
    sku NVARCHAR(40) NOT NULL CONSTRAINT UQ_Products_Sku UNIQUE,
    product_name NVARCHAR(150) NOT NULL,
    category_name NVARCHAR(80) NOT NULL,
    unit_price DECIMAL(12,2) NOT NULL CONSTRAINT CHK_Products_Price CHECK (unit_price >= 0)
);

-- 3. Заказы
-- Обрати внимание: PRIMARY KEY делаем NONCLUSTERED, чтобы освободить кластерный индекс
-- для физического упорядочения таблицы по дате заказа (created_at)
CREATE TABLE dbo.Orders (
    order_id BIGINT IDENTITY(1,1) CONSTRAINT PK_Orders PRIMARY KEY NONCLUSTERED,
    customer_id INT NOT NULL,
    created_at DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    status NVARCHAR(25) NOT NULL CONSTRAINT CHK_Orders_Status CHECK (
        status IN (N'Новый', N'Оплачен', N'В доставке', N'Доставлен', N'Отменён')
    ),
    total_amount DECIMAL(14,2) NOT NULL CONSTRAINT CHK_Orders_Total CHECK (total_amount >= 0),
    CONSTRAINT FK_Orders_Customers FOREIGN KEY (customer_id)
        REFERENCES dbo.Customers(customer_id)
);

-- 4. Позиции заказов
CREATE TABLE dbo.Order_Items (
    order_item_id BIGINT IDENTITY(1,1) CONSTRAINT PK_Order_Items PRIMARY KEY,
    order_id BIGINT NOT NULL,
    product_id INT NOT NULL,
    quantity INT NOT NULL CONSTRAINT CHK_OrderItems_Qty CHECK (quantity > 0),
    unit_price DECIMAL(12,2) NOT NULL CONSTRAINT CHK_OrderItems_Price CHECK (unit_price >= 0),
    CONSTRAINT FK_OrderItems_Orders FOREIGN KEY (order_id)
        REFERENCES dbo.Orders(order_id),
    CONSTRAINT FK_OrderItems_Products FOREIGN KEY (product_id)
        REFERENCES dbo.Products(product_id)
);
GO

-- =========================================================
-- КЛАСТЕРИЗАЦИЯ ТАБЛИЦЫ ORDERS ПО ДАТЕ ЗАКАЗА (created_at)
-- =========================================================
CREATE CLUSTERED INDEX CIX_Orders_CreatedAt
ON dbo.Orders (created_at ASC, order_id ASC);
GO

-- =========================================================
-- ПРОЕКТИРОВАНИЕ ИНДЕКСОВ ПОД НАГРУЗКУ
-- =========================================================

-- 1. Составной B-Tree индекс: быстрый поиск истории заказов конкретного клиента по дате
CREATE NONCLUSTERED INDEX IX_Orders_CustomerId_CreatedAt
ON dbo.Orders (customer_id, created_at DESC);

-- 2. Частичный (фильтрованный) индекс: только по оплаченным заказам для расчёта аналитики
CREATE NONCLUSTERED INDEX IX_Orders_PaidOnly
ON dbo.Orders (created_at, total_amount)
WHERE status = N'Оплачен';

-- 3. Покрывающий индекс (INCLUDE) по позициям заказов для ускорения расчёта топа товаров
CREATE NONCLUSTERED INDEX IX_OrderItems_ProductId_Cover
ON dbo.Order_Items (product_id)
INCLUDE (order_id, quantity, unit_price);
GO

-- =========================================================
-- ПРЕДСТАВЛЕНИЯ (VIEW и МАТЕРИАЛИЗОВАННОЕ / ИНДЕКСИРОВАННОЕ VIEW)
-- =========================================================

-- 1. Обычное представление: скрывает телефон и адрес доставки покупателя
CREATE VIEW dbo.v_SafeOrders AS
SELECT
    o.order_id,
    o.customer_id,
    c.full_name AS customer_name,
    o.created_at,
    o.status,
    o.total_amount
FROM dbo.Orders o
JOIN dbo.Customers c ON o.customer_id = c.customer_id;
GO

-- 2. Материализованное (индексированное) представление для аналитики продаж товаров по месяцам
CREATE VIEW dbo.v_TopProductsMonthly
WITH SCHEMABINDING
AS
SELECT
    YEAR(o.created_at) AS order_year,
    MONTH(o.created_at) AS order_month,
    oi.product_id,
    p.product_name,
    SUM(oi.quantity) AS total_qty_sold,
    SUM(CAST(oi.quantity AS DECIMAL(14,2)) * oi.unit_price) AS total_revenue,
    COUNT_BIG(*) AS row_count
FROM dbo.Orders o
JOIN dbo.Order_Items oi ON o.order_id = oi.order_id
JOIN dbo.Products p ON oi.product_id = p.product_id
GROUP BY
    YEAR(o.created_at),
    MONTH(o.created_at),
    oi.product_id,
    p.product_name;
GO

-- Уникальный кластерный индекс материализует представление на диске
CREATE UNIQUE CLUSTERED INDEX CIX_v_TopProductsMonthly
ON dbo.v_TopProductsMonthly (order_year, order_month, product_id);
GO

-- Пример запроса к материализованному представлению (топ-10 товаров за выбранный месяц)
SELECT TOP 10
    order_year AS [Год],
    order_month AS [Месяц],
    product_name AS [Товар],
    total_qty_sold AS [Продано_шт],
    total_revenue AS [Выручка]
FROM dbo.v_TopProductsMonthly
ORDER BY order_year DESC, order_month DESC, total_qty_sold DESC;
GO