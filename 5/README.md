# Практическая работа №4

**Тема:** Структуризация и пошаговая нормализация реляционной базы данных (от ненормализованной формы до 3НФ / НФБК)

**Вариант №2:** Поликлиника (приемы)

## 1. Исходная ненормализованная таблица (0НФ / УНФ)

**Состав полей исходного реестра:**  
`Номер_талона, Дата, ФИО_пациента, Полис_ОМС, ФИО_врача, Специальность, Кабинет, Назначенные_анализы (список), Диагнозы (список)`

| Номер_талона | Дата | ФИО_пациента | Полис_ОМС | ФИО_врача | Специальность | Кабинет | Назначенные_анализы | Диагнозы |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 501 | 2026-12-10 | Смирнов А.В. | 1234567890123456 | Петрова Е.Н. | Терапевт | 204 | ОАК, ОАМ | ОРВИ, Фарингит |
| 502 | 2026-12-11 | Смирнов А.В. | 1234567890123456 | Козлов Д.С. | Хирург | 312 | Рентген стопы | Ушиб стопы |

### Выявление аномалий в исходной таблице

1. **Аномалия вставки:** невозможно внести в базу нового врача (с его специальностью и кабинетом) или новый вид анализа/диагноза до тех пор, пока на приём не запишется хотя бы один пациент и не будет выписан талон.
2. **Аномалия обновления:** если врач Петрова Е.Н. сменит кабинет с 204 на 210, потребуется исправлять все исторические строки с её приёмами; случайный пропуск хотя бы одной строки приведёт к противоречивым данным в базе.
3. **Аномалия удаления:** при удалении записи о талоне №502 из системы бесследно исчезнут сведения о враче Козлове Д.С., его специальности, кабинете и диагнозе «Ушиб стопы».

---

## 2. Приведение к 1-й нормальной форме (1НФ)

**Требование 1НФ:** все атрибуты должны содержать только атомарные (неделимые) значения; повторяющиеся группы и списки значений через запятую внутри одной ячейки устраняются; определяется составной первичный ключ.

Так как у одного талона может быть несколько назначенных анализов и несколько поставленных диагнозов (две независимые повторяющиеся группы), устраняем списки путём разбиения на атомарные строки. Составной первичный ключ: `(Номер_талона, Анализ, Диагноз)`.

| Номер_талона (PK) | Анализ (PK) | Диагноз (PK) | Дата | ФИО_пациента | Полис_ОМС | ФИО_врача | Специальность | Кабинет |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 501 | ОАК | ОРВИ | 2026-12-10 | Смирнов А.В. | 1234567890123456 | Петрова Е.Н. | Терапевт | 204 |
| 501 | ОАК | Фарингит | 2026-12-10 | Смирнов А.В. | 1234567890123456 | Петрова Е.Н. | Терапевт | 204 |
| 501 | ОАМ | ОРВИ | 2026-12-10 | Смирнов А.В. | 1234567890123456 | Петрова Е.Н. | Терапевт | 204 |
| 501 | ОАМ | Фарингит | 2026-12-10 | Смирнов А.В. | 1234567890123456 | Петрова Е.Н. | Терапевт | 204 |
| 502 | Рентген стопы | Ушиб стопы | 2026-12-11 | Смирнов А.В. | 1234567890123456 | Козлов Д.С. | Хирург | 312 |

---

## 3. Приведение ко 2-й нормальной форме (2НФ)

**Требование 2НФ:** отношение находится в 1НФ, и каждый неключевой атрибут функционально полно зависит от всего составного первичного ключа (отсутствуют частичные зависимости).

### Анализ функциональных зависимостей

* `Дата`, `ФИО_пациента`, `Полис_ОМС`, `ФИО_врача`, `Специальность`, `Кабинет` зависят **только** от `Номер_талона` (части составного ключа), а не от конкретного анализа или диагноза.
* `Назначенные_анализы` и `Диагнозы` представляют собой две независимые связи «многие-ко-многим» (`M:N`) с талоном приёма — объединение их в одну таблицу порождает декартово произведение (многозначную зависимость).

### Декомпозиция для достижения 2НФ

Разделяем общую информацию о талоне и две независимые связующие таблицы (вводим справочники `Analyses` и `Diagnoses`):

1. **`Appointments_2NF`** (`ticket_number` PK, `appointment_date`, `patient_name`, `oms_policy`, `doctor_name`, `speciality_name`, `cabinet_number`)
2. **`Analyses`** (`analysis_id` PK, `analysis_name`)
3. **`Appointment_Analyses`** (`ticket_number` PK/FK, `analysis_id` PK/FK)
4. **`Diagnoses`** (`diagnosis_id` PK, `icd_code`, `diagnosis_name`)
5. **`Appointment_Diagnoses`** (`ticket_number` PK/FK, `diagnosis_id` PK/FK)

---

## 4. Приведение к 3-й нормальной форме (3НФ / НФБК)

**Требование 3НФ:** отношение находится во 2НФ, и ни один неключевой атрибут не находится в транзитивной зависимости от первичного ключа (неключевые поля не зависят от других неключевых полей).

### Выявление транзитивных зависимостей в `Appointments_2NF`

1. `ticket_number -> patient_id -> (full_name, oms_policy)` — ФИО пациента и полис ОМС характеризуют пациента, а не сам талон на приём.
2. `ticket_number -> doctor_id -> (full_name, speciality_id, cabinet_number)` — ФИО, специальность и кабинет относятся к врачу, а не к талону.
3. `doctor_id -> speciality_id -> speciality_name` — наименование специальности выносится в отдельный справочник `Specialities` для исключения дублирования и опечаток.

### Итоговая нормализованная схема в 3НФ (8 таблиц)

1. **`Patients`** (`patient_id` PK, `full_name`, `oms_policy` UNIQUE)
2. **`Specialities`** (`speciality_id` PK, `speciality_name` UNIQUE)
3. **`Doctors`** (`doctor_id` PK, `full_name`, `speciality_id` FK, `cabinet_number`)
4. **`Analyses`** (`analysis_id` PK, `analysis_name` UNIQUE)
5. **`Diagnoses`** (`diagnosis_id` PK, `icd_code` UNIQUE, `diagnosis_name`)
6. **`Appointments`** (`ticket_number` PK, `appointment_date`, `patient_id` FK, `doctor_id` FK)
7. **`Appointment_Analyses`** (`ticket_number` PK/FK, `analysis_id` PK/FK, `assigned_note`)
8. **`Appointment_Diagnoses`** (`ticket_number` PK/FK, `diagnosis_id` PK/FK, `is_primary`)

---

## 5. Реализация нормализованной схемы на SQL (MS SQL Server / SSMS)

Полный скрипт сохранён в файле [`polyclinic_3nf.sql`](./polyclinic_3nf.sql).

```sql
IF DB_ID(N'PolyclinicPractice4') IS NULL
BEGIN
    CREATE DATABASE PolyclinicPractice4;
END;
GO

USE PolyclinicPractice4;
GO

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

-- 2. Справочник специальностей врачей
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

-- 5. Справочник диагнозов (МКБ-10)
CREATE TABLE dbo.Diagnoses (
    diagnosis_id INT IDENTITY(1,1) CONSTRAINT PK_Diagnoses PRIMARY KEY,
    icd_code NVARCHAR(15) NOT NULL CONSTRAINT UQ_Diagnoses_Code UNIQUE,
    diagnosis_name NVARCHAR(200) NOT NULL
);

-- 6. Талоны на приём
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

-- 7. Назначенные анализы (разрешение связи M:N)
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

-- 8. Поставленные диагнозы (разрешение связи M:N)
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
```

---

## 6. Ответы на контрольные вопросы

1. **Какие три вида аномалий возникают в ненормализованных таблицах?**
   * **Аномалия вставки** — невозможность добавить запись о независимой сущности (например, о новом враче или анализе) без создания связанного события (приёма).
   * **Аномалия обновления** — необходимость изменять дублирующиеся данные сразу во многих строках (например, номер кабинета врача), что создаёт риск рассогласования данных.
   * **Аномалия удаления** — непреднамеренная потеря справочной информации о сущности при удалении последней связанной с ней записи.

2. **В чём суть перехода от 1НФ к 2НФ?**
   Для перехода ко 2НФ таблица должна уже находиться в 1НФ, а все неключевые атрибуты должны зависеть от **всего** составного первичного ключа целиком. Атрибуты, зависящие только от части составного ключа, выносятся в отдельные таблицы.

3. **Чем 3НФ отличается от 2НФ и когда требуется НФБК?**
   Во 2НФ устраняются зависимости от части ключа, а в **3НФ** устраняются **транзитивные зависимости** между неключевыми атрибутами (когда `Ключ -> А -> Б`). Нормальная форма Бойса-Кодда (**НФБК**) является усилением 3НФ и применяется, когда в таблице есть несколько перекрывающихся потенциальных ключей и каждый детерминант обязан быть потенциальным ключом.

4. **Почему при нормализации до 3НФ иногда возрастает время выполнения сложных отчётов?**
   Потому что данные распределяются по множеству связанных справочников и таблиц фактов, из-за чего для сборки итогового отчёта СУБД приходится выполнять много операций соединения (`JOIN`). Поэтому для OLTP-систем используют 3НФ, а для тяжёлой аналитики строят денормализованные витрины DWH («Звезда»).