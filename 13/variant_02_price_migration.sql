IF DB_ID(N'SelfWork7Practice') IS NULL
BEGIN
    CREATE DATABASE SelfWork7Practice;
END;
GO

USE SelfWork7Practice;
GO

DROP TABLE IF EXISTS dbo.products;
GO

-- =========================================================
-- 1. ИСХОДНАЯ ПРОБЛЕМНАЯ СТРУКТУРА (price как VARCHAR(20))
-- =========================================================
CREATE TABLE dbo.products (
    product_id INT IDENTITY(1,1) CONSTRAINT PK_products PRIMARY KEY,
    title NVARCHAR(150) NOT NULL,
    price VARCHAR(20) NOT NULL
);
GO

INSERT INTO dbo.products (title, price)
VALUES
    (N'Мышь беспроводная', '1500.50'),
    (N'Клавиатура механическая', ' 4990.00 '),
    (N'Коврик игровой', '  850.00'),
    (N'Наушники Bluetooth', '3299.99 ');
GO

-- =========================================================
-- 2. ПРЕДВАРИТЕЛЬНАЯ ДИАГНОСТИКА ДАННЫХ ПЕРЕД МИГРАЦИЕЙ
-- =========================================================

SELECT
    product_id,
    title,
    price AS [Исходное_значение]
FROM dbo.products
WHERE TRY_CAST(NULLIF(LTRIM(RTRIM(price)), '') AS DECIMAL(10, 2)) IS NULL;
GO

-- =========================================================
-- 3. БЕЗОПАСНАЯ МИГРАЦИЯ В ТРАНЗАКЦИИ (очистка пробелов + ALTER COLUMN)
-- =========================================================
BEGIN TRANSACTION;

BEGIN TRY
    UPDATE dbo.products
    SET price = LTRIM(RTRIM(price))
    WHERE price <> LTRIM(RTRIM(price));

    ALTER TABLE dbo.products
        ALTER COLUMN price DECIMAL(10, 2) NOT NULL;

    ALTER TABLE dbo.products
        ADD CONSTRAINT CHK_products_price_non_negative CHECK (price >= 0);

    COMMIT TRANSACTION;
    PRINT N'Миграция успешно завершена: тип столбца price изменён на DECIMAL(10, 2).';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;

    PRINT N'Ошибка миграции! Транзакция отменена.';
    THROW;
END CATCH;
GO

-- =========================================================
-- 4. ПРОВЕРКА РЕЗУЛЬТАТА ЧЕРЕЗ СИСТЕМНЫЙ КАТАЛОГ
-- =========================================================
SELECT
    TABLE_SCHEMA AS [Схема],
    TABLE_NAME AS [Таблица],
    COLUMN_NAME AS [Столбец],
    DATA_TYPE AS [Тип_данных],
    NUMERIC_PRECISION AS [Точность],
    NUMERIC_SCALE AS [Масштаб],
    IS_NULLABLE AS [Допускает_NULL]
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = N'products'
  AND COLUMN_NAME = N'price';
GO

-- Проверяем итоговые данные в таблице
SELECT product_id, title, price
FROM dbo.products;
GO


