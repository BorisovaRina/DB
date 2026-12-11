-- Создаём отдельную базу данных для Практической работы №5 (Вариант №2)
IF DB_ID(N'ElectronicsStorePractice5') IS NULL
BEGIN
    CREATE DATABASE ElectronicsStorePractice5;
END;
GO

USE ElectronicsStorePractice5;
GO

-- Создаём изолированное пространство имён (схему) electronics
IF SCHEMA_ID(N'electronics') IS NULL
BEGIN
    EXEC(N'CREATE SCHEMA electronics');
END;
GO

-- Удаляем старые объекты при повторном запуске
DROP TABLE IF EXISTS electronics.OrderItems;
DROP TABLE IF EXISTS electronics.Orders;
DROP TABLE IF EXISTS electronics.Products;
DROP TABLE IF EXISTS electronics.Categories;
DROP SEQUENCE IF EXISTS electronics.seq_order_number;
IF TYPE_ID(N'electronics.PositivePrice') IS NOT NULL
    DROP TYPE electronics.PositivePrice;
IF TYPE_ID(N'electronics.DeliveryStatus') IS NOT NULL
    DROP TYPE electronics.DeliveryStatus;
GO

-- 1. Пользовательский тип (аналог DOMAIN) для положительной цены
CREATE TYPE electronics.PositivePrice FROM DECIMAL(12,2) NOT NULL;
GO

-- 2. Пользовательский тип для статуса доставки
CREATE TYPE electronics.DeliveryStatus FROM NVARCHAR(25) NOT NULL;
GO

-- 3. Явная последовательность для нумерации заказов
CREATE SEQUENCE electronics.seq_order_number
    AS BIGINT
    START WITH 10000
    INCREMENT BY 1;
GO

-- 4. Таблица категорий электроники
CREATE TABLE electronics.Categories (
    category_id INT IDENTITY(1,1) CONSTRAINT PK_Categories PRIMARY KEY,
    category_name NVARCHAR(80) NOT NULL CONSTRAINT UQ_Categories_Name UNIQUE
);

-- 5. Таблица товаров (с JSON-характеристиками и массивом URL фото в JSON)
CREATE TABLE electronics.Products (
    product_id INT IDENTITY(1,1) CONSTRAINT PK_Products PRIMARY KEY,
    category_id INT NOT NULL,
    sku NVARCHAR(40) NOT NULL CONSTRAINT UQ_Products_Sku UNIQUE,
    product_name NVARCHAR(150) NOT NULL,
    price electronics.PositivePrice CONSTRAINT CHK_Products_PositivePrice CHECK (price > 0),
    specs_json NVARCHAR(MAX) NOT NULL
        CONSTRAINT CHK_Products_SpecsJson CHECK (ISJSON(specs_json) = 1),
    photo_urls_json NVARCHAR(MAX) NOT NULL DEFAULT N'[]'
        CONSTRAINT CHK_Products_PhotosJson CHECK (ISJSON(photo_urls_json) = 1),
    created_at DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT FK_Products_Categories FOREIGN KEY (category_id)
        REFERENCES electronics.Categories(category_id)
);

-- 6. Таблица заказов (нумерация через SEQUENCE и статус доставки с CHECK)
CREATE TABLE electronics.Orders (
    order_id BIGINT NOT NULL
        CONSTRAINT PK_Orders PRIMARY KEY
        DEFAULT (NEXT VALUE FOR electronics.seq_order_number),
    customer_email NVARCHAR(120) NOT NULL,
    delivery_status electronics.DeliveryStatus
        CONSTRAINT DF_Orders_DeliveryStatus DEFAULT N'Создан'
        CONSTRAINT CHK_Orders_DeliveryStatus CHECK (
            delivery_status IN (N'Создан', N'Собирается', N'Передан в доставку', N'В пути', N'Доставлен', N'Отменён')
        ),
    created_at DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);

-- 7. Позиции заказа (с вычисляемым/сгенерированным столбцом line_total)
CREATE TABLE electronics.OrderItems (
    order_id BIGINT NOT NULL,
    product_id INT NOT NULL,
    quantity INT NOT NULL CONSTRAINT CHK_OrderItems_Qty CHECK (quantity > 0),
    unit_price electronics.PositivePrice CONSTRAINT CHK_OrderItems_Price CHECK (unit_price > 0),
    line_total AS (CAST(quantity AS DECIMAL(14,2)) * unit_price) PERSISTED,
    CONSTRAINT PK_OrderItems PRIMARY KEY (order_id, product_id),
    CONSTRAINT FK_OrderItems_Orders FOREIGN KEY (order_id)
        REFERENCES electronics.Orders(order_id) ON DELETE CASCADE,
    CONSTRAINT FK_OrderItems_Products FOREIGN KEY (product_id)
        REFERENCES electronics.Products(product_id)
);
GO

-- Пример вставки тестовых данных с JSON-характеристиками и массивом фото
INSERT INTO electronics.Categories (category_name)
VALUES (N'Смартфоны'), (N'Ноутбуки');

INSERT INTO electronics.Products (category_id, sku, product_name, price, specs_json, photo_urls_json)
VALUES (
    1,
    N'SM-X200-BLK',
    N'Смартфон Galaxy X200 256GB',
    64990.00,
    N'{"cpu": "Octa-Core 3.2GHz", "ram_gb": 12, "storage_gb": 256, "battery_mah": 5000}',
    N'["https://cdn.example.com/x200-front.jpg", "https://cdn.example.com/x200-back.jpg"]'
);
GO

-- Проверка выборки данных из JSON-поля
SELECT
    product_id,
    sku,
    product_name,
    price,
    JSON_VALUE(specs_json, '$.ram_gb') AS [ОЗУ_ГБ],
    JSON_VALUE(specs_json, '$.storage_gb') AS [Память_ГБ],
    photo_urls_json AS [Список_фото]
FROM electronics.Products;
GO