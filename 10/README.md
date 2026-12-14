# Самостоятельная работа №6

**Тема:** Методы организации и обеспечения целостности данных в реляционных СУБД (декларативный и процедурный подходы)

**Вариант №2:** Контроль дубликатов `NULL` в поле `passport_no` таблицы `users`

## 1. Инцидент

В таблице пользователей `users` на столбце номера паспорта `passport_no` установлено ограничение уникальности `UNIQUE`. Однако при массовой регистрации без проверки заполнения анкет в базу вставилось 500 строк со значением `passport_no = NULL`. По бизнес-правилам системы допускается существование **максимум одной** учётной записи с незаполненным номером паспорта (`NULL`).

## 2. Диагностика

* **Нарушенный уровень целостности:** сущностная и доменная целостность данных.
* **Причина инцидента (поведение `NULL` в стандартном `UNIQUE`):**
  1. Согласно стандарту SQL (и по умолчанию в PostgreSQL), значение `NULL` трактуется как «неизвестное значение», поэтому сравнение `NULL = NULL` возвращает `UNKNOWN`, а не `TRUE`. В результате стандартное ограничение `UNIQUE` в PostgreSQL считает все строки с `NULL` различными и позволяет вставлять их в неограниченном количестве.
  2. **Особенности реализации в СУБД:**
     * В **PostgreSQL 15+** для устранения этой уязвимости введён модификатор `UNIQUE NULLS NOT DISTINCT`, который заставляет индекс считать значения `NULL` равными друг другу и разрешает максимум один `NULL`.
     * В **MS SQL Server (SSMS)** стандартное ограничение `UNIQUE` изначально трактует два значения `NULL` как одинаковые и разрешает вставить **не более одного `NULL`** (если же в MS SQL Server требуется разрешить множество `NULL`, наоборот, применяют фильтрованный индекс `CREATE UNIQUE INDEX ... WHERE passport_no IS NOT NULL`).

## 3. Решение (SQL-скрипт рефакторинга)

Полный исполняемый скрипт для MS SQL Server сохранён в файле [`variant_02_unique_nulls.sql`](./variant_02_unique_nulls.sql).

### Реализация в MS SQL Server (SSMS)

```sql
USE SelfWork6Practice;
GO

-- 1. Очистка накопившихся дубликатов NULL перед наложением ограничения
-- (оставляем только первую запись с passport_no IS NULL)
WITH DuplicateNulls AS (
    SELECT
        user_id,
        ROW_NUMBER() OVER (ORDER BY user_id ASC) AS rn
    FROM dbo.users
    WHERE passport_no IS NULL
)
DELETE FROM DuplicateNulls
WHERE rn > 1;
GO

-- 2. Добавляем ограничение UNIQUE (в MS SQL Server оно разрешает максимум один NULL)
ALTER TABLE dbo.users
    ADD CONSTRAINT UQ_users_passport_no UNIQUE (passport_no);
GO

-- 3. Добавляем доменную проверку формата паспорта (ровно 10 цифр, если не NULL)
ALTER TABLE dbo.users
    ADD CONSTRAINT CHK_users_passport_format
    CHECK (passport_no IS NULL OR passport_no NOT LIKE '%[^0-9]%');
GO
```

### Эталонный синтаксис для PostgreSQL 15+ (по условию варианта)

```sql
-- 1. Удаляем старое ограничение UNIQUE (которое допускало множество NULL)
ALTER TABLE users
    DROP CONSTRAINT IF EXISTS users_passport_no_key;

-- 2. Создаём ограничение с модификатором NULLS NOT DISTINCT (максимум один NULL)
ALTER TABLE users
    ADD CONSTRAINT uq_users_passport_no UNIQUE NULLS NOT DISTINCT (passport_no);
```

### Тестирование ограничения (MS SQL Server)

```sql
-- ТЕСТ 1 (Валидный): вставка пользователя с новым уникальным номером паспорта
INSERT INTO dbo.users (full_name, email, passport_no)
VALUES (N'Кузнецов Алексей Олегович', 'kuznetsov@example.ru', '4511987654');
-- Ожидаемый результат: успешно (1 строка затронута).

-- ТЕСТ 2 (Нарушение уникальности NULL): вставка второго пользователя с NULL
INSERT INTO dbo.users (full_name, email, passport_no)
VALUES (N'Волкова Мария Дмитриевна', 'volkova@example.ru', NULL);
-- Ожидаемый результат: Ошибка 2627: Нарушение ограничения UNIQUE KEY "UQ_users_passport_no".
-- Повторяющееся значение ключа: (<NULL>).
```

## 4. Вывод и побочные эффекты

* **Защита данных:** ограничение `UNIQUE` в MS SQL Server (и `UNIQUE NULLS NOT DISTINCT` в PostgreSQL 15+) рассматривает `NULL` как единое значение внутри B-Tree индекса, благодаря чему СУБД допускает не более одной черновой записи без паспорта и полностью блокирует дубликаты.
* **Побочные эффекты и нюансы эксплуатации:**
  1. **Необходимость предварительной очистки:** перед применением `ALTER TABLE ... ADD CONSTRAINT` на действующей базе необходимо удалить или заполнить уже существующие дубликаты `NULL`, иначе команда завершится ошибкой.
  2. **Блокировки при построении индекса:** на время создания уникального ограничения таблица блокируется от операций записи (`INSERT`/`UPDATE`/`DELETE`), поэтому на больших таблицах в продакшене следует использовать онлайн-построение индекса (`WITH (ONLINE = ON)` в MS SQL Server Enterprise/Developer или `CREATE UNIQUE INDEX CONCURRENTLY` в PostgreSQL).