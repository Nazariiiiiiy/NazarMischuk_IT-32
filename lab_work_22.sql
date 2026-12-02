-- lab_work_22.sql
-- Практика 22. Створення процедур у PostgreSQL (PL/pgSQL)
-- Виконано в PostgreSQL 16 на базі shelter з Практик 19-21. Результати наведено в коментарях `-- >`.

-- ======================================================================
-- ПІДГОТОВКА: додаємо в animals колонку last_vaccination (для пари змін) і прибираємо старі процедури
-- ======================================================================
SET client_min_messages = warning;
DROP PROCEDURE IF EXISTS register_vaccination(integer, text);
DROP PROCEDURE IF EXISTS register_vaccination(integer);
DROP PROCEDURE IF EXISTS register_vaccination_ret(integer, text, integer);
DROP PROCEDURE IF EXISTS demo_fail_update(integer, text);
ALTER TABLE animals ADD COLUMN IF NOT EXISTS last_vaccination date;

-- Атомарна пара змін (за зразком Практики 14):
--   1) INSERT у фактову таблицю vaccinations
--   2) UPDATE пов'язаного рядка animals.last_vaccination
SELECT COUNT(*) AS vaccinations_total FROM vaccinations;

-- РЕЗУЛЬТАТ:
-- > SET
-- > DROP PROCEDURE
-- > DROP PROCEDURE
-- > DROP PROCEDURE
-- > DROP PROCEDURE
-- > ALTER TABLE
-- >  vaccinations_total 
-- > --------------------
-- >                   6
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 1. Процедура для атомарної пари
-- ======================================================================
CREATE PROCEDURE register_vaccination(p_animal_id INTEGER, p_vaccine TEXT)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO vaccinations (animal_id, vaccine, done_on)
    VALUES (p_animal_id, p_vaccine, CURRENT_DATE);

    UPDATE animals SET last_vaccination = CURRENT_DATE WHERE id = p_animal_id;
END;
$$;

-- Стан ДО виклику (тварина 6 — Сніжок, щеплень ще немає):
SELECT id, name, last_vaccination FROM animals WHERE id = 6;
SELECT id, animal_id, vaccine, done_on FROM vaccinations WHERE animal_id = 6;

CALL register_vaccination(6, 'сказ');

-- Стан ПІСЛЯ виклику:
SELECT id, name, last_vaccination FROM animals WHERE id = 6;
SELECT id, animal_id, vaccine, done_on FROM vaccinations WHERE animal_id = 6;

-- РЕЗУЛЬТАТ:
-- > CREATE PROCEDURE
-- >  id |  name  | last_vaccination 
-- > ----+--------+------------------
-- >   6 | Сніжок | 
-- > (1 row)
-- > 
-- >  id | animal_id | vaccine | done_on 
-- > ----+-----------+---------+---------
-- > (0 rows)
-- > 
-- > CALL
-- >  id |  name  | last_vaccination 
-- > ----+--------+------------------
-- >   6 | Сніжок | 2026-12-02
-- > (1 row)
-- > 
-- >  id | animal_id | vaccine |  done_on   
-- > ----+-----------+---------+------------
-- >   7 |         6 | сказ    | 2026-12-02
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 2. Свідомі помилки виклику
-- ======================================================================
-- 2а. Виклик через SELECT замість CALL:
SELECT register_vaccination(6, 'сказ');

-- 2б. CALL з меншою кількістю аргументів, ніж оголошено:
CALL register_vaccination(6);

-- Переконуємося, що жоден з невдалих викликів нічого не записав:
SELECT COUNT(*) AS vaccinations_for_animal_6 FROM vaccinations WHERE animal_id = 6;

-- РЕЗУЛЬТАТ:
-- > ERROR:  register_vaccination(integer, unknown) is a procedure
-- > LINE 1: SELECT register_vaccination(6, 'сказ');
-- >                ^
-- > HINT:  To call a procedure, use CALL.
-- > ERROR:  procedure register_vaccination(integer) does not exist
-- > LINE 1: CALL register_vaccination(6);
-- >              ^
-- > HINT:  No procedure matches the given name and argument types. You might need to add explicit type casts.
-- >  vaccinations_for_animal_6 
-- > ---------------------------
-- >                          1
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 3. Перевірка вхідних даних (CREATE OR REPLACE PROCEDURE)
-- ======================================================================
CREATE OR REPLACE PROCEDURE register_vaccination(p_animal_id INTEGER, p_vaccine TEXT)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_vaccine IS NULL OR trim(p_vaccine) = '' THEN
        RAISE EXCEPTION 'Назва вакцини не може бути порожньою (тварина %)', p_animal_id;
    END IF;

    IF p_animal_id IS NULL OR NOT EXISTS (SELECT 1 FROM animals WHERE id = p_animal_id) THEN
        RAISE EXCEPTION 'Тварину з id % не знайдено', p_animal_id;
    END IF;

    INSERT INTO vaccinations (animal_id, vaccine, done_on)
    VALUES (p_animal_id, p_vaccine, CURRENT_DATE);

    UPDATE animals SET last_vaccination = CURRENT_DATE WHERE id = p_animal_id;
END;
$$;

-- Стан ДО:
SELECT (SELECT COUNT(*) FROM vaccinations) AS vaccinations_cnt,
       (SELECT last_vaccination FROM animals WHERE id = 1) AS animal1_last_vacc;

-- Коректні дані -> успіх (тварина 5 — Лорд):
SELECT id, name, last_vaccination FROM animals WHERE id = 5;
CALL register_vaccination(5, 'сказ');
SELECT id, name, last_vaccination FROM animals WHERE id = 5;
SELECT (SELECT COUNT(*) FROM vaccinations) AS vaccinations_cnt_after_ok;

-- Некоректні дані -> помилка:
CALL register_vaccination(1, '');          -- порожній текст
CALL register_vaccination(1, NULL);        -- NULL замість обов'язкового значення
CALL register_vaccination(999, 'сказ');    -- неіснуюча тварина

-- Після помилок жодна з двох таблиць не змінилась:
SELECT (SELECT COUNT(*) FROM vaccinations) AS vaccinations_cnt_after_errors,
       (SELECT last_vaccination FROM animals WHERE id = 1) AS animal1_last_vacc,
       (SELECT COUNT(*) FROM vaccinations WHERE animal_id = 999) AS vacc_for_999;

-- РЕЗУЛЬТАТ:
-- > CREATE PROCEDURE
-- >  vaccinations_cnt | animal1_last_vacc 
-- > ------------------+-------------------
-- >                 7 | 
-- > (1 row)
-- > 
-- >  id | name | last_vaccination 
-- > ----+------+------------------
-- >   5 | Лорд | 
-- > (1 row)
-- > 
-- > CALL
-- >  id | name | last_vaccination 
-- > ----+------+------------------
-- >   5 | Лорд | 2026-12-02
-- > (1 row)
-- > 
-- >  vaccinations_cnt_after_ok 
-- > ---------------------------
-- >                          8
-- > (1 row)
-- > 
-- > ERROR:  Назва вакцини не може бути порожньою (тварина 1)
-- > CONTEXT:  PL/pgSQL function register_vaccination(integer,text) line 4 at RAISE
-- > ERROR:  Назва вакцини не може бути порожньою (тварина 1)
-- > CONTEXT:  PL/pgSQL function register_vaccination(integer,text) line 4 at RAISE
-- > ERROR:  Тварину з id 999 не знайдено
-- > CONTEXT:  PL/pgSQL function register_vaccination(integer,text) line 8 at RAISE
-- >  vaccinations_cnt_after_errors | animal1_last_vacc | vacc_for_999 
-- > -------------------------------+-------------------+--------------
-- >                              8 |                   |            0
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 4. OUT-параметр: процедура register_vaccination_ret
-- ======================================================================
CREATE PROCEDURE register_vaccination_ret(
    p_animal_id INTEGER,
    p_vaccine TEXT,
    OUT p_vaccination_id INTEGER
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_vaccine IS NULL OR trim(p_vaccine) = '' THEN
        RAISE EXCEPTION 'Назва вакцини не може бути порожньою (тварина %)', p_animal_id;
    END IF;

    INSERT INTO vaccinations (animal_id, vaccine, done_on)
    VALUES (p_animal_id, p_vaccine, CURRENT_DATE)
    RETURNING id INTO p_vaccination_id;

    UPDATE animals SET last_vaccination = CURRENT_DATE WHERE id = p_animal_id;
END;
$$;

CALL register_vaccination_ret(7, 'чумка', NULL);
SELECT MAX(id) AS max_id FROM vaccinations;

-- Без заповнювача для OUT-параметра процедуру не знайдено:
CALL register_vaccination_ret(7, 'чумка');

-- Режими параметрів:
\df register_vaccination*

-- РЕЗУЛЬТАТ:
-- > CREATE PROCEDURE
-- >  p_vaccination_id 
-- > ------------------
-- >                 9
-- > (1 row)
-- > 
-- >  max_id 
-- > --------
-- >       9
-- > (1 row)
-- > 
-- > ERROR:  procedure register_vaccination_ret(integer, unknown) does not exist
-- > LINE 1: CALL register_vaccination_ret(7, 'чумка');
-- >              ^
-- > HINT:  No procedure matches the given name and argument types. You might need to add explicit type casts.
-- >                                                            List of functions
-- >  Schema |           Name           | Result data type |                           Argument data types                           | Type 
-- > --------+--------------------------+------------------+-------------------------------------------------------------------------+------
-- >  public | register_vaccination     |                  | IN p_animal_id integer, IN p_vaccine text                               | proc
-- >  public | register_vaccination_ret |                  | IN p_animal_id integer, IN p_vaccine text, OUT p_vaccination_id integer | proc
-- > (2 rows)

-- ======================================================================
-- ДОДАТКОВО (до контрольного питання 2): друга зміна падає — що з першою?
-- ======================================================================
CREATE PROCEDURE demo_fail_update(p_animal_id INTEGER, p_vaccine TEXT)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO vaccinations (animal_id, vaccine, done_on)
    VALUES (p_animal_id, p_vaccine, CURRENT_DATE);                  -- крок 1 виконується

    UPDATE animals SET age = age / 0 WHERE id = p_animal_id;        -- крок 2: ділення на нуль
END;
$$;

SELECT COUNT(*) AS vaccinations_before FROM vaccinations;
CALL demo_fail_update(2, 'ДЕМО');
SELECT COUNT(*) AS vaccinations_after FROM vaccinations;
SELECT COUNT(*) AS demo_rows FROM vaccinations WHERE vaccine = 'ДЕМО';

DROP PROCEDURE demo_fail_update(INTEGER, TEXT);

-- РЕЗУЛЬТАТ:
-- > CREATE PROCEDURE
-- >  vaccinations_before 
-- > ---------------------
-- >                    9
-- > (1 row)
-- > 
-- > ERROR:  division by zero
-- > CONTEXT:  SQL statement "UPDATE animals SET age = age / 0 WHERE id = p_animal_id"
-- > PL/pgSQL function demo_fail_update(integer,text) line 6 at SQL statement
-- >  vaccinations_after 
-- > --------------------
-- >                   9
-- > (1 row)
-- > 
-- >  demo_rows 
-- > -----------
-- >          0
-- > (1 row)
-- > 
-- > DROP PROCEDURE
