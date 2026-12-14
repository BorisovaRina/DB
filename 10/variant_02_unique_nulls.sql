IF DB_ID(N'SelfWork6Practice') IS NULL
BEGIN
    CREATE DATABASE SelfWork6Practice;
END;
GO

USE SelfWork6Practice;
GO

DROP TABLE IF EXISTS dbo.users;
GO

-- =========================================================
-- 1. ИСХОДНАЯ МОДЕЛЬ ПРОБЛЕМЫ И ОЧИСТКА ДУБЛИКАТОВ NULL
-- =========================================================
CREATE TABLE dbo.users (
    user_id INT IDENTITY(1,1) CONSTRAINT PK_users PRIMARY KEY,
    full_name NVARCHAR(120) NOT NULL,
    email NVARCHAR(120) NOT NULL,
    passport_no CHAR(10) NULL
);
GO

INSERT INTO dbo.users (full_name, email, passport_no)
VALUES
    (N'Иванов Иван Иванович', 'ivanov@example.ru', '4510123456'),
    (N'Петров Пётр Петрович', 'petrov@example.ru', NULL),
    (N'Сидоров Сидор Сидорович', 'sidorov@example.ru', NULL),
    (N'Смирнова Анна Сергеевна', 'smirnova@example.ru', NULL);
GO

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

-- =========================================================
-- 2. РЕШЕНИЕ: ОГРАНИЧЕНИЕ UNIQUE (В MS SQL РАЗРЕШАЕТ МАКСИМУМ ОДИН NULL)
-- (Аналог UNIQUE NULLS NOT DISTINCT в PostgreSQL 15+)
-- =========================================================
ALTER TABLE dbo.users
ADD CONSTRAINT UQ_users_passport_no UNIQUE (passport_no);
GO

ALTER TABLE dbo.users
ADD CONSTRAINT CHK_users_passport_format
CHECK (passport_no IS NULL OR passport_no NOT LIKE '%[^0-9]%');
GO

-- =========================================================
-- 3. ТЕСТИРОВАНИЕ ОГРАНИЧЕНИЯ
-- =========================================================

-- ТЕСТ 1 (Валидный): вставка пользователя с новым уникальным номером паспорта
INSERT INTO dbo.users (full_name, email, passport_no)
VALUES (N'Кузнецов Алексей Олегович', 'kuznetsov@example.ru', '4511987654');
-- Ожидаемый результат: успешно (1 строка затронута).
GO

-- ТЕСТ 2 (Нарушение уникальности NULL): попытка вставить второго пользователя с passport_no = NULL
INSERT INTO dbo.users (full_name, email, passport_no)
VALUES (N'Волкова Мария Дмитриевна', 'volkova@example.ru', NULL);
-- Ожидаемый результат: Ошибка 2627: Нарушение ограничения UNIQUE KEY "UQ_users_passport_no".
-- Невозможно вставить повторяющийся ключ в объект "dbo.users". Повторяющееся значение ключа: (<NULL>).
GO

-- Проверка итогового содержимого таблицы
SELECT user_id, full_name, email, passport_no
FROM dbo.users;
GO