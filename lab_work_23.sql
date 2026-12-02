-- lab_work_23.sql
-- Практика 23. Транзакції та обробка помилок у процедурах PostgreSQL
-- Виконано в PostgreSQL 16 на базі shelter з Практик 19-22. Результати наведено в коментарях `-- >`.
-- Бізнес-операція (власна, бо в таблиці варіантів її немає): усиновлення тварини.

-- ======================================================================
-- ПІДГОТОВКА: таблиця adoptions (факти усиновлень), резервна копія віку тварин, очищення
-- ======================================================================
SET client_min_messages = warning;
DROP PROCEDURE IF EXISTS adopt_animal(integer, integer);
DROP PROCEDURE IF EXISTS bump_animal_age(integer, integer);
DROP TABLE IF EXISTS adoptions;
CREATE TABLE adoptions (
    id         serial PRIMARY KEY,
    animal_id  integer NOT NULL REFERENCES animals(id),
    owner_id   integer NOT NULL REFERENCES owners(id),
    adopted_on date NOT NULL
);
DROP TABLE IF EXISTS animals_age_backup;
CREATE TABLE animals_age_backup AS SELECT id, age FROM animals;   -- для Завдань 3-5

SELECT id, name, status, owner_id FROM animals WHERE id IN (2, 3, 4) ORDER BY id;

-- РЕЗУЛЬТАТ:
-- > SET
-- > DROP PROCEDURE
-- > DROP PROCEDURE
-- > DROP TABLE
-- > CREATE TABLE
-- > DROP TABLE
-- > SELECT 12
-- >  id | name  |   status   | owner_id 
-- > ----+-------+------------+----------
-- >   2 | Рекс  | на обліку  |         
-- >   3 | Мурка | усиновлено |        1
-- >   4 | Белла | на обліку  |         
-- > (3 rows)

-- ======================================================================
-- ЗАВДАННЯ 1. adopt_animal: перевірки -> зміни -> RAISE NOTICE
-- ======================================================================
CREATE OR REPLACE PROCEDURE adopt_animal(p_animal_id INTEGER, p_owner_id INTEGER)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status TEXT;
BEGIN
    IF p_animal_id IS NULL OR p_owner_id IS NULL THEN
        RAISE EXCEPTION 'Потрібно вказати і тварину, і власника (отримано: тварина %, власник %)',
            p_animal_id, p_owner_id;
    END IF;

    SELECT status INTO v_status FROM animals WHERE id = p_animal_id FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Тварину з id % не існує', p_animal_id;
    END IF;

    IF v_status IS DISTINCT FROM 'на обліку' THEN
        RAISE EXCEPTION 'Тварину % не можна усиновити: її статус «%», потрібен «на обліку»',
            p_animal_id, COALESCE(v_status, 'не вказано');
    END IF;

    INSERT INTO adoptions (animal_id, owner_id, adopted_on)
    VALUES (p_animal_id, p_owner_id, CURRENT_DATE);

    UPDATE animals SET status = 'усиновлено', owner_id = p_owner_id WHERE id = p_animal_id;

    RAISE NOTICE 'Тварину % усиновлено власником %', p_animal_id, p_owner_id;
END;
$$;

-- Успішний виклик (тварина 2 — Рекс, 'на обліку'; власник 1):
SELECT id, name, status, owner_id FROM animals WHERE id = 2;
CALL adopt_animal(2, 1);
SELECT id, name, status, owner_id FROM animals WHERE id = 2;
SELECT id, animal_id, owner_id, adopted_on FROM adoptions;

-- Невдалий виклик 1: тварина 3 (Мурка) уже усиновлена -> порушено правило статусу
SELECT (SELECT COUNT(*) FROM adoptions) AS adoptions_cnt,
       (SELECT status FROM animals WHERE id = 3) AS animal3_status,
       (SELECT owner_id FROM animals WHERE id = 3) AS animal3_owner;
CALL adopt_animal(3, 2);
SELECT (SELECT COUNT(*) FROM adoptions) AS adoptions_cnt,
       (SELECT status FROM animals WHERE id = 3) AS animal3_status,
       (SELECT owner_id FROM animals WHERE id = 3) AS animal3_owner;

-- Невдалий виклик 2: неіснуюча тварина
CALL adopt_animal(999, 2);
SELECT COUNT(*) AS adoptions_cnt, (SELECT COUNT(*) FROM animals WHERE id = 999) AS animal999 FROM adoptions;

-- Невдалий виклик 3: NULL замість власника
SELECT (SELECT COUNT(*) FROM adoptions) AS adoptions_cnt,
       (SELECT status FROM animals WHERE id = 4) AS animal4_status,
       (SELECT owner_id FROM animals WHERE id = 4) AS animal4_owner;
CALL adopt_animal(4, NULL);
SELECT (SELECT COUNT(*) FROM adoptions) AS adoptions_cnt,
       (SELECT status FROM animals WHERE id = 4) AS animal4_status,
       (SELECT owner_id FROM animals WHERE id = 4) AS animal4_owner;

-- РЕЗУЛЬТАТ:
-- > CREATE PROCEDURE
-- >  id | name |  status   | owner_id 
-- > ----+------+-----------+----------
-- >   2 | Рекс | на обліку |         
-- > (1 row)
-- > 
-- > NOTICE:  Тварину 2 усиновлено власником 1
-- > CALL
-- >  id | name |   status   | owner_id 
-- > ----+------+------------+----------
-- >   2 | Рекс | усиновлено |        1
-- > (1 row)
-- > 
-- >  id | animal_id | owner_id | adopted_on 
-- > ----+-----------+----------+------------
-- >   1 |         2 |        1 | 2026-12-02
-- > (1 row)
-- > 
-- >  adoptions_cnt | animal3_status | animal3_owner 
-- > ---------------+----------------+---------------
-- >              1 | усиновлено     |             1
-- > (1 row)
-- > 
-- > ERROR:  Тварину 3 не можна усиновити: її статус «усиновлено», потрібен «на обліку»
-- > CONTEXT:  PL/pgSQL function adopt_animal(integer,integer) line 17 at RAISE
-- >  adoptions_cnt | animal3_status | animal3_owner 
-- > ---------------+----------------+---------------
-- >              1 | усиновлено     |             1
-- > (1 row)
-- > 
-- > ERROR:  Тварину з id 999 не існує
-- > CONTEXT:  PL/pgSQL function adopt_animal(integer,integer) line 13 at RAISE
-- >  adoptions_cnt | animal999 
-- > ---------------+-----------
-- >              1 |         0
-- > (1 row)
-- > 
-- >  adoptions_cnt | animal4_status | animal4_owner 
-- > ---------------+----------------+---------------
-- >              1 | на обліку      |              
-- > (1 row)
-- > 
-- > ERROR:  Потрібно вказати і тварину, і власника (отримано: тварина 4, власник <NULL>)
-- > CONTEXT:  PL/pgSQL function adopt_animal(integer,integer) line 6 at RAISE
-- >  adoptions_cnt | animal4_status | animal4_owner 
-- > ---------------+----------------+---------------
-- >              1 | на обліку      |              
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 2а. Системна помилка зовнішнього ключа (власник 99 не існує, процедура його не перевіряє)
-- ======================================================================
CALL adopt_animal(4, 99);
SELECT (SELECT COUNT(*) FROM adoptions) AS adoptions_cnt,
       (SELECT status FROM animals WHERE id = 4) AS animal4_status,
       (SELECT owner_id FROM animals WHERE id = 4) AS animal4_owner;

-- РЕЗУЛЬТАТ:
-- > ERROR:  insert or update on table "adoptions" violates foreign key constraint "adoptions_owner_id_fkey"
-- > DETAIL:  Key (owner_id)=(99) is not present in table "owners".
-- > CONTEXT:  SQL statement "INSERT INTO adoptions (animal_id, owner_id, adopted_on)
-- >     VALUES (p_animal_id, p_owner_id, CURRENT_DATE)"
-- > PL/pgSQL function adopt_animal(integer,integer) line 21 at SQL statement
-- >  adoptions_cnt | animal4_status | animal4_owner 
-- > ---------------+----------------+---------------
-- >              1 | на обліку      |              
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 2б. Той самий виклик після обгортання INSERT у блок EXCEPTION
-- ======================================================================
CREATE OR REPLACE PROCEDURE adopt_animal(p_animal_id INTEGER, p_owner_id INTEGER)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status TEXT;
BEGIN
    IF p_animal_id IS NULL OR p_owner_id IS NULL THEN
        RAISE EXCEPTION 'Потрібно вказати і тварину, і власника (отримано: тварина %, власник %)',
            p_animal_id, p_owner_id;
    END IF;

    SELECT status INTO v_status FROM animals WHERE id = p_animal_id FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Тварину з id % не існує', p_animal_id;
    END IF;

    IF v_status IS DISTINCT FROM 'на обліку' THEN
        RAISE EXCEPTION 'Тварину % не можна усиновити: її статус «%», потрібен «на обліку»',
            p_animal_id, COALESCE(v_status, 'не вказано');
    END IF;

    BEGIN
        INSERT INTO adoptions (animal_id, owner_id, adopted_on)
        VALUES (p_animal_id, p_owner_id, CURRENT_DATE);
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE EXCEPTION 'Власника з id % не існує', p_owner_id;
    END;

    UPDATE animals SET status = 'усиновлено', owner_id = p_owner_id WHERE id = p_animal_id;

    RAISE NOTICE 'Тварину % усиновлено власником %', p_animal_id, p_owner_id;
END;
$$;

CALL adopt_animal(4, 99);
SELECT (SELECT COUNT(*) FROM adoptions) AS adoptions_cnt,
       (SELECT status FROM animals WHERE id = 4) AS animal4_status,
       (SELECT owner_id FROM animals WHERE id = 4) AS animal4_owner;

-- РЕЗУЛЬТАТ:
-- > CREATE PROCEDURE
-- > ERROR:  Власника з id 99 не існує
-- > CONTEXT:  PL/pgSQL function adopt_animal(integer,integer) line 26 at RAISE
-- >  adoptions_cnt | animal4_status | animal4_owner 
-- > ---------------+----------------+---------------
-- >              1 | на обліку      |              
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 3. Порційна обробка з COMMIT: bump_animal_age(p_delta, p_max)
-- ======================================================================
CREATE OR REPLACE PROCEDURE bump_animal_age(p_delta INTEGER, p_max INTEGER)
LANGUAGE plpgsql
AS $$
DECLARE
    r RECORD;
    v_new INTEGER;
BEGIN
    FOR r IN SELECT id, age FROM animals ORDER BY id LOOP
        v_new := r.age + p_delta;
        IF v_new > p_max THEN
            RAISE EXCEPTION 'Вік тварини % перевищив би межу: %', r.id, v_new;
        END IF;
        UPDATE animals SET age = v_new WHERE id = r.id;
        COMMIT;
    END LOOP;
END;
$$;

-- Значення ДО виклику:
SELECT id, name, age FROM animals ORDER BY id;

-- Збільшуємо вік на 1, межа 6: помилка має статися на тварині з id 5 (Лорд, 7 -> 8)
CALL bump_animal_age(1, 6);

-- Значення ПІСЛЯ виклику:
SELECT id, name, age FROM animals ORDER BY id;

-- Повертаємо початкові значення з резервної копії:
UPDATE animals a SET age = b.age FROM animals_age_backup b WHERE a.id = b.id;
SELECT COUNT(*) AS rows_different_from_backup
FROM animals a JOIN animals_age_backup b ON a.id = b.id WHERE a.age IS DISTINCT FROM b.age;

-- РЕЗУЛЬТАТ:
-- > CREATE PROCEDURE
-- >  id |  name  | age 
-- > ----+--------+-----
-- >   1 | Барсик |   3
-- >   2 | Рекс   |   5
-- >   3 | Мурка  |   2
-- >   4 | Белла  |   4
-- >   5 | Лорд   |   7
-- >   6 | Сніжок |   1
-- >   7 | Пушок  |   6
-- >   8 | Гоша   |   2
-- >   9 | Джек   |   1
-- >  10 | Тузик  |   2
-- >  11 | Рудий  |   1
-- >  12 | Ніка   |   1
-- > (12 rows)
-- > 
-- > ERROR:  Вік тварини 5 перевищив би межу: 8
-- > CONTEXT:  PL/pgSQL function bump_animal_age(integer,integer) line 9 at RAISE
-- >  id |  name  | age 
-- > ----+--------+-----
-- >   1 | Барсик |   4
-- >   2 | Рекс   |   6
-- >   3 | Мурка  |   3
-- >   4 | Белла  |   5
-- >   5 | Лорд   |   7
-- >   6 | Сніжок |   1
-- >   7 | Пушок  |   6
-- >   8 | Гоша   |   2
-- >   9 | Джек   |   1
-- >  10 | Тузик  |   2
-- >  11 | Рудий  |   1
-- >  12 | Ніка   |   1
-- > (12 rows)
-- > 
-- > UPDATE 12
-- >  rows_different_from_backup 
-- > ----------------------------
-- >                           0
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 4а. CALL усередині явної транзакції BEGIN ... ROLLBACK
-- ======================================================================
BEGIN;
CALL bump_animal_age(1, 1000);
ROLLBACK;

SELECT COUNT(*) AS rows_different_from_backup
FROM animals a JOIN animals_age_backup b ON a.id = b.id WHERE a.age IS DISTINCT FROM b.age;

-- РЕЗУЛЬТАТ:
-- > BEGIN
-- > ERROR:  invalid transaction termination
-- > CONTEXT:  PL/pgSQL function bump_animal_age(integer,integer) line 12 at COMMIT
-- > ROLLBACK
-- >  rows_different_from_backup 
-- > ----------------------------
-- >                           0
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 4б. Тимчасовий COMMIT усередині блоку з EXCEPTION у adopt_animal
-- ======================================================================
CREATE OR REPLACE PROCEDURE adopt_animal(p_animal_id INTEGER, p_owner_id INTEGER)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status TEXT;
BEGIN
    IF p_animal_id IS NULL OR p_owner_id IS NULL THEN
        RAISE EXCEPTION 'Потрібно вказати і тварину, і власника (отримано: тварина %, власник %)',
            p_animal_id, p_owner_id;
    END IF;

    SELECT status INTO v_status FROM animals WHERE id = p_animal_id FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Тварину з id % не існує', p_animal_id;
    END IF;

    IF v_status IS DISTINCT FROM 'на обліку' THEN
        RAISE EXCEPTION 'Тварину % не можна усиновити: її статус «%», потрібен «на обліку»',
            p_animal_id, COALESCE(v_status, 'не вказано');
    END IF;

    BEGIN
        INSERT INTO adoptions (animal_id, owner_id, adopted_on)
        VALUES (p_animal_id, p_owner_id, CURRENT_DATE);
        COMMIT;   -- ТИМЧАСОВО: COMMIT усередині блоку з EXCEPTION
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE EXCEPTION 'Власника з id % не існує', p_owner_id;
    END;

    UPDATE animals SET status = 'усиновлено', owner_id = p_owner_id WHERE id = p_animal_id;

    RAISE NOTICE 'Тварину % усиновлено власником %', p_animal_id, p_owner_id;
END;
$$;

-- Виклик з коректними даними (тварина 4 — Белла, власник 2 існує):
CALL adopt_animal(4, 2);
SELECT (SELECT COUNT(*) FROM adoptions) AS adoptions_cnt,
       (SELECT status FROM animals WHERE id = 4) AS animal4_status,
       (SELECT owner_id FROM animals WHERE id = 4) AS animal4_owner;

-- РЕЗУЛЬТАТ:
-- > CREATE PROCEDURE
-- > ERROR:  cannot commit while a subtransaction is active
-- > CONTEXT:  PL/pgSQL function adopt_animal(integer,integer) line 24 at COMMIT
-- >  adoptions_cnt | animal4_status | animal4_owner 
-- > ---------------+----------------+---------------
-- >              1 | на обліку      |              
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 4б (продовження). Повертаємо процедуру до робочого стану (V2) і перевіряємо
-- ======================================================================
CREATE OR REPLACE PROCEDURE adopt_animal(p_animal_id INTEGER, p_owner_id INTEGER)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status TEXT;
BEGIN
    IF p_animal_id IS NULL OR p_owner_id IS NULL THEN
        RAISE EXCEPTION 'Потрібно вказати і тварину, і власника (отримано: тварина %, власник %)',
            p_animal_id, p_owner_id;
    END IF;

    SELECT status INTO v_status FROM animals WHERE id = p_animal_id FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Тварину з id % не існує', p_animal_id;
    END IF;

    IF v_status IS DISTINCT FROM 'на обліку' THEN
        RAISE EXCEPTION 'Тварину % не можна усиновити: її статус «%», потрібен «на обліку»',
            p_animal_id, COALESCE(v_status, 'не вказано');
    END IF;

    BEGIN
        INSERT INTO adoptions (animal_id, owner_id, adopted_on)
        VALUES (p_animal_id, p_owner_id, CURRENT_DATE);
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE EXCEPTION 'Власника з id % не існує', p_owner_id;
    END;

    UPDATE animals SET status = 'усиновлено', owner_id = p_owner_id WHERE id = p_animal_id;

    RAISE NOTICE 'Тварину % усиновлено власником %', p_animal_id, p_owner_id;
END;
$$;

CALL adopt_animal(4, 2);
SELECT (SELECT COUNT(*) FROM adoptions) AS adoptions_cnt,
       (SELECT status FROM animals WHERE id = 4) AS animal4_status,
       (SELECT owner_id FROM animals WHERE id = 4) AS animal4_owner;

-- РЕЗУЛЬТАТ:
-- > CREATE PROCEDURE
-- > NOTICE:  Тварину 4 усиновлено власником 2
-- > CALL
-- >  adoptions_cnt | animal4_status | animal4_owner 
-- > ---------------+----------------+---------------
-- >              2 | усиновлено     |             2
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 5. Без COMMIT у циклі: все або нічого
-- ======================================================================
CREATE OR REPLACE PROCEDURE bump_animal_age(p_delta INTEGER, p_max INTEGER)
LANGUAGE plpgsql
AS $$
DECLARE
    r RECORD;
    v_new INTEGER;
BEGIN
    FOR r IN SELECT id, age FROM animals ORDER BY id LOOP
        v_new := r.age + p_delta;
        IF v_new > p_max THEN
            RAISE EXCEPTION 'Вік тварини % перевищив би межу: %', r.id, v_new;
        END IF;
        UPDATE animals SET age = v_new WHERE id = r.id;
    END LOOP;
END;
$$;

-- Значення ДО (після відновлення з резервної копії, як у Завданні 3):
SELECT id, name, age FROM animals ORDER BY id;

CALL bump_animal_age(1, 6);

-- Значення ПІСЛЯ — порівняйте з Завданням 3:
SELECT id, name, age FROM animals ORDER BY id;

SELECT COUNT(*) AS rows_different_from_backup
FROM animals a JOIN animals_age_backup b ON a.id = b.id WHERE a.age IS DISTINCT FROM b.age;

-- РЕЗУЛЬТАТ:
-- > CREATE PROCEDURE
-- >  id |  name  | age 
-- > ----+--------+-----
-- >   1 | Барсик |   3
-- >   2 | Рекс   |   5
-- >   3 | Мурка  |   2
-- >   4 | Белла  |   4
-- >   5 | Лорд   |   7
-- >   6 | Сніжок |   1
-- >   7 | Пушок  |   6
-- >   8 | Гоша   |   2
-- >   9 | Джек   |   1
-- >  10 | Тузик  |   2
-- >  11 | Рудий  |   1
-- >  12 | Ніка   |   1
-- > (12 rows)
-- > 
-- > ERROR:  Вік тварини 5 перевищив би межу: 8
-- > CONTEXT:  PL/pgSQL function bump_animal_age(integer,integer) line 9 at RAISE
-- >  id |  name  | age 
-- > ----+--------+-----
-- >   1 | Барсик |   3
-- >   2 | Рекс   |   5
-- >   3 | Мурка  |   2
-- >   4 | Белла  |   4
-- >   5 | Лорд   |   7
-- >   6 | Сніжок |   1
-- >   7 | Пушок  |   6
-- >   8 | Гоша   |   2
-- >   9 | Джек   |   1
-- >  10 | Тузик  |   2
-- >  11 | Рудий  |   1
-- >  12 | Ніка   |   1
-- > (12 rows)
-- > 
-- >  rows_different_from_backup 
-- > ----------------------------
-- >                           0
-- > (1 row)
