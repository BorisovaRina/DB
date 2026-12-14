-- Создаём базу для проверки СР №5 в SSMS
IF DB_ID(N'SelfWork5Practice') IS NULL
BEGIN
    CREATE DATABASE SelfWork5Practice;
END;
GO

USE SelfWork5Practice;
GO

-- Пересоздаём таблицу при повторном запуске
DROP TABLE IF EXISTS dbo.products;
GO

CREATE TABLE dbo.products (
    product_id INT IDENTITY(1,1) CONSTRAINT PK_products PRIMARY KEY,
    sku NVARCHAR(40) NOT NULL CONSTRAINT UQ_products_sku UNIQUE,
    product_name NVARCHAR(150) NOT NULL,
    price DECIMAL(12,2) NOT NULL CONSTRAINT CHK_products_price CHECK (price >= 0),
    attributes NVARCHAR(MAX) NOT NULL
        CONSTRAINT CHK_products_attributes_json CHECK (ISJSON(attributes) = 1),
    -- Вычисляемый столбец из JSON для возможности индексирования в MS SQL Server
    ram_gb AS CAST(JSON_VALUE(attributes, '$.ram_gb') AS INT) PERSISTED
);
GO

-- Индекс по извлечённому JSON-атрибуту (аналог ускорения поиска в MS SQL)
CREATE NONCLUSTERED INDEX IX_products_ram_gb
ON dbo.products (ram_gb)
INCLUDE (sku, product_name, price);
GO

-- Тестовые записи
INSERT INTO dbo.products (sku, product_name, price, attributes)
VALUES
    (N'SM-001', N'Смартфон Galaxy X', 59990.00, N'{"brand": "Samsung", "ram_gb": 8, "color": "black"}'),
    (N'NB-002', N'Ноутбук ProBook 15', 84990.00, N'{"brand": "HP", "ram_gb": 16, "ssd_gb": 512}'),
    (N'MN-003', N'Монитор UltraWide 34', 42500.00, N'{"brand": "LG", "diagonal_inch": 34, "refresh_hz": 144}');
GO

-- Поиск товаров с 16 ГБ ОЗУ с использованием индекса
SELECT product_id, sku, product_name, price, attributes
FROM dbo.products
WHERE ram_gb = 16;
GO 