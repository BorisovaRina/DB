-- Создаём отдельную базу данных для Практической работы №2
IF DB_ID(N'HotelBookingPractice') IS NULL
BEGIN
    CREATE DATABASE HotelBookingPractice;
END;
GO

USE HotelBookingPractice;
GO

-- Удаляем старые таблицы при повторном запуске (от зависимых к основным)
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

-- 3. Гости отеля (номер банковской карты хранится в зашифрованном бинарном виде)
CREATE TABLE Guests (
    guest_id INT IDENTITY(1,1) CONSTRAINT PK_Guests PRIMARY KEY,
    last_name NVARCHAR(60) NOT NULL,
    first_name NVARCHAR(60) NOT NULL,
    middle_name NVARCHAR(60) NULL,
    phone NVARCHAR(20) NOT NULL CONSTRAINT UQ_Guests_Phone UNIQUE,
    email NVARCHAR(120) NOT NULL CONSTRAINT UQ_Guests_Email UNIQUE,
    passport_hash CHAR(64) NOT NULL CONSTRAINT UQ_Guests_PassportHash UNIQUE,
    card_number_encrypted VARBINARY(256) NULL, -- зашифрованный номер банковской карты
    card_last4 CHAR(4) NULL,                   -- последние 4 цифры для отображения в интерфейсе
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
    -- Ключевое бизнес-правило: дата выезда строго позже даты заезда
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

-- Индексы для ускорения поиска по внешним ключам и датам заезда/выезда
CREATE INDEX IX_Rooms_CategoryId ON Rooms(category_id);
CREATE INDEX IX_Bookings_GuestId ON Bookings(guest_id);
CREATE INDEX IX_Bookings_RoomId_Dates ON Bookings(room_id, check_in_date, check_out_date);
CREATE INDEX IX_Invoices_PaymentStatus ON Invoices(payment_status);
GO

-- Настройка ролевого доступа (RBAC) на уровне базы данных
IF DATABASE_PRINCIPAL_ID(N'reception_operator') IS NULL
    CREATE ROLE reception_operator; -- Администратор ресепшена

IF DATABASE_PRINCIPAL_ID(N'accountant_role') IS NULL
    CREATE ROLE accountant_role;    -- Бухгалтер

-- Права ресепшена: работа с гостями, номерами и бронированиями (без прямого доступа к зашифрованным картам)
GRANT SELECT, INSERT, UPDATE (last_name, first_name, middle_name, phone, email, passport_hash, card_last4)
    ON Guests TO reception_operator;
GRANT SELECT ON RoomCategories TO reception_operator;
GRANT SELECT, UPDATE (room_status) ON Rooms TO reception_operator;
GRANT SELECT, INSERT, UPDATE ON Bookings TO reception_operator;
GRANT SELECT, INSERT ON Invoices TO reception_operator;

-- Права бухгалтерии: просмотр бронирований и управление статусами счетов
GRANT SELECT ON Bookings TO accountant_role;
GRANT SELECT, UPDATE (payment_status, paid_at) ON Invoices TO accountant_role;
GO