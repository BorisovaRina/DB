# Практическая работа №7

**Тема:** Работа с инструментарием SQL. Проектирование, модификация и удаление объектов базы данных средствами языка определения данных (DDL)

**Вариант №2:** Онлайн-библиотека (`authors`, `books`, `loans`)

## 1. Создание схемы и базовых таблиц (`CREATE`)

Для изоляции объектов предметной области «Онлайн-библиотека» создана отдельная схема `online_library` и три взаимосвязанные таблицы (`authors`, `books`, `loans`) с первичными и внешними ключами, значениями по умолчанию и проверками целостности.

Полный исполняемый скрипт для MS SQL Server сохранён в файле [`online_library_ddl.sql`](./online_library_ddl.sql).

```sql
-- Создаём отдельную базу данных и схему
IF DB_ID(N'OnlineLibraryPractice7') IS NULL
BEGIN
    CREATE DATABASE OnlineLibraryPractice7;
END;
GO

USE OnlineLibraryPractice7;
GO

IF SCHEMA_ID(N'online_library') IS NULL
BEGIN
    EXEC(N'CREATE SCHEMA online_library');
END;
GO

-- 1. Таблица авторов
CREATE TABLE online_library.authors (
    author_id INT IDENTITY(1,1) CONSTRAINT PK_authors PRIMARY KEY,
    full_name NVARCHAR(120) NOT NULL,
    birth_year SMALLINT NULL CONSTRAINT CHK_authors_birth_year CHECK (birth_year BETWEEN 1000 AND 2026)
);

-- 2. Таблица книг (с временным столбцом legacy_code для отработки DROP COLUMN)
CREATE TABLE online_library.books (
    book_id INT IDENTITY(1,1) CONSTRAINT PK_books PRIMARY KEY,
    title NVARCHAR(200) NOT NULL,
    author_id INT NOT NULL,
    pages INT NOT NULL CONSTRAINT CHK_books_pages CHECK (pages > 0),
    published_year SMALLINT NOT NULL CONSTRAINT CHK_books_pub_year CHECK (published_year >= 1450),
    legacy_code NVARCHAR(30) NULL,
    CONSTRAINT FK_books_authors FOREIGN KEY (author_id)
        REFERENCES online_library.authors(author_id)
        ON DELETE NO ACTION
        ON UPDATE CASCADE
);

-- 3. Таблица выдачи книг читателям
CREATE TABLE online_library.loans (
    loan_id BIGINT IDENTITY(1,1) CONSTRAINT PK_loans PRIMARY KEY,
    book_id INT NOT NULL,
    reader_card_no NVARCHAR(20) NOT NULL,
    loan_date DATE NOT NULL CONSTRAINT DF_loans_loan_date DEFAULT CAST(GETDATE() AS DATE),
    return_date DATE NULL,
    status NVARCHAR(20) NOT NULL CONSTRAINT DF_loans_status DEFAULT N'На руках'
        CONSTRAINT CHK_loans_status CHECK (status IN (N'На руках', N'Возвращена', N'Просрочена')),
    CONSTRAINT FK_loans_books FOREIGN KEY (book_id)
        REFERENCES online_library.books(book_id)
        ON DELETE NO ACTION
        ON UPDATE CASCADE
);
GO
```

## 2. Эволюция структуры таблиц (`ALTER TABLE` и `sp_rename`)

По условию варианта №2 выполнены пять операций модификации структуры созданных таблиц:

1. Добавлен столбец `isbn VARCHAR(17)` с ограничением уникальности `UNIQUE`.
2. Тип данных столбца `pages` изменён с `INT` (4 байта) на более компактный `SMALLINT` (2 байта).
3. Добавлено именованное ограничение целостности `CHECK (return_date IS NULL OR return_date >= loan_date)`.
4. Столбец `full_name` в таблице `authors` переименован в `author_name`.
5. Устаревший столбец `legacy_code` удалён из таблицы `books`.

```sql
-- 1. Добавляем столбец isbn VARCHAR(17) с ограничением UNIQUE
ALTER TABLE online_library.books
    ADD isbn VARCHAR(17) NULL CONSTRAINT UQ_books_isbn UNIQUE;
GO

-- 2. Изменяем тип столбца pages на SMALLINT
-- (В MS SQL Server предварительно снимаем связанное ограничение CHECK, меняем тип и восстанавливаем CHECK)
ALTER TABLE online_library.books
    DROP CONSTRAINT CHK_books_pages;
GO

ALTER TABLE online_library.books
    ALTER COLUMN pages SMALLINT NOT NULL;
GO

ALTER TABLE online_library.books
    ADD CONSTRAINT CHK_books_pages CHECK (pages > 0);
GO

-- 3. Добавляем именованное ограничение целостности даты возврата
ALTER TABLE online_library.loans
    ADD CONSTRAINT CHK_loans_return_after_loan
    CHECK (return_date IS NULL OR return_date >= loan_date);
GO

-- 4. Переименовываем столбец full_name -> author_name
EXEC sys.sp_rename
    @objname = N'online_library.authors.full_name',
    @newname = N'author_name',
    @objtype = N'COLUMN';
GO

-- 5. Удаляем лишний столбец legacy_code
ALTER TABLE online_library.books
    DROP COLUMN legacy_code;
GO
```

## 3. Документирование, очистка и удаление (`EXTENDED PROPERTIES`, `TRUNCATE`, `DROP`)

В MS SQL Server метаданные-комментарии (аналог `COMMENT ON` в PostgreSQL) сохраняются в системном каталоге с помощью хранимой процедуры `sys.sp_addextendedproperty`. Для быстрой очистки журнальной таблицы без записи удаления каждой строки в журнал транзакций применяется `TRUNCATE TABLE`, а для безопасного удаления — `DROP TABLE IF EXISTS`.

```sql
-- 1. Документирование таблицы и столбца в системном каталоге MS SQL Server
EXEC sys.sp_addextendedproperty
    @name = N'MS_Description',
    @value = N'Каталог книг электронной библиотеки',
    @level0type = N'SCHEMA', @level0name = N'online_library',
    @level1type = N'TABLE',  @level1name = N'books';

EXEC sys.sp_addextendedproperty
    @name = N'MS_Description',
    @value = N'Международный стандартный книжный номер (ISBN-13 с дефисами)',
    @level0type = N'SCHEMA', @level0name = N'online_library',
    @level1type = N'TABLE',  @level1name = N'books',
    @level2type = N'COLUMN', @level2name = N'isbn';
GO

-- 2. Создание, заполнение и полная очистка временной таблицы
CREATE TABLE online_library.temp_import_log (
    log_id INT IDENTITY(1,1) CONSTRAINT PK_temp_import_log PRIMARY KEY,
    imported_at DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    message NVARCHAR(250) NOT NULL
);

INSERT INTO online_library.temp_import_log (message)
VALUES
    (N'Импортировано 42 книги из каталога'),
    (N'Проверка ISBN завершена без ошибок'),
    (N'Архив обновлений синхронизирован');

-- Полная очистка таблицы со сбросом счётчика IDENTITY
TRUNCATE TABLE online_library.temp_import_log;

-- 3. Безопасное удаление временной таблицы
DROP TABLE IF EXISTS online_library.temp_import_log;
GO
```

## 4. Ответы на контрольные вопросы

1. **Какие команды относятся к подмножеству DDL (Data Definition Language), и чем они отличаются от команд DML?**
   * К **DDL** относятся команды управления структурой объектов базы данных: `CREATE` (создание), `ALTER` (изменение структуры), `DROP` (удаление объекта), `TRUNCATE` (полная очистка структуры таблицы), `COMMENT` / `sp_addextendedproperty` (документирование), `RENAME`.
   * К **DML** (Data Manipulation Language) относятся команды работы с самими данными внутри таблиц: `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `MERGE`. Главное отличие в том, что DDL меняет метаданные и схему БД, а DML — содержимое строк.

2. **В чём принципиальная разница между командами `DELETE FROM table`, `TRUNCATE TABLE table` и `DROP TABLE table`?**
   * `DELETE FROM table` (DML) — построчно удаляет данные с возможностью фильтрации (`WHERE`), записывает каждую удалённую строку в журнал транзакций, запускает триггеры `DELETE` и **не сбрасывает** счётчик автоинкремента (`IDENTITY` / `SERIAL`).
   * `TRUNCATE TABLE table` (DDL) — мгновенно очищает всю таблицу целиком путём освобождения страниц данных, минимально нагружает журнал транзакций, не вызывает построчные триггеры и **сбрасывает** счётчик `IDENTITY` (или при указании `RESTART IDENTITY` в PostgreSQL).
   * `DROP TABLE table` (DDL) — полностью удаляет из базы данных не только все строки, но и саму структуру таблицы, её индексы, ограничения и права доступа.

3. **Как работает ключевое слово `CASCADE` при выполнении команды `DROP TABLE` или `DROP SCHEMA`, и чем оно опасно в промышленной среде?**
   * `CASCADE` автоматически удаляет все зависимые объекты, которые ссылаются на удаляемую таблицу или схему (внешние ключи в других таблицах, представления `VIEW`, функции). В промышленной среде (production) случайное выполнение `DROP ... CASCADE` опасно тем, что может безвозвратно разрушить смежные модули базы данных и цепочки связей, о существовании которых администратор мог не знать.

4. **Что произойдёт при выполнении `ALTER TABLE ... ADD COLUMN ... NOT NULL` для таблицы, в которой уже есть строки, если не указать `DEFAULT`?**
   * СУБД прервёт выполнение команды с ошибкой (в MS SQL Server — *«ALTER TABLE допускает добавление только таких столбцов, которые могут содержать значения NULL или имеют определение DEFAULT...»*), так как для уже существующих строк в таблице новому столбцу нечего присвоить, а значение `NULL` запрещено ограничением `NOT NULL`.

5. **Где в СУБД хранятся метаданные о созданных таблицах, столбцах и комментариях, и как их посмотреть?**
   * В **MS SQL Server** метаданные хранятся в системных каталогах (`sys.tables`, `sys.columns`, `sys.schemas`, `sys.extended_properties`), стандартизированных представлениях `INFORMATION_SCHEMA.TABLES` / `INFORMATION_SCHEMA.COLUMNS`, а описания просматриваются функцией `fn_listextendedproperty(...)` или в окне «Свойства» объекта в SSMS.
   * В **PostgreSQL** метаданные хранятся в системном каталоге `pg_catalog` (`pg_class`, `pg_attribute`, `pg_description`) и `information_schema`, а в консольном клиенте `psql` просматриваются метакомандами `\dt`, `\d+ имя_таблицы` и `\dd`.