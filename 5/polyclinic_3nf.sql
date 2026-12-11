-- Создаём отдельную базу данных для Практической работы №4 (Вариант №2: Поликлиника)
IF DB_ID(N'PolyclinicPractice4') IS NULL
BEGIN
    CREATE DATABASE PolyclinicPractice4;
END;
GO

USE PolyclinicPractice4;
GO

-- Удаляем старые таблицы при повторном запуске (от зависимых к основным)
DROP TABLE IF EXISTS dbo.Appointment_Diagnoses;
DROP TABLE IF EXISTS dbo.Appointment_Analyses;
DROP TABLE IF EXISTS dbo.Appointments;
DROP TABLE IF EXISTS dbo.Diagnoses;
DROP TABLE IF EXISTS dbo.Analyses;
DROP TABLE IF EXISTS dbo.Doctors;
DROP TABLE IF EXISTS dbo.Specialities;
DROP TABLE IF EXISTS dbo.Patients;
GO

-- 1. Пациенты
CREATE TABLE dbo.Patients (
    patient_id INT IDENTITY(1,1) CONSTRAINT PK_Patients PRIMARY KEY,
    full_name NVARCHAR(120) NOT NULL,
    oms_policy CHAR(16) NOT NULL CONSTRAINT UQ_Patients_OmsPolicy UNIQUE
);

-- 2. Справочник специальностей врачей (устранение транзитивной зависимости)
CREATE TABLE dbo.Specialities (
    speciality_id INT IDENTITY(1,1) CONSTRAINT PK_Specialities PRIMARY KEY,
    speciality_name NVARCHAR(80) NOT NULL CONSTRAINT UQ_Specialities_Name UNIQUE
);

-- 3. Врачи
CREATE TABLE dbo.Doctors (
    doctor_id INT IDENTITY(1,1) CONSTRAINT PK_Doctors PRIMARY KEY,
    full_name NVARCHAR(120) NOT NULL,
    speciality_id INT NOT NULL,
    cabinet_number NVARCHAR(10) NOT NULL,
    CONSTRAINT FK_Doctors_Specialities FOREIGN KEY (speciality_id)
        REFERENCES dbo.Specialities(speciality_id)
        ON DELETE NO ACTION
        ON UPDATE CASCADE
);

-- 4. Справочник видов анализов
CREATE TABLE dbo.Analyses (
    analysis_id INT IDENTITY(1,1) CONSTRAINT PK_Analyses PRIMARY KEY,
    analysis_name NVARCHAR(150) NOT NULL CONSTRAINT UQ_Analyses_Name UNIQUE
);

-- 5. Справочник диагнозов (например, по МКБ-10)
CREATE TABLE dbo.Diagnoses (
    diagnosis_id INT IDENTITY(1,1) CONSTRAINT PK_Diagnoses PRIMARY KEY,
    icd_code NVARCHAR(15) NOT NULL CONSTRAINT UQ_Diagnoses_Code UNIQUE,
    diagnosis_name NVARCHAR(200) NOT NULL
);

-- 6. Талоны на приём (основная таблица факта приёма)
CREATE TABLE dbo.Appointments (
    ticket_number INT IDENTITY(1,1) CONSTRAINT PK_Appointments PRIMARY KEY,
    appointment_date DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    patient_id INT NOT NULL,
    doctor_id INT NOT NULL,
    CONSTRAINT FK_Appointments_Patients FOREIGN KEY (patient_id)
        REFERENCES dbo.Patients(patient_id)
        ON DELETE NO ACTION
        ON UPDATE CASCADE,
    CONSTRAINT FK_Appointments_Doctors FOREIGN KEY (doctor_id)
        REFERENCES dbo.Doctors(doctor_id)
        ON DELETE NO ACTION
        ON UPDATE CASCADE
);

-- 7. Назначенные анализы на приёме (разрешение связи M:N между талоном и анализами)
CREATE TABLE dbo.Appointment_Analyses (
    ticket_number INT NOT NULL,
    analysis_id INT NOT NULL,
    assigned_note NVARCHAR(200) NULL,
    CONSTRAINT PK_Appointment_Analyses PRIMARY KEY (ticket_number, analysis_id),
    CONSTRAINT FK_AppAnalyses_Appointments FOREIGN KEY (ticket_number)
        REFERENCES dbo.Appointments(ticket_number)
        ON DELETE CASCADE,
    CONSTRAINT FK_AppAnalyses_Analyses FOREIGN KEY (analysis_id)
        REFERENCES dbo.Analyses(analysis_id)
        ON DELETE NO ACTION
);

-- 8. Поставленные диагнозы на приёме (разрешение связи M:N между талоном и диагнозами)
CREATE TABLE dbo.Appointment_Diagnoses (
    ticket_number INT NOT NULL,
    diagnosis_id INT NOT NULL,
    is_primary BIT NOT NULL DEFAULT 1,
    CONSTRAINT PK_Appointment_Diagnoses PRIMARY KEY (ticket_number, diagnosis_id),
    CONSTRAINT FK_AppDiagnoses_Appointments FOREIGN KEY (ticket_number)
        REFERENCES dbo.Appointments(ticket_number)
        ON DELETE CASCADE,
    CONSTRAINT FK_AppDiagnoses_Diagnoses FOREIGN KEY (diagnosis_id)
        REFERENCES dbo.Diagnoses(diagnosis_id)
        ON DELETE NO ACTION
);
GO