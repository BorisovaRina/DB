# Практическая работа №5

**Тема:** Методы описания схем баз данных в современных СУБД. Структуры данных СУБД

**Вариант №2:** Интернет-магазин электроники

---

## 1. Описание схемы в нотации DBML (Database Markup Language)

Нотация DBML позволяет декларативно описать сущности, пользовательские типы, связи и комментарии для генерации ER-диаграмм (например, в `dbdiagram.io`) и версионирования архитектуры в Git.

```dbml
Project electronics_store {
  database_type: 'MS SQL Server / PostgreSQL'
  Note: 'Схема базы данных интернет-магазина электроники'
}

Enum delivery_status {
  created [note: 'Создан']
  assembling [note: 'Собирается']
  shipped [note: 'Передан в доставку']
  in_transit [note: 'В пути']
  delivered [note: 'Доставлен']
  canceled [note: 'Отменён']
}

Table categories {
  category_id integer [pk, increment]
  category_name varchar(80) [unique, not null]
}

Table products {
  product_id integer [pk, increment]
  category_id integer [not null, ref: > categories.category_id]
  sku varchar(40) [unique, not null]
  product_name varchar(150) [not null]
  price decimal(12,2) [not null, note: 'Домен PositivePrice (> 0)']
  specs_json json [not null, note: 'Технические характеристики (CPU, RAM, экран)']
  photo_urls_json json [not null, note: 'Массив URL фотографий товара']
  created_at datetime2 [default: `now()`]
}

Table orders {
  order_id bigint [pk, note: 'Генерируется через SEQUENCE seq_order_number']
  customer_email varchar(120) [not null]
  delivery_status delivery_status [not null, default: 'created']
  created_at datetime2 [default: `now()`]
}

Table order_items {
  order_id bigint [pk, ref: > orders.order_id]
  product_id integer [pk, ref: > products.product_id]
  quantity integer [not null]
  unit_price decimal(12,2) [not null]
  line_total decimal(14,2) [note: 'Вычисляемый (GENERATED / PERSISTED) столбец']
}
```

---

## 2. Реализация схемы и структур данных на SQL DDL (MS SQL Server / SSMS)

Полный исполняемый скрипт сохранён в файле [`electronics_store_schema.sql`](./electronics_store_schema.sql).

### Используемые структуры данных СУБД:
1. **Изолированное пространство имён (схема):** `CREATE SCHEMA electronics` отделяет таблицы интернет-магазина от системных и прочих объектов в `dbo`.
2. **Пользовательские типы (`CREATE TYPE`) и домены:**
   * `electronics.PositivePrice` (`DECIMAL(12,2) NOT NULL`) в сочетании с `CHECK (price > 0)` реализует домен положительной цены;
   * `electronics.DeliveryStatus` (`NVARCHAR(25) NOT NULL`) с ограничением `CHECK (delivery_status IN (...))` реализует перечисление статусов доставки.
3. **Последовательность (`CREATE SEQUENCE`):** `electronics.seq_order_number` генерирует сквозную нумерацию заказов начиная с `10000`.
4. **Полуструктурированные данные (`JSON`) и массивы:** столбцы `specs_json` (характеристики товара) и `photo_urls_json` (массив ссылок на изображения) защищены проверкой валидности JSON на уровне СУБД (`CHECK (ISJSON(...) = 1)`).
5. **Сгенерированный столбец:** `line_total AS (CAST(quantity AS DECIMAL(14,2)) * unit_price) PERSISTED` автоматически рассчитывает и хранит сумму по позиции заказа.

```sql
-- Создаём отдельную базу данных для Практической работы №5
IF DB_ID(N'ElectronicsStorePractice5') IS NULL
BEGIN
    CREATE DATABASE ElectronicsStorePractice5;
END;
GO

USE ElectronicsStorePractice5;
GO

-- 1. Создаём изолированное пространство имён (схему) electronics
IF SCHEMA_ID(N'electronics') IS NULL
BEGIN
    EXEC(N'CREATE SCHEMA electronics');
END;
GO

-- Очистка объектов при повторном запуске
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

-- 2. Пользовательские типы данных (аналоги DOMAIN и ENUM)
CREATE TYPE electronics.PositivePrice FROM DECIMAL(12,2) NOT NULL;
GO

CREATE TYPE electronics.DeliveryStatus FROM NVARCHAR(25) NOT NULL;
GO

-- 3. Явная последовательность для номеров заказов
CREATE SEQUENCE electronics.seq_order_number
    AS BIGINT
    START WITH 10000
    INCREMENT BY 1;
GO

-- 4. Таблица категорий
CREATE TABLE electronics.Categories (
    category_id INT IDENTITY(1,1) CONSTRAINT PK_Categories PRIMARY KEY,
    category_name NVARCHAR(80) NOT NULL CONSTRAINT UQ_Categories_Name UNIQUE
);

-- 5. Таблица товаров (с JSON-характеристиками и списком URL фото)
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

-- 6. Таблица заказов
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

-- 7. Таблица позиций заказа со сгенерированным столбцом line_total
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
```

---

## 3. Сравнительный анализ методов описания схем БД

| Метод описания | Преимущества | Недостатки | Применение в проекте интернет-магазина |
| :--- | :--- | :--- | :--- |
| **SQL DDL** (`CREATE SCHEMA`, `CREATE TABLE`, `CHECK`) | Полный контроль над типами данных СУБД, ограничениями целостности (`ISJSON`, `CHECK`), последовательностями и правами доступа; исполняется напрямую сервером БД | Громоздкий код при чтении всей архитектуры целиком; привязан к синтаксису конкретной СУБД (T-SQL / PL/pgSQL) | Физическое развёртывание БД в MS SQL Server, настройка правил валидации JSON и ограничений цен |
| **DBML** (Database Markup Language) | Лаконичный, понятный человеку синтаксис; быстрая автоматическая генерация ER-диаграмм; удобно хранить и ревьюить в Git | Не описывает низкоуровневую физику СУБД (индексы с `INCLUDE`, триггеры, ролевую модель безопасности) | Проектирование модели данных, согласование структуры каталога и заказов между аналитиком и разработчиками |
| **ORM-миграции** (Entity Framework Core, Prisma, Alembic) | Тесная интеграция с кодом бэкенда; версионирование изменений схемы (миграции вверх/вниз) при релизах | Ограниченная поддержка специфических конструкций СУБД (пользовательские типы, сложные `CHECK`, `PERSISTED`-столбцы часто требуют вставки «сырого» SQL) | Эволюционное обновление таблиц приложения при добавлении новых функций в сервис |

---

## 4. Ответы на контрольные вопросы

1. **Зачем в современных СУБД используют схемы (пространства имён, `CREATE SCHEMA`)?**
   Схемы позволяют логически группировать объекты базы данных (таблицы, представления, типы, последовательности) по модулям или сервисам, избегать конфликтов имён таблиц и гибко настраивать права доступа сразу на уровне всей схемы (например, выдать сервису каталога доступ только к схеме `electronics`).

2. **В чём преимущество использования пользовательских доменов/типов и перечислений перед обычными строками и числами?**
   Они централизуют правила валидации (например, положительность цены или фиксированный список статусов доставки), повышают читаемость DDL-кода и защищают базу от попадания некорректных значений независимо от того, какое приложение записывает данные.

3. **Когда в реляционной БД оправдано хранение полуструктурированных данных (JSON / JSONB) вместо создания отдельных таблиц?**
   Когда у сущностей есть множество разнородных и редко повторяющихся атрибутов — например, технические характеристики у смартфонов, холодильников и ноутбуков в интернет-магазине электроники. Хранение характеристик в JSON избавляет от необходимости создавать сотни пустых столбцов или сложную EAV-модель (Entity-Attribute-Value), сохраняя при этом возможность проверять структуру (`ISJSON`) и извлекать значения (`JSON_VALUE`).

4. **Чем `SEQUENCE` отличается от `IDENTITY` (автоинкремента)?**
   `IDENTITY` жёстко привязан к конкретному столбцу одной таблицы, а `SEQUENCE` (последовательность) — это самостоятельный объект схемы, который может генерировать сквозные номера сразу для нескольких таблиц, позволять заранее получить следующее значение до вставки строки (`NEXT VALUE FOR`) и гибко настраивать шаг и цикл нумерации.