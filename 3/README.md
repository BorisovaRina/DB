# Практическая работа №3

**Тема:** Структуры данных СУБД, общий подход к организации представлений, таблиц, индексов и кластеров

**Вариант №2:** Интернет-магазин (`Orders` и `Order_Items`)

---

## 1. Проектирование базовых таблиц (MS SQL Server / SSMS)

В рамках варианта №2 спроектированы три взаимосвязанные таблицы с оптимальными типами данных:
* **`Products`** — справочник товаров (`INT`, `NVARCHAR`, `DECIMAL(10,2)`).
* **`Orders`** — таблица заказов с персональными данными покупателя (телефон, адрес доставки), статусом и датой оформления (`created_at`).
* **`Order_Items`** — позиции заказов со ссылкой на заказ и товар, количеством и зафиксированной ценой.

*Примечание для MS SQL Server:* поскольку по заданию кластерный индекс (`CLUSTERED INDEX`) таблицы `Orders` строится по дате создания заказа `created_at` для ускорения диапазонных выборок, первичный ключ `order_id` создаётся как некластерный (`PRIMARY KEY NONCLUSTERED`).

```sql
-- Создаём отдельную базу данных для Практической работы №3
IF DB_ID(N'OnlineStorePractice3') IS NULL
BEGIN
    CREATE DATABASE OnlineStorePractice3;
END;
GO

USE OnlineStorePractice3;
GO

-- Удаляем представления и таблицы при повторном запуске скрипта
DROP VIEW IF EXISTS dbo.v_MonthlyProductSales_Mat;
DROP VIEW IF EXISTS dbo.v_SafeOrders;
DROP TABLE IF EXISTS dbo.Order_Items;
DROP TABLE IF EXISTS dbo.Orders;
DROP TABLE IF EXISTS dbo.Products;
GO

-- 1. Справочник товаров
CREATE TABLE dbo.Products (
    product_id INT IDENTITY(1,1) CONSTRAINT PK_Products PRIMARY KEY,
    sku NVARCHAR(40) NOT NULL CONSTRAINT UQ_Products_Sku UNIQUE,
    product_name NVARCHAR(150) NOT NULL,
    category_name NVARCHAR(80) NOT NULL,
    current_price DECIMAL(10,2) NOT NULL CONSTRAINT CHK_Products_Price CHECK (current_price >= 0)
);

-- 2. Таблица заказов (PK делаем NONCLUSTERED, так как CLUSTERED будет по created_at)
CREATE TABLE dbo.Orders (
    order_id BIGINT IDENTITY(1,1) CONSTRAINT PK_Orders PRIMARY KEY NONCLUSTERED,
    customer_id INT NOT NULL,
    customer_phone NVARCHAR(20) NOT NULL,     -- чувствительные ПДн
    delivery_address NVARCHAR(250) NOT NULL,  -- чувствительные ПДн
    status NVARCHAR(25) NOT NULL
        CONSTRAINT CHK_Orders_Status CHECK (status IN (N'Новый', N'Оплачен', N'Отправлен', N'Доставлен', N'Отменён')),
    created_at DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);

-- 3. Позиции заказов
CREATE TABLE dbo.Order_Items (
    order_item_id BIGINT IDENTITY(1,1) CONSTRAINT PK_Order_Items PRIMARY KEY,
    order_id BIGINT NOT NULL CONSTRAINT FK_OrderItems_Orders REFERENCES dbo.Orders(order_id) ON DELETE CASCADE,
    product_id INT NOT NULL CONSTRAINT FK_OrderItems_Products REFERENCES dbo.Products(product_id),
    quantity SMALLINT NOT NULL CONSTRAINT CHK_OrderItems_Qty CHECK (quantity > 0),
    unit_price DECIMAL(10,2) NOT NULL CONSTRAINT CHK_OrderItems_Price CHECK (unit_price >= 0)
);
GO
```

---

## 2. Кластеризация данных (`CLUSTERED INDEX`)

Большинство отчётов и выгрузок в интернет-магазине обращаются к заказам за определённый период времени (например, за текущий день, неделю или месяц). Если строки таблицы лежат на диске в случайном порядке, при выборке за период СУБД вынуждена выполнять множество случайных чтений страниц (**Random I/O**).

**Решение:** создание кластерного индекса по дате создания заказа `created_at`.

```sql
-- Физически упорядочиваем строки таблицы Orders на диске по дате создания заказа
CREATE CLUSTERED INDEX CIX_Orders_CreatedAt
    ON dbo.Orders (created_at ASC, order_id ASC);
GO
```

**Эффект для дискового ввода-вывода (I/O):**
* Строки заказов, оформленных в близкое время, физически располагаются в соседних страницах данных (по 8 КБ) на диске.
* Запросы с диапазоном дат (`WHERE created_at BETWEEN ...`) читают страницы последовательно (**Sequential I/O**), что кратно снижает нагрузку на диск и ускоряет сканирование.

---

## 3. Организация представлений (Views и Materialized Views)

### 3.1. Обычное представление (защита персональных данных)

Скрывает телефон покупателя (`customer_phone`) и адрес доставки (`delivery_address`) от аналитиков и контент-менеджеров, оставляя только обезличенные данные о заказах.

```sql
CREATE OR ALTER VIEW dbo.v_SafeOrders AS
SELECT
    o.order_id,
    o.customer_id,
    o.status,
    o.created_at,
    oi.product_id,
    p.product_name,
    p.category_name,
    oi.quantity,
    oi.unit_price,
    (oi.quantity * oi.unit_price) AS line_total
FROM dbo.Orders o
JOIN dbo.Order_Items oi ON o.order_id = oi.order_id
JOIN dbo.Products p ON oi.product_id = p.product_id;
GO
```

### 3.2. Материализованное представление (индексированное представление в MS SQL Server)

В MS SQL Server аналогом `MATERIALIZED VIEW` выступает представление с привязкой к схеме (`WITH SCHEMABINDING`), на которое создан уникальный кластерный индекс (`UNIQUE CLUSTERED INDEX`). Оно физически сохраняет агрегированные показатели продаж товаров по годам и месяцам на диске.

```sql
CREATE OR ALTER VIEW dbo.v_MonthlyProductSales_Mat
WITH SCHEMABINDING
AS
SELECT
    YEAR(o.created_at) AS sales_year,
    MONTH(o.created_at) AS sales_month,
    oi.product_id,
    p.product_name,
    SUM(CAST(oi.quantity AS BIGINT)) AS total_qty_sold,
    SUM(CAST(oi.quantity AS DECIMAL(18,2)) * oi.unit_price) AS total_revenue,
    COUNT_BIG(*) AS rows_count
FROM dbo.Orders o
JOIN dbo.Order_Items oi ON o.order_id = oi.order_id
JOIN dbo.Products p ON oi.product_id = p.product_id
WHERE o.status IN (N'Оплачен', N'Отправлен', N'Доставлен')
GROUP BY
    YEAR(o.created_at),
    MONTH(o.created_at),
    oi.product_id,
    p.product_name;
GO

-- Материализуем представление на диске через уникальный кластерный индекс
CREATE UNIQUE CLUSTERED INDEX CIX_v_MonthlyProductSales_Mat
    ON dbo.v_MonthlyProductSales_Mat (sales_year, sales_month, product_id);
GO

-- Запрос для получения Топ-10 товаров месяца из материализованного представления (с хинтом NOEXPAND)
SELECT TOP (10)
    sales_year,
    sales_month,
    product_id,
    product_name,
    total_qty_sold,
    total_revenue
FROM dbo.v_MonthlyProductSales_Mat WITH (NOEXPAND)
WHERE sales_year = 2026 AND sales_month = 12
ORDER BY total_revenue DESC;
GO
```

**Стратегия обновления:** в MS SQL Server индексированное представление поддерживается в актуальном состоянии **инкрементально и автоматически** при выполнении `INSERT`, `UPDATE` и `DELETE` в базовых таблицах `Orders` и `Order_Items` (ручной запуск `REFRESH` не требуется).

---

## 4. Проектирование индексов под нагрузку

```sql
-- 1. Составной индекс (Composite) для личного кабинета клиента: история заказов с сортировкой по дате
CREATE NONCLUSTERED INDEX IX_Orders_CustomerId_CreatedAt
    ON dbo.Orders (customer_id ASC, created_at DESC);

-- 2. Частичный / фильтруемый индекс (Filtered Index) только для активных оплаченных заказов в обработке
CREATE NONCLUSTERED INDEX IX_Orders_PaidOnly
    ON dbo.Orders (created_at ASC)
    INCLUDE (customer_id, delivery_address)
    WHERE status = N'Оплачен';

-- 3. Покрывающий индекс (Covering Index с INCLUDE) для быстрого подсчёта выручки по позициям без обращения к таблице
CREATE NONCLUSTERED INDEX IX_OrderItems_OrderId_Cover
    ON dbo.Order_Items (order_id ASC)
    INCLUDE (product_id, quantity, unit_price);
GO
```

### Обоснование выбора индексов

| Индекс | Тип | Какие запросы ускоряет и почему эффективен |
| :--- | :--- | :--- |
| `IX_Orders_CustomerId_CreatedAt` | Составной (`Composite`) | Запросы вида `WHERE customer_id = @id ORDER BY created_at DESC` (история заказов покупателя в личном кабинете) выполняются без дополнительной сортировки (`Sort`) в памяти. |
| `IX_Orders_PaidOnly` | Частичный (`Filtered` с `WHERE`) | Включает только заказы в статусе `Оплачен` (требующие сборки и доставки). Занимает в разы меньше места на диске, так как архивные доставленные и отменённые заказы в индекс не попадают. |
| `IX_OrderItems_OrderId_Cover` | Покрывающий (`INCLUDE`) | Содержит все поля для расчёта суммы заказа (`product_id`, `quantity`, `unit_price`) прямо на уровне листьев B-Tree индекса (`Index Seek` без дорогого `Key Lookup` в основную таблицу). |

---

## 5. Ответы на контрольные вопросы

1. **В чём разница между обычным и материализованным представлением?**
   Обычное представление (`VIEW`) — это сохранённый SQL-запрос, который не хранит данные на диске и каждый раз при обращении заново читает базовые таблицы. Материализованное представление (в MS SQL Server — индексированное представление) физически сохраняет результат расчёта на диске в виде B-Tree структуры, благодаря чему тяжёлые отчёты читаются мгновенно, но ценой дополнительного места на диске и затрат на обновление при изменении исходных данных.
2. **Почему на одной таблице может быть только один кластерный индекс?**
   Кластерный индекс определяет **физический порядок хранения** самих строк таблицы на диске. Так как физически строки нельзя одновременно отсортировать и по дате, и по номеру клиента без дублирования всей таблицы, кластерный индекс может быть только один.
3. **Когда выгодно использовать частичный (фильтруемый) индекс с условием `WHERE`?**
   Когда запросы регулярно выбирают небольшую долю строк по конкретному условию (например, только неоплаченные заказы, активные тикеты или ошибочные транзакции). Такой индекс имеет минимальный размер, быстрее сканируется и реже требует обновления.
4. **Как покрывающий индекс (`INCLUDE`) снижает нагрузку на диск?**
   Некластерные столбцы, добавленные в `INCLUDE`, хранятся на листовом уровне индекса. Если запросу нужны только поля из ключа индекса и секции `INCLUDE`, СУБД получает весь ответ из самого индекса и не делает лишних переходов к страницам основной таблицы (`Key Lookup`).