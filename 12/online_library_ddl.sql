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

DROP TABLE IF EXISTS online_library.temp_import_log;
DROP TABLE IF EXISTS online_library.loans;
DROP TABLE IF EXISTS online_library.books;
DROP TABLE IF EXISTS online_library.authors;
GO

-- =========================================================
-- 1. СОЗДАНИЕ БАЗОВОЙ СТРУКТУРЫ (CREATE TABLE)
-- =========================================================

-- Таблица авторов
CREATE TABLE online_library.authors (
    author_id INT IDENTITY(1,1) CONSTRAINT PK_authors PRIMARY KEY,
    full_name NVARCHAR(120) NOT NULL,
    birth_year SMALLINT NULL CONSTRAINT CHK_authors_birth_year CHECK (birth_year BETWEEN 1000 AND 2026)
);

-- Таблица книг (пока без isbn и с типом INT для pages, чтобы отработать ALTER TABLE)
CREATE TABLE online_library.books (
    book_id INT IDENTITY(1,1) CONSTRAINT PK_books PRIMARY KEY,
    title NVARCHAR(200) NOT NULL,
    author_id INT NOT NULL,
    pages INT NOT NULL CONSTRAINT CHK_books_pages CHECK (pages > 0),
    published_year SMALLINT NOT NULL CONSTRAINT CHK_books_pub_year CHECK (published_year >= 1450),
    legacy_code NVARCHAR(30) NULL, -- устаревший столбец для последующего удаления
    CONSTRAINT FK_books_authors FOREIGN KEY (author_id)
        REFERENCES online_library.authors(author_id)
        ON DELETE NO ACTION
        ON UPDATE CASCADE
);

-- Таблица выдачи книг читателям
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

-- =========================================================
-- 2. ЭВОЛЮЦИЯ СТРУКТУРЫ (ALTER TABLE и sp_rename)
-- =========================================================

ALTER TABLE online_library.books
    ADD isbn VARCHAR(17) NULL CONSTRAINT UQ_books_isbn UNIQUE;
GO

ALTER TABLE online_library.books
    DROP CONSTRAINT CHK_books_pages;
GO

ALTER TABLE online_library.books
    ALTER COLUMN pages SMALLINT NOT NULL;
GO

ALTER TABLE online_library.books
    ADD CONSTRAINT CHK_books_pages CHECK (pages > 0);
GO

ALTER TABLE online_library.loans
    ADD CONSTRAINT CHK_loans_return_after_loan
    CHECK (return_date IS NULL OR return_date >= loan_date);
GO

EXEC sys.sp_rename
    @objname = N'online_library.authors.full_name',
    @newname = N'author_name',
    @objtype = N'COLUMN';
GO

ALTER TABLE online_library.books
    DROP COLUMN legacy_code;
GO

-- =========================================================
-- 3. ДОКУМЕНТИРОВАНИЕ, ОЧИСТКА И УДАЛЕНИЕ (EXTENDED PROPERTIES, TRUNCATE, DROP)
-- =========================================================

-- Аналог COMMENT ON TABLE и COMMENT ON COLUMN в MS SQL Server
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

SELECT
    objname AS [Объект],
    name AS [Свойство],
    value AS [Описание]
FROM fn_listextendedproperty(N'MS_Description', N'SCHEMA', N'online_library', N'TABLE', N'books', DEFAULT, DEFAULT);
GO

-- Создание и тестирование временной таблицы импорта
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

SELECT * FROM online_library.temp_import_log;

-- Быстрая полная очистка временной таблицы со сбросом счётчика IDENTITY
TRUNCATE TABLE online_library.temp_import_log;

SELECT COUNT(*) AS [Строк_после_TRUNCATE] FROM online_library.temp_import_log;

-- Безопасное удаление временной таблицы
DROP TABLE IF EXISTS online_library.temp_import_log;
GO