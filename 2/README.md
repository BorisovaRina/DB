# Практическая работа №2

**Тема:** Основные принципы построения концептуальной, логической и физической модели данных

**Вариант №2:** Сервис бронирования отелей

---

## 1. Концептуальный уровень

### Выделенные сущности предметной области

1. **`Гость` (`Guest`)** — клиент отеля, оформляющий бронирование и проживающий в номере.
2. **`Категория номера` (`Room_Category`)** — тарифно-функциональный класс номера (Стандарт, Комфорт, Люкс, Апартаменты) с базовой стоимостью суток и вместимостью.
3. **`Номер` (`Room`)** — конкретная комната в гостиничном фонде с номером на этаже и текущим статусом готовности.
4. **`Бронирование` (`Booking`)** — резервирование конкретного номера гостем на заданный интервал дат заезда и выезда.
5. **`Счёт на оплату` (`Invoice`)** — расчётный документ, выставляемый по факту бронирования и фиксирующий сумму и статус оплаты.

### Связи и кардинальности

* `Категория номера` $\rightarrow$ `Номер`: **один ко многим (`1:N`)** — к одной категории относится множество номеров, каждый номер принадлежит ровно одной категории.
* `Гость` $\rightarrow$ `Бронирование`: **один ко многим (`1:N`)** — один гость может оформить много бронирований; каждое бронирование привязано к одному основному гостю.
* `Номер` $\rightarrow$ `Бронирование`: **один ко многим (`1:N`)** — один и тот же номер в разные даты может бронироваться многократно; конкретное бронирование закрепляется за одним номером.
* `Бронирование` $\rightarrow$ `Счёт на оплату`: **один к одному (`1:1`)** — по каждому бронированию формируется один итоговый счёт на оплату.

### ER-диаграмма (нотация Crow's Foot)

```text
+--------------------+          +--------------------+
|   Room_Category    |          |       Guest        |
+--------------------+          +--------------------+
| PK category_id     |          | PK guest_id        |
|    category_name   |          |    full_name       |
|    base_price      |          |    phone / email   |
|    max_occupancy   |          |    passport_hash   |
+--------------------+          |    card_encrypted  |
          | 1                   +--------------------+
          |                               | 1
          |                               |
          | N                             | N
+--------------------+          +--------------------+          +--------------------+
|        Room        | 1      N |      Booking       | 1      1 |      Invoice       |
+--------------------+----------|--------------------|----------|--------------------+
| PK room_id         |          | PK booking_id      |          | PK invoice_id      |
| FK category_id     |          | FK guest_id        |          | FK booking_id      |
|    room_number     |          | FK room_id         |          |    invoice_number  |
|    floor_number    |          |    check_in_date   |          |    total_amount    |
|    room_status     |          |    check_out_date  |          |    payment_status  |
+--------------------+          |    booking_status  |          +--------------------+
                                +--------------------+
```

---

## 2. Логический уровень

### Проверка нормализации (1НФ $\rightarrow$ 2НФ $\rightarrow$ 3НФ)

* **Первая нормальная форма (1НФ):** все атрибуты таблиц атомарны и неделимы (ФИО гостя разделено на `last_name`, `first_name`, `middle_name`; отсутствуют списки и повторяющиеся группы полей в одной строке).
* **Вторая нормальная форма (2НФ):** все таблицы имеют простые суррогатные первичные ключи (`category_id`, `room_id`, `guest_id`, `booking_id`, `invoice_id`), от которых функционально полно зависят все неключевые атрибуты.
* **Третья нормальная форма (3НФ):** устранены транзитивные зависимости — базовая стоимость суток и вместимость вынесены из таблицы `Rooms` в справочник `RoomCategories`, а персональные данные гостя не дублируются в таблицах `Bookings` и `Invoices`.

### Логическая схема и бизнес-ограничения целостности

1. **`RoomCategories` (Категории номеров)**
   * `category_id` (PK) — суррогатный первичный ключ;
   * `category_name` (UNIQUE, NOT NULL) — естественный ключ названия категории;
   * `base_price_per_night` (NOT NULL, `CHECK > 0`) — базовая стоимость за сутки;
   * `max_occupancy` (NOT NULL, `CHECK BETWEEN 1 AND 10`) — максимальное число гостей.

2. **`Rooms` (Номера)**
   * `room_id` (PK) — суррогатный первичный ключ;
   * `room_number` (UNIQUE, NOT NULL) — номер комнаты (естественный ключ);
   * `floor_number` (NOT NULL, `CHECK >= 1`) — этаж;
   * `category_id` (FK $\rightarrow$ `RoomCategories.category_id`, NOT NULL);
   * `room_status` (NOT NULL, `CHECK IN ('Свободен', 'Занят', 'На уборке', 'На ремонте')`).

3. **`Guests` (Гости)**
   * `guest_id` (PK) — суррогатный первичный ключ;
   * `last_name` (NOT NULL), `first_name` (NOT NULL), `middle_name` (NULL);
   * `phone` (UNIQUE, NOT NULL), `email` (UNIQUE, NOT NULL);
   * `passport_hash` (UNIQUE, NOT NULL) — криптографический хеш паспортных данных;
   * `card_number_encrypted` (NULL) — зашифрованный номер банковской карты;
   * `card_last4` (NULL) — последние 4 цифры карты для отображения в чеках/интерфейсе.

4. **`Bookings` (Бронирования)**
   * `booking_id` (PK) — суррогатный первичный ключ;
   * `guest_id` (FK $\rightarrow$ `Guests.guest_id`, NOT NULL);
   * `room_id` (FK $\rightarrow$ `Rooms.room_id`, NOT NULL);
   * `check_in_date` (NOT NULL) — дата заезда;
   * `check_out_date` (NOT NULL) — дата выезда;
   * `guests_count` (NOT NULL, `CHECK >= 1`) — количество проживающих;
   * `booking_status` (NOT NULL);
   * **Ключевое бизнес-правило:** `CHECK (check_out_date > check_in_date)` — дата выезда строго позже даты заезда.

5. **`Invoices` (Счета на оплату)**
   * `invoice_id` (PK) — суррогатный первичный ключ;
   * `invoice_number` (UNIQUE, NOT NULL) — номер счёта;
   * `booking_id` (FK $\rightarrow$ `Bookings.booking_id`, UNIQUE, NOT NULL) — обеспечивает связь `1:1` с бронированием;
   * `total_amount` (NOT NULL, `CHECK >= 0`) — итоговая сумма к оплате;
   * `payment_status` (NOT NULL, `CHECK IN ('Не оплачен', 'Оплачен', 'Возврат')`);
   * `paid_at` (NULL) — дата и время фактической оплаты.

---

## 3. Физический уровень (MS SQL Server / SSMS)

### Обоснование выбора типов данных для экономии памяти

* **`TINYINT` (1 байт)** используется для `category_id`, `max_occupancy`, `floor_number`, `guests_count` (диапазон `0..255` полностью покрывает число категорий, этажей и гостей в номере вместо 4-байтового `INT`).
* **`SMALLINT` (2 байта)** используется для `room_id` (до `32 767` номеров).
* **`INT` (4 байта)** и **`BIGINT` (8 байт)** назначены для растущих справочников и потоковых транзакций (`Guests`, `Bookings`, `Invoices`).
* **`DATE` (3 байта)** применён для `check_in_date` и `check_out_date`, так как время заезда/выезда регламентировано правилами отеля, и хранить избыточную временную часть (`DATETIME2`, 8 байт) не требуется.
* **`DECIMAL(10,2)` / `DECIMAL(12,2)`** — точные фиксированные типы для денежных расчётов без погрешностей округления.
* **`VARBINARY(256)`** — хранение зашифрованного номера банковской карты в бинарном виде.

### Эталонный DDL-скрипт (файл [`hotel_booking_ddl.sql`](./hotel_booking_ddl.sql))

```sql
IF DB_ID(N'HotelBookingPractice') IS NULL
BEGIN
    CREATE DATABASE HotelBookingPractice;
END;
GO

USE HotelBookingPractice;
GO

DROP TABLE IF EXISTS Invoices;
DROP TABLE IF EXISTS Bookings;
DROP TABLE IF EXISTS Rooms;
DROP TABLE IF EXISTS RoomCategories;
DROP TABLE IF EXISTS Guests;
GO

-- 1. Категории номеров
CREATE TABLE RoomCategories (
    category_id TINYINT IDENTITY(1,1) CONSTRAINT PK_RoomCategories PRIMARY KEY,
    category_name NVARCHAR(50) NOT NULL CONSTRAINT UQ_RoomCategories_Name UNIQUE,
    base_price_per_night DECIMAL(10,2) NOT NULL CONSTRAINT CHK_RoomCategories_Price CHECK (base_price_per_night > 0),
    max_occupancy TINYINT NOT NULL CONSTRAINT CHK_RoomCategories_Occupancy CHECK (max_occupancy BETWEEN 1 AND 10)
);

-- 2. Номерной фонд отеля
CREATE TABLE Rooms (
    room_id SMALLINT IDENTITY(1,1) CONSTRAINT PK_Rooms PRIMARY KEY,
    room_number NVARCHAR(10) NOT NULL CONSTRAINT UQ_Rooms_Number UNIQUE,
    floor_number TINYINT NOT NULL CONSTRAINT CHK_Rooms_Floor CHECK (floor_number >= 1),
    category_id TINYINT NOT NULL,
    room_status NVARCHAR(20) NOT NULL DEFAULT N'Свободен'
        CONSTRAINT CHK_Rooms_Status CHECK (room_status IN (N'Свободен', N'Занят', N'На уборке', N'На ремонте')),
    CONSTRAINT FK_Rooms_Categories FOREIGN KEY (category_id)
        REFERENCES RoomCategories(category_id)
        ON DELETE NO ACTION
        ON UPDATE CASCADE
);

-- 3. Гости отеля
CREATE TABLE Guests (
    guest_id INT IDENTITY(1,1) CONSTRAINT PK_Guests PRIMARY KEY,
    last_name NVARCHAR(60) NOT NULL,
    first_name NVARCHAR(60) NOT NULL,
    middle_name NVARCHAR(60) NULL,
    phone NVARCHAR(20) NOT NULL CONSTRAINT UQ_Guests_Phone UNIQUE,
    email NVARCHAR(120) NOT NULL CONSTRAINT UQ_Guests_Email UNIQUE,
    passport_hash CHAR(64) NOT NULL CONSTRAINT UQ_Guests_PassportHash UNIQUE,
    card_number_encrypted VARBINARY(256) NULL,
    card_last4 CHAR(4) NULL,
    created_at DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);

-- 4. Бронирования номеров
CREATE TABLE Bookings (
    booking_id BIGINT IDENTITY(1,1) CONSTRAINT PK_Bookings PRIMARY KEY,
    guest_id INT NOT NULL,
    room_id SMALLINT NOT NULL,
    check_in_date DATE NOT NULL,
    check_out_date DATE NOT NULL,
    guests_count TINYINT NOT NULL CONSTRAINT CHK_Bookings_GuestsCount CHECK (guests_count >= 1),
    booking_status NVARCHAR(25) NOT NULL DEFAULT N'Подтверждено'
        CONSTRAINT CHK_Bookings_Status CHECK (
            booking_status IN (N'Создано', N'Подтверждено', N'Заселен', N'Завершено', N'Отменено')
        ),
    created_at DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT CHK_Bookings_Dates CHECK (check_out_date > check_in_date),
    CONSTRAINT FK_Bookings_Guests FOREIGN KEY (guest_id)
        REFERENCES Guests(guest_id)
        ON DELETE NO ACTION
        ON UPDATE CASCADE,
    CONSTRAINT FK_Bookings_Rooms FOREIGN KEY (room_id)
        REFERENCES Rooms(room_id)
        ON DELETE NO ACTION
        ON UPDATE CASCADE
);

-- 5. Счета на оплату
CREATE TABLE Invoices (
    invoice_id BIGINT IDENTITY(1,1) CONSTRAINT PK_Invoices PRIMARY KEY,
    invoice_number NVARCHAR(30) NOT NULL CONSTRAINT UQ_Invoices_Number UNIQUE,
    booking_id BIGINT NOT NULL CONSTRAINT UQ_Invoices_Booking UNIQUE,
    issued_at DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    total_amount DECIMAL(12,2) NOT NULL CONSTRAINT CHK_Invoices_Total CHECK (total_amount >= 0),
    payment_status NVARCHAR(20) NOT NULL DEFAULT N'Не оплачен'
        CONSTRAINT CHK_Invoices_Status CHECK (payment_status IN (N'Не оплачен', N'Оплачен', N'Возврат')),
    paid_at DATETIME2 NULL,
    CONSTRAINT FK_Invoices_Bookings FOREIGN KEY (booking_id)
        REFERENCES Bookings(booking_id)
        ON DELETE CASCADE
        ON UPDATE CASCADE
);
GO
```

### Политика индексирования (B-Tree индексы)

```sql
-- Индексы по внешним ключам для ускорения JOIN-соединений
CREATE INDEX IX_Rooms_CategoryId ON Rooms(category_id);
CREATE INDEX IX_Bookings_GuestId ON Bookings(guest_id);

-- Составной индекс для быстрой проверки занятости номера на выбранный диапазон дат
CREATE INDEX IX_Bookings_RoomId_Dates ON Bookings(room_id, check_in_date, check_out_date);

-- Индекс для фильтрации неоплаченных счетов
CREATE INDEX IX_Invoices_PaymentStatus ON Invoices(payment_status);
GO
```

### Безопасность и разграничение прав доступа (RBAC)

```sql
IF DATABASE_PRINCIPAL_ID(N'reception_operator') IS NULL
    CREATE ROLE reception_operator;

IF DATABASE_PRINCIPAL_ID(N'accountant_role') IS NULL
    CREATE ROLE accountant_role;

-- Оператор ресепшена видит только последние 4 цифры карты, но не зашифрованный столбец card_number_encrypted
GRANT SELECT, INSERT, UPDATE (last_name, first_name, middle_name, phone, email, passport_hash, card_last4)
    ON Guests TO reception_operator;
GRANT SELECT ON RoomCategories TO reception_operator;
GRANT SELECT, UPDATE (room_status) ON Rooms TO reception_operator;
GRANT SELECT, INSERT, UPDATE ON Bookings TO reception_operator;
GRANT SELECT, INSERT ON Invoices TO reception_operator;

-- Бухгалтер управляет только статусами оплаты счетов
GRANT SELECT ON Bookings TO accountant_role;
GRANT SELECT, UPDATE (payment_status, paid_at) ON Invoices TO accountant_role;
GO
```

---

## 4. Сводная таблица архитектурных уровней модели

| Параметр сравнения | Концептуальная модель | Логическая модель | Физическая модель |
| :--- | :--- | :--- | :--- |
| **Целевая аудитория** | Владельцы отеля, бизнес-аналитики, менеджмент | Системные аналитики, архитекторы БД | Администраторы БД (DBA), backend-разработчики |
| **Степень абстракции** | Высокая (сущности отеля и связи между ними без привязки к таблицам) | Средняя (нормализованные таблицы 3НФ, ключи PK/FK, бизнес-ограничения) | Низкая (конкретная СУБД MS SQL Server, типы байтов, индексы, роли) |
| **Инструментарий** | ER-диаграммы (нотация Crow's Foot / Чена) | Реляционная схема отношений, правила нормализации | DDL-скрипты T-SQL (`CREATE TABLE`, `CHECK`, `INDEX`, `GRANT`) |
| **Зависимость от СУБД** | Не зависит от СУБД | Не зависит от конкретной СУБД (реляционная модель) | Строго привязана к MS SQL Server (типы `NVARCHAR`, `VARBINARY`, `IDENTITY`) |
| **Реализация безопасности** | Выявление конфиденциальных данных (данные карт и паспортов гостей) | Ограничения целостности и запрет аномалий удаления (`ON DELETE NO ACTION`) | Шифрование номеров карт (`VARBINARY`), хеш паспорта, роли RBAC (`reception_operator`, `accountant_role`) |