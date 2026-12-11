-- Создаём базу для Самостоятельной работы №3 (Вариант №2)
IF DB_ID(N'SelfWork3Practice') IS NULL
BEGIN
    CREATE DATABASE SelfWork3Practice;
END;
GO

USE SelfWork3Practice;
GO

-- Пересоздаём таблицу orders при повторном запуске
DROP TABLE IF EXISTS dbo.orders;
GO

CREATE TABLE dbo.orders (
    order_id BIGINT IDENTITY(1,1) CONSTRAINT PK_orders PRIMARY KEY,
    customer_id INT NOT NULL,
    status NVARCHAR(20) NOT NULL,
    created_at DATETIME2 NOT NULL,
    total_amount DECIMAL(12,2) NOT NULL
);
GO

-- Проблемный составной индекс (нарушение правила левого префикса при фильтре только по created_at)
CREATE NONCLUSTERED INDEX IX_orders_status_created_at
ON dbo.orders (status, created_at);
GO

-- Тестовые данные
INSERT INTO dbo.orders (customer_id, status, created_at, total_amount)
VALUES
    (1, N'Оплачен', '2025-12-15T10:00:00', 2500.00),
    (2, N'Новый', '2026-01-10T14:30:00', 4900.00),
    (3, N'Доставлен', '2026-03-05T09:15:00', 8200.00);
GO

-- Удаляем неэффективный составной индекс (если не нужен для запросов по status)
DROP INDEX IX_orders_status_created_at ON dbo.orders;
GO

-- Создаём правильный индекс, где ведущий столбец — created_at
CREATE NONCLUSTERED INDEX IX_orders_created_at
ON dbo.orders (created_at)
INCLUDE (status, total_amount);
GO

-- Обновляем статистику таблицы для оптимизатора запросов
UPDATE STATISTICS dbo.orders;
GO

-- Проверка запроса после оптимизации
SELECT order_id, customer_id, status, created_at, total_amount
FROM dbo.orders
WHERE created_at > '2026-01-01';
GO