
# Самостоятельная работа №7

**Вариант №2:** Безопасное изменение типа столбца `price` из `VARCHAR(20)` в `NUMERIC(10,2)` / `DECIMAL(10,2)` с очисткой пробелов

## 1. Проблемная ситуация и причина ошибки

В таблице товаров `products` цена хранится в текстовом столбце `price VARCHAR(20)` (например, `'1500.50'`, `' 4990.00 '`). При попытке напрямую изменить тип столбца в PostgreSQL командой:

```sql
ALTER TABLE products
    ALTER COLUMN price TYPE NUMERIC(10, 2);
```

возникает ошибка приведения типов (*`column "price" cannot be cast automatically to type numeric`*).

### Причина и риски миграции:
1. **Отсутствие неявного приведения:** СУБД не может автоматически преобразовать произвольный текст в число с фиксированной точностью без явного указания правила конвертации (`USING` в PostgreSQL).
2. **«Грязные» данные:** наличие пробелов по краям строки (`' 4990.00 '`), пустых строк (`''`) или нечисловых символов способно прервать миграцию на середине выполнения.
3. **Потеря данных / блокировка:** выполнение `ALTER TABLE` без предварительной диагностики (`TRY_CAST` / регулярных выражений) и транзакции (`BEGIN ... COMMIT`) на рабочей базе может привести к сбою приложения.

## 2. Реализация

Полный исполняемый скрипт сохранён в файле [`variant_02_price_migration.sql`](./variant_02_price_migration.sql).

### Пошаговый алгоритм безопасной миграции в T-SQL:
1. **Диагностика данных (`TRY_CAST`):** выявляем строки, которые невозможно преобразовать в `DECIMAL(10, 2)` даже после удаления пробелов.
2. **Очистка и изменение типа в транзакции (`BEGIN TRANSACTION ... TRY ... CATCH`):**
   * Убираем пробелы через `LTRIM(RTRIM(price))`;
   * Меняем тип столбца через `ALTER TABLE ... ALTER COLUMN price DECIMAL(10, 2) NOT NULL`;
   * Добавляем ограничение целостности `CHECK (price >= 0)`.
3. **Проверка метаданных:** подтверждаем новый тип, точность и масштаб в `INFORMATION_SCHEMA.COLUMNS`.

```sql
-- Предварительная проверка проблемных строк
SELECT product_id, title, price
FROM dbo.products
WHERE TRY_CAST(NULLIF(LTRIM(RTRIM(price)), '') AS DECIMAL(10, 2)) IS NULL;
GO

-- Безопасная миграция в транзакции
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
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
```

## 3. Эталонный синтаксис для PostgreSQL (по условию варианта)

В PostgreSQL задача решается в одну команду с использованием конструкции **`USING`** и функции обрезки пробелов **`BTRIM()`**:

```sql
-- 1. Проверка строк, не подходящих под формат числа
SELECT product_id, price
FROM products
WHERE BTRIM(price) !~ '^[0-9]+(\.[0-9]+)?$';

-- 2. Изменение типа столбца с очисткой пробелов через USING
BEGIN;

ALTER TABLE products
    ALTER COLUMN price TYPE NUMERIC(10, 2)
    USING NULLIF(BTRIM(price), '')::NUMERIC(10, 2);

ALTER TABLE products
    ADD CONSTRAINT chk_products_price_non_negative CHECK (price >= 0);

COMMIT;
```

## 4. Проверка результата через системный каталог

```sql
SELECT
    TABLE_SCHEMA,
    TABLE_NAME,
    COLUMN_NAME,
    DATA_TYPE,
    NUMERIC_PRECISION,
    NUMERIC_SCALE,
    IS_NULLABLE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = N'products'
  AND COLUMN_NAME = N'price';
```
