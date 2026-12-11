-- Создаём базу данных, только если её ещё нет
IF DB_ID(N'TechStorePractice') IS NULL
BEGIN
    CREATE DATABASE TechStorePractice;
END;
GO

USE TechStorePractice;
GO

-- Удаляем таблицы OLTP в правильном порядке (сначала зависимые, затем основные), если они уже есть
DROP TABLE IF EXISTS OrderItems;
DROP TABLE IF EXISTS Orders;
DROP TABLE IF EXISTS CartItems;
DROP TABLE IF EXISTS Products;
DROP TABLE IF EXISTS Categories;
DROP TABLE IF EXISTS Customers;
GO

-- 1. Покупатели
CREATE TABLE Customers (
    customer_id INT IDENTITY(1,1) CONSTRAINT PK_Customers PRIMARY KEY,
    full_name NVARCHAR(120) NOT NULL,
    email NVARCHAR(120) NOT NULL CONSTRAINT UQ_Customers_Email UNIQUE,
    phone NVARCHAR(20) NOT NULL,
    registered_at DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);

-- 2. Категории товаров
CREATE TABLE Categories (
    category_id INT IDENTITY(1,1) CONSTRAINT PK_Categories PRIMARY KEY,
    category_name NVARCHAR(80) NOT NULL CONSTRAINT UQ_Categories_Name UNIQUE
);

-- 3. Товары и складские остатки
CREATE TABLE Products (
    product_id INT IDENTITY(1,1) CONSTRAINT PK_Products PRIMARY KEY,
    category_id INT NOT NULL CONSTRAINT FK_Products_Categories REFERENCES Categories(category_id),
    sku NVARCHAR(40) NOT NULL CONSTRAINT UQ_Products_Sku UNIQUE,
    product_name NVARCHAR(150) NOT NULL,
    cost_price DECIMAL(12,2) NOT NULL CONSTRAINT CHK_Products_Cost CHECK (cost_price >= 0),
    unit_price DECIMAL(12,2) NOT NULL CONSTRAINT CHK_Products_Price CHECK (unit_price >= 0),
    stock_qty INT NOT NULL CONSTRAINT CHK_Products_Stock CHECK (stock_qty >= 0)
);

-- 4. Корзина покупателя
CREATE TABLE CartItems (
    cart_item_id BIGINT IDENTITY(1,1) CONSTRAINT PK_CartItems PRIMARY KEY,
    customer_id INT NOT NULL CONSTRAINT FK_CartItems_Customers REFERENCES Customers(customer_id),
    product_id INT NOT NULL CONSTRAINT FK_CartItems_Products REFERENCES Products(product_id),
    quantity INT NOT NULL CONSTRAINT CHK_CartItems_Qty CHECK (quantity > 0),
    added_at DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_CartItems_CustomerProduct UNIQUE (customer_id, product_id)
);

-- 5. Заказы
CREATE TABLE Orders (
    order_id BIGINT IDENTITY(1,1) CONSTRAINT PK_Orders PRIMARY KEY,
    customer_id INT NOT NULL CONSTRAINT FK_Orders_Customers REFERENCES Customers(customer_id),
    order_datetime DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    status NVARCHAR(30) NOT NULL CONSTRAINT CHK_Orders_Status CHECK (
        status IN (N'Создан', N'Оплачен', N'Отправлен', N'Доставлен', N'Отменён')
    )
);

-- 6. Позиции заказа (сохраняем цену продажи и себестоимость на момент покупки)
CREATE TABLE OrderItems (
    order_item_id BIGINT IDENTITY(1,1) CONSTRAINT PK_OrderItems PRIMARY KEY,
    order_id BIGINT NOT NULL CONSTRAINT FK_OrderItems_Orders REFERENCES Orders(order_id),
    product_id INT NOT NULL CONSTRAINT FK_OrderItems_Products REFERENCES Products(product_id),
    quantity INT NOT NULL CONSTRAINT CHK_OrderItems_Qty CHECK (quantity > 0),
    sold_unit_price DECIMAL(12,2) NOT NULL CONSTRAINT CHK_OrderItems_SoldPrice CHECK (sold_unit_price >= 0),
    cost_unit_price DECIMAL(12,2) NOT NULL CONSTRAINT CHK_OrderItems_CostPrice CHECK (cost_unit_price >= 0)
);
GO