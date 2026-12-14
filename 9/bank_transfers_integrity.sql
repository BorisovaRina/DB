IF DB_ID(N'BankTransfersPractice6') IS NULL
BEGIN
    CREATE DATABASE BankTransfersPractice6;
END;
GO

USE BankTransfersPractice6;
GO

DROP TRIGGER IF EXISTS dbo.trg_CheckBalanceAndTransfer;
DROP TABLE IF EXISTS dbo.Transfers;
DROP TABLE IF EXISTS dbo.Accounts;
DROP TABLE IF EXISTS dbo.Clients;
GO

-- =========================================================
-- 1. ДЕКЛАРАТИВНАЯ ЦЕЛОСТНОСТЬ (ТАБЛИЦЫ И ОГРАНИЧЕНИЯ)
-- =========================================================

-- Таблица клиентов банка
CREATE TABLE dbo.Clients (
    client_id INT IDENTITY(1,1) CONSTRAINT PK_Clients PRIMARY KEY,
    full_name NVARCHAR(120) NOT NULL,
    inn CHAR(12) NOT NULL CONSTRAINT UQ_Clients_Inn UNIQUE
);

-- Таблица банковских счетов
CREATE TABLE dbo.Accounts (
    account_id BIGINT IDENTITY(1,1) CONSTRAINT PK_Accounts PRIMARY KEY,
    account_number CHAR(20) NOT NULL CONSTRAINT UQ_Accounts_Number UNIQUE,
    client_id INT NOT NULL,
    balance DECIMAL(15,2) NOT NULL CONSTRAINT DF_Accounts_Balance DEFAULT 0.00
        CONSTRAINT CHK_Accounts_NonNegativeBalance CHECK (balance >= 0),
    is_active BIT NOT NULL CONSTRAINT DF_Accounts_IsActive DEFAULT 1,
    CONSTRAINT FK_Accounts_Clients FOREIGN KEY (client_id)
        REFERENCES dbo.Clients(client_id)
        ON DELETE NO ACTION
        ON UPDATE CASCADE
);

-- Таблица банковских переводов
CREATE TABLE dbo.Transfers (
    transfer_id BIGINT IDENTITY(1,1) CONSTRAINT PK_Transfers PRIMARY KEY,
    source_account_id BIGINT NOT NULL,
    target_account_id BIGINT NOT NULL,
    amount DECIMAL(15,2) NOT NULL
        CONSTRAINT CHK_Transfers_PositiveAmount CHECK (amount > 0),
    created_at DATETIME2 NOT NULL CONSTRAINT DF_Transfers_CreatedAt DEFAULT SYSDATETIME(),
    comment NVARCHAR(200) NULL,
    -- Декларативное правило: счёт отправителя != счёт получателя
    CONSTRAINT CHK_Transfers_DifferentAccounts CHECK (source_account_id <> target_account_id),
    -- Ссылочная целостность: запрещаем удалять счета с историей операций
    CONSTRAINT FK_Transfers_SourceAccount FOREIGN KEY (source_account_id)
        REFERENCES dbo.Accounts(account_id)
        ON DELETE NO ACTION,
    CONSTRAINT FK_Transfers_TargetAccount FOREIGN KEY (target_account_id)
        REFERENCES dbo.Accounts(account_id)
        ON DELETE NO ACTION
);
GO

-- =========================================================
-- 2. ПРОЦЕДУРНАЯ ЦЕЛОСТНОСТЬ (ТРИГГЕР ПРОВЕРКИ БАЛАНСА)
-- =========================================================
CREATE TRIGGER dbo.trg_CheckBalanceAndTransfer
ON dbo.Transfers
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.Accounts a ON a.account_id = i.source_account_id
        WHERE a.balance < i.amount OR a.is_active = 0
    )
    BEGIN
        RAISERROR(N'Ошибка перевода: недостаточно средств на счёте отправителя или счёт заблокирован.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    UPDATE a
    SET a.balance = a.balance - agg.total_debit
    FROM dbo.Accounts a
    JOIN (
        SELECT source_account_id, SUM(amount) AS total_debit
        FROM inserted
        GROUP BY source_account_id
    ) agg ON a.account_id = agg.source_account_id;

    UPDATE a
    SET a.balance = a.balance + agg.total_credit
    FROM dbo.Accounts a
    JOIN (
        SELECT target_account_id, SUM(amount) AS total_credit
        FROM inserted
        GROUP BY target_account_id
    ) agg ON a.account_id = agg.target_account_id;
END;
GO

-- =========================================================
-- 3. ТЕСТИРОВАНИЕ МЕХАНИЗМОВ ЦЕЛОСТНОСТИ
-- =========================================================

-- Подготовка тестовых клиентов и счетов
INSERT INTO dbo.Clients (full_name, inn)
VALUES
    (N'Иванов Иван Иванович', '770112345678'),
    (N'Петров Пётр Петрович', '770298765432');

INSERT INTO dbo.Accounts (account_number, client_id, balance)
VALUES
    ('40817810000000000001', 1, 10000.00), -- account_id = 1 (баланс 10 000)
    ('40817810000000000002', 2, 2500.00);  -- account_id = 2 (баланс 2 500)
GO

-- ТЕСТ 1 (Валидный перевод): переводим 3 000.00 со счёта 1 на счёт 2
INSERT INTO dbo.Transfers (source_account_id, target_account_id, amount, comment)
VALUES (1, 2, 3000.00, N'Оплата по договору');
-- Ожидаемый результат: успешно; баланс счёта 1 стал 7000.00, счёта 2 — 5500.00.
GO

-- Проверяем текущие балансы после валидного перевода
SELECT account_id, account_number, balance FROM dbo.Accounts;
GO

-- ТЕСТ 2 (Нарушение декларативной целостности): попытка перевода самому себе
INSERT INTO dbo.Transfers (source_account_id, target_account_id, amount, comment)
VALUES (1, 1, 500.00, N'Перевод самому себе');
-- Ожидаемый результат: Ошибка конфликта с ограничением CHECK "CHK_Transfers_DifferentAccounts".
GO

-- ТЕСТ 3 (Нарушение процедурной целостности): попытка списать 50 000.00 при балансе 7 000.00
INSERT INTO dbo.Transfers (source_account_id, target_account_id, amount, comment)
VALUES (1, 2, 50000.00, N'Слишком крупный перевод');
-- Ожидаемый результат: Сообщение 50000: "Ошибка перевода: недостаточно средств на счёте отправителя...",
-- транзакция откатывается, балансы остаются 7000.00 и 5500.00.
GO

-- ТЕСТ 4 (Нарушение ссылочной целостности): попытка удалить счёт 1, участвующий в переводах
DELETE FROM dbo.Accounts WHERE account_id = 1;
-- Ожидаемый результат: Ошибка конфликта с ограничением REFERENCE "FK_Transfers_SourceAccount".
GO