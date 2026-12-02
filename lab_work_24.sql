-- lab_work_24.sql
-- Практика 24. Реалізація тригерів у PostgreSQL
-- Виконано в PostgreSQL 16 на базі shelter з Практик 19-23. Результати наведено в коментарях `-- >`.

-- ======================================================================
-- ПІДГОТОВКА: очищення можливих результатів попереднього запуску
-- ======================================================================
SET client_min_messages = warning;
DROP TRIGGER IF EXISTS trg_log_status ON animals;
DROP TRIGGER IF EXISTS trg_check_age ON animals;
DROP TRIGGER IF EXISTS trg_check_age_after ON animals;
DROP FUNCTION IF EXISTS log_status_change();
DROP FUNCTION IF EXISTS check_animal_age();
DROP TABLE IF EXISTS animal_log;
DELETE FROM animals WHERE name IN ('Мілка', 'Тест');
SELECT COUNT(*) AS animals_total FROM animals;

-- РЕЗУЛЬТАТ:
-- > SET
-- > DROP TRIGGER
-- > DROP TRIGGER
-- > DROP TRIGGER
-- > DROP FUNCTION
-- > DROP FUNCTION
-- > DROP TABLE
-- > DELETE 0
-- >  animals_total 
-- > ---------------
-- >             12
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 1. Таблиця-журнал animal_log
-- ======================================================================
CREATE TABLE animal_log (
    id         INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    animal_id  INTEGER,
    action     TEXT,
    old_status TEXT,
    new_status TEXT,
    logged_at  TIMESTAMP DEFAULT now()
);

SELECT * FROM animal_log;

-- РЕЗУЛЬТАТ:
-- > CREATE TABLE
-- >  id | animal_id | action | old_status | new_status | logged_at 
-- > ----+-----------+--------+------------+------------+-----------
-- > (0 rows)

-- ======================================================================
-- ЗАВДАННЯ 2. AFTER-тригер для журналу змін (INSERT і зміна status)
-- ======================================================================
CREATE OR REPLACE FUNCTION log_status_change() RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO animal_log (animal_id, action, old_status, new_status)
        VALUES (NEW.id, 'INSERT', NULL, NEW.status);
    ELSIF TG_OP = 'UPDATE' THEN
        -- журналимо лише справжню зміну статусу (NULL-безпечне порівняння)
        IF NEW.status IS DISTINCT FROM OLD.status THEN
            INSERT INTO animal_log (animal_id, action, old_status, new_status)
            VALUES (NEW.id, 'UPDATE', OLD.status, NEW.status);
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_log_status
AFTER INSERT OR UPDATE ON animals
FOR EACH ROW
EXECUTE FUNCTION log_status_change();

-- Перевірка: жодного явного INSERT у журнал ми не пишемо
SELECT COUNT(*) AS log_before FROM animal_log;

INSERT INTO animals (name, species, age, status) VALUES ('Мілка', 'кішка', 2, 'на обліку');
UPDATE animals SET status = 'на лікуванні' WHERE name = 'Мілка';
UPDATE animals SET notes = 'щеплена' WHERE name = 'Мілка';   -- status не змінився: у журнал не потрапляє

SELECT id, animal_id, action, old_status, new_status FROM animal_log ORDER BY id;

-- РЕЗУЛЬТАТ:
-- > CREATE FUNCTION
-- > CREATE TRIGGER
-- >  log_before 
-- > ------------
-- >           0
-- > (1 row)
-- > 
-- > INSERT 0 1
-- > UPDATE 1
-- > UPDATE 1
-- >  id | animal_id | action | old_status |  new_status  
-- > ----+-----------+--------+------------+--------------
-- >   1 |        15 | INSERT |            | на обліку
-- >   2 |        15 | UPDATE | на обліку  | на лікуванні
-- > (2 rows)

-- ======================================================================
-- ЗАВДАННЯ 3. BEFORE-тригер для перевірки (вік не може бути від'ємним)
-- ======================================================================
CREATE OR REPLACE FUNCTION check_animal_age() RETURNS TRIGGER AS $$
BEGIN
    IF NEW.age < 0 THEN
        RAISE EXCEPTION 'Вік тварини не може бути від''ємним: % (тварина "%")', NEW.age, NEW.name;
    END IF;
    RETURN NEW;   -- у BEFORE-тригері RETURN NEW дозволяє операції тривати
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_check_age
BEFORE INSERT OR UPDATE ON animals
FOR EACH ROW
EXECUTE FUNCTION check_animal_age();

-- Тригери на таблиці animals:
SELECT tgname,
       CASE WHEN tgtype & 2 = 2 THEN 'BEFORE' ELSE 'AFTER' END AS timing
FROM pg_trigger
WHERE tgrelid = 'animals'::regclass AND NOT tgisinternal
ORDER BY tgname;

-- РЕЗУЛЬТАТ:
-- > CREATE FUNCTION
-- > CREATE TRIGGER
-- >      tgname     | timing 
-- > ----------------+--------
-- >  trg_check_age  | BEFORE
-- >  trg_log_status | AFTER
-- > (2 rows)

-- ======================================================================
-- ЗАВДАННЯ 4. Перевірка блокування
-- ======================================================================
SELECT COUNT(*) AS log_before FROM animal_log;

-- 4а. INSERT, що порушує умову:
INSERT INTO animals (name, species, age, status) VALUES ('Тест', 'кіт', -2, 'на обліку');
SELECT COUNT(*) AS rows_named_test FROM animals WHERE name = 'Тест';

-- 4б. UPDATE, що порушує умову:
SELECT id, name, age FROM animals WHERE name = 'Мілка';
UPDATE animals SET age = -5 WHERE name = 'Мілка';
SELECT id, name, age FROM animals WHERE name = 'Мілка';

SELECT COUNT(*) AS log_after FROM animal_log;

-- РЕЗУЛЬТАТ:
-- >  log_before 
-- > ------------
-- >           2
-- > (1 row)
-- > 
-- > ERROR:  Вік тварини не може бути від'ємним: -2 (тварина "Тест")
-- > CONTEXT:  PL/pgSQL function check_animal_age() line 4 at RAISE
-- >  rows_named_test 
-- > -----------------
-- >                0
-- > (1 row)
-- > 
-- >  id | name  | age 
-- > ----+-------+-----
-- >  15 | Мілка |   2
-- > (1 row)
-- > 
-- > ERROR:  Вік тварини не може бути від'ємним: -5 (тварина "Мілка")
-- > CONTEXT:  PL/pgSQL function check_animal_age() line 4 at RAISE
-- >  id | name  | age 
-- > ----+-------+-----
-- >  15 | Мілка |   2
-- > (1 row)
-- > 
-- >  log_after 
-- > -----------
-- >          2
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 5. Підсумкова перевірка обох тригерів разом (тварина 7 — Пушок)
-- ======================================================================
SELECT id, name, age, status FROM animals WHERE id = 7;
SELECT COUNT(*) AS log_rows_for_7 FROM animal_log WHERE animal_id = 7;

-- (1) УСПІШНА зміна: проходить BEFORE-перевірку (age = 6 >= 0) і потрапляє в журнал AFTER-тригером
UPDATE animals SET status = 'на лікуванні' WHERE id = 7;

-- (2) НЕУСПІШНА спроба: age = -1 блокується BEFORE-тригером, тож AFTER-тригер журналу не спрацьовує
UPDATE animals SET status = 'усиновлено', age = -1 WHERE id = 7;

-- Підсумковий звіт:
SELECT a.id, a.name, a.age, a.status AS current_status,
       (SELECT COUNT(*) FROM animal_log l WHERE l.animal_id = a.id) AS log_rows_for_animal
FROM animals a WHERE a.id = 7;

SELECT id, animal_id, action, old_status, new_status FROM animal_log WHERE animal_id = 7 ORDER BY id;

-- РЕЗУЛЬТАТ:
-- >  id | name  | age |  status   
-- > ----+-------+-----+-----------
-- >   7 | Пушок |   6 | на обліку
-- > (1 row)
-- > 
-- >  log_rows_for_7 
-- > ----------------
-- >               0
-- > (1 row)
-- > 
-- > UPDATE 1
-- > ERROR:  Вік тварини не може бути від'ємним: -1 (тварина "Пушок")
-- > CONTEXT:  PL/pgSQL function check_animal_age() line 4 at RAISE
-- >  id | name  | age | current_status | log_rows_for_animal 
-- > ----+-------+-----+----------------+---------------------
-- >   7 | Пушок |   6 | на лікуванні   |                   1
-- > (1 row)
-- > 
-- >  id | animal_id | action | old_status |  new_status  
-- > ----+-----------+--------+------------+--------------
-- >   3 |         7 | UPDATE | на обліку  | на лікуванні
-- > (1 row)

-- ======================================================================
-- ДОДАТКОВО (до контрольного питання 2): що, якби перевірка була AFTER-тригером?
-- ======================================================================
ALTER TABLE animals DISABLE TRIGGER trg_check_age;      -- тимчасово вимикаємо BEFORE-перевірку

CREATE TRIGGER trg_check_age_after
AFTER INSERT OR UPDATE ON animals
FOR EACH ROW
EXECUTE FUNCTION check_animal_age();

INSERT INTO animals (name, species, age, status) VALUES ('Тест', 'кіт', -3, 'на обліку');
SELECT COUNT(*) AS rows_named_test FROM animals WHERE name = 'Тест';

DROP TRIGGER trg_check_age_after ON animals;
ALTER TABLE animals ENABLE TRIGGER trg_check_age;       -- повертаємо BEFORE-перевірку
SELECT tgname, tgenabled FROM pg_trigger
WHERE tgrelid = 'animals'::regclass AND NOT tgisinternal ORDER BY tgname;

-- РЕЗУЛЬТАТ:
-- > ALTER TABLE
-- > CREATE TRIGGER
-- > ERROR:  Вік тварини не може бути від'ємним: -3 (тварина "Тест")
-- > CONTEXT:  PL/pgSQL function check_animal_age() line 4 at RAISE
-- >  rows_named_test 
-- > -----------------
-- >                0
-- > (1 row)
-- > 
-- > DROP TRIGGER
-- > ALTER TABLE
-- >      tgname     | tgenabled 
-- > ----------------+-----------
-- >  trg_check_age  | O
-- >  trg_log_status | O
-- > (2 rows)
