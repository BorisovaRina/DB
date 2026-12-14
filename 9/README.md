# Практическая работа №6

**Вариант №2:** Банковские переводы

## 1. Декларативная целостность (DDL в MS SQL Server / SSMS)

Для обеспечения сущностной, доменной и ссылочной целостности банковских операций спроектированы три таблицы:

* **`Clients`** — справочник клиентов банка (`PK`, `UNIQUE` на ИНН).
* **`Accounts`** — банковские счета клиентов (`PK`, `UNIQUE` на 20-значный номер счёта, `CHECK` на неотрицательный баланс `balance >= 0`).
* **`Transfers`** — журнал переводов между счетами (`CHECK` на положительную сумму перевода `amount > 0` и запрет совпадения счёта отправителя и получателя `source_account_id <> target_account_id`).

Полный скрипт сохранён в файле [`bank_transfers_integrity.sql`](./bank_transfers_integrity.sql).

```sql
-- Создание базы данных
IF DB_ID(N'BankTransfersPractice6') IS NULL
BEGIN
    CREATE DATABASE BankTransfersPractice6;
END;
GO

USE BankTransfersPractice6;
GO

-- 1. Таблица клиентов банка (сущностная и доменная целостность)
CREATE TABLE dbo.Clients (
    client_id INT IDENTITY(1,1) CONSTRAINT PK_Clients PRIMARY KEY,
    full_name NVARCHAR(120) NOT NULL,
    inn CHAR(12) NOT NULL CONSTRAINT UQ_Clients_Inn UNIQUE
);

-- 2. Таблица банковских счетов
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

-- 3. Таблица банковских переводов (доменная и ссылочная целостность)
CREATE TABLE dbo.Transfers (
    transfer_id BIGINT IDENTITY(1,1) CONSTRAINT PK_Transfers PRIMARY KEY,
    source_account_id BIGINT NOT NULL,
    target_account_id BIGINT NOT NULL,
    amount DECIMAL(15,2) NOT NULL
        CONSTRAINT CHK_Transfers_PositiveAmount CHECK (amount > 0),
    created_at DATETIME2 NOT NULL CONSTRAINT DF_Transfers_CreatedAt DEFAULT SYSDATETIME(),
    comment NVARCHAR(200) NULL,
    CONSTRAINT CHK_Transfers_DifferentAccounts CHECK (source_account_id <> target_account_id),
    CONSTRAINT FK_Transfers_SourceAccount FOREIGN KEY (source_account_id)
        REFERENCES dbo.Accounts(account_id)
        ON DELETE NO ACTION,
    CONSTRAINT FK_Transfers_TargetAccount FOREIGN KEY (target_account_id)
        REFERENCES dbo.Accounts(account_id)
        ON DELETE NO ACTION
);
GO
```

### Обоснование правил ссылочной целостности (`FOREIGN KEY`)

* **`ON DELETE NO ACTION` на `Accounts` (из `Transfers`):** запрещает удаление банковского счёта, если по нему уже совершались входящие или исходящие переводы. Это гарантирует сохранность финансового аудита и истории транзакций.
* **`ON DELETE NO ACTION` / `ON UPDATE CASCADE` на `Clients`:** запрещает удалить клиента, пока за ним числятся открытые счета, но автоматически обновляет внешний ключ при изменении идентификатора клиента.

## 2. Процедурная целостность (Триггер контроля баланса)

Обычное декларативное ограничение `CHECK` в таблице `Transfers` не может обратиться к другой таблице (`dbo.Accounts`), чтобы сравнить сумму перевода `amount` с текущим остатком `balance` на счёте отправителя. Поэтому проверка достаточности средств, блокировка операций по неактивным счетам и атомарное списание/зачисление средств реализованы с помощью триггера `AFTER INSERT`.

```sql
CREATE TRIGGER dbo.trg_CheckBalanceAndTransfer
ON dbo.Transfers
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    -- Проверяем достаточность средств и активность счёта отправителя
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

    -- Списываем средства со счёта отправителя
    UPDATE a
    SET a.balance = a.balance - agg.total_debit
    FROM dbo.Accounts a
    JOIN (
        SELECT source_account_id, SUM(amount) AS total_debit
        FROM inserted
        GROUP BY source_account_id
    ) agg ON a.account_id = agg.source_account_id;

    -- Зачисляем средства на счёт получателя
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
```

## 3. Тестирование механизмов целостности

```sql
-- Подготовка тестовых данных
INSERT INTO dbo.Clients (full_name, inn)
VALUES
    (N'Иванов Иван Иванович', '770112345678'),
    (N'Петров Пётр Петрович', '770298765432');

INSERT INTO dbo.Accounts (account_number, client_id, balance)
VALUES
    ('40817810000000000001', 1, 10000.00), -- account_id = 1
    ('40817810000000000002', 2, 2500.00);  -- account_id = 2
GO

-- ТЕСТ 1 (Валидный): перевод 3 000.00 со счёта 1 на счёт 2
INSERT INTO dbo.Transfers (source_account_id, target_account_id, amount, comment)
VALUES (1, 2, 3000.00, N'Оплата по договору');
-- Ожидаемый результат: успешно; баланс счёта 1 уменьшился до 7000.00, баланс счёта 2 увеличился до 5500.00.

-- ТЕСТ 2 (Нарушение декларативной целостности): попытка перевода самому себе
INSERT INTO dbo.Transfers (source_account_id, target_account_id, amount, comment)
VALUES (1, 1, 500.00, N'Перевод самому себе');
-- Ожидаемый результат: Ошибка конфликта с ограничением CHECK "CHK_Transfers_DifferentAccounts".

-- ТЕСТ 3 (Нарушение процедурной целостности): попытка списать 50 000.00 при балансе 7 000.00
INSERT INTO dbo.Transfers (source_account_id, target_account_id, amount, comment)
VALUES (1, 2, 50000.00, N'Слишком крупный перевод');
-- Ожидаемый результат: Ошибка из триггера ("недостаточно средств на счёте отправителя"),
-- транзакция откатывается (ROLLBACK), балансы остаются без изменений (7000.00 и 5500.00).

-- ТЕСТ 4 (Нарушение ссылочной целостности): попытка удалить счёт с историей переводов
DELETE FROM dbo.Accounts WHERE account_id = 1;
-- Ожидаемый результат: Ошибка конфликта с ограничением FOREIGN KEY "FK_Transfers_SourceAccount".
```

## 4. Ответы на контрольные вопросы

1. **В чём разница между декларативным и процедурным подходами к обеспечению целостности данных?**
   * **Декларативный подход** описывает правила на уровне структуры таблиц с помощью встроенных ограничений (`PRIMARY KEY`, `FOREIGN KEY`, `UNIQUE`, `CHECK`, `NOT NULL`). Он прост, работает максимально быстро и оптимизируется самой СУБД, но ограничен рамками одной строки или прямой ссылки по ключу.
   * **Процедурный подход** реализуется через триггеры (`TRIGGER`) и хранимые процедуры. Он позволяет проверять сложные бизнес-правила, требующие обращения к другим таблицам, агрегации данных или выполнения побочных вычислений при изменении строк.

2. **Какие 4 уровня целостности выделяют в реляционных базах данных?**
   * **Сущностная целостность** — каждая строка таблицы уникально идентифицируется и не имеет `NULL` в первичном ключе (`PRIMARY KEY`, `UNIQUE`).
   * **Доменная целостность** — значения столбцов соответствуют допустимому типу, формату и диапазону (`NOT NULL`, `CHECK`, `DEFAULT`).
   * **Ссылочная целостность** — внешний ключ одной таблицы всегда ссылается на существующую запись в родительской таблице (`FOREIGN KEY`).
   * **Пользовательская (бизнес-) целостность** — специфические правила предметной области (например, запрет овердрафта при переводе), реализуемые через `CHECK` и триггеры.

3. **Чем отличаются действия `ON DELETE CASCADE`, `ON DELETE SET NULL` и `ON DELETE NO ACTION / RESTRICT`?**
   * `CASCADE` — при удалении родительской записи автоматически удаляются все связанные дочерние записи.
   * `SET NULL` — при удалении родительской записи внешний ключ в дочерних строках заменяется на `NULL`.
   * `NO ACTION / RESTRICT` — запрещает удаление родительской записи, если на неё ссылается хотя бы одна дочерняя строка.

4. **Почему в триггерах при нарушении бизнес-правила обязательно выполнять откат транзакции (`ROLLBACK TRANSACTION`)?**
   В MS SQL Server триггер `AFTER INSERT` срабатывает уже после того, как строка предварительно записана в таблицу и журнал транзакций. Без явного вызова `ROLLBACK TRANSACTION` ошибочная запись о переводе осталась бы в таблице `Transfers`, что нарушило бы согласованность между журналом операций и остатками на счетах.
