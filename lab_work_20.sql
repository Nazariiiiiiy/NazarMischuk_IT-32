-- lab_work_20.sql
-- Практика 20. Створення та застосування Views у PostgreSQL
-- Виконано в PostgreSQL 16. Результати виконання наведено в коментарях `-- >`.

-- ======================================================================
-- ПІДГОТОВКА: база з Практики 19 (3 таблиці: owners, animals, vaccinations)
-- ======================================================================
DROP TABLE IF EXISTS vaccinations, animals, owners CASCADE;
CREATE TABLE owners (
    id         serial PRIMARY KEY,
    last_name  text NOT NULL,
    first_name text NOT NULL,
    phone      text
);
CREATE TABLE animals (
    id         serial PRIMARY KEY,
    name       text NOT NULL,
    species    text NOT NULL,
    age        int,
    status     text,                           -- без DEFAULT: це важливо для Завдання 3
    owner_id   int REFERENCES owners(id),
    arrived_at date DEFAULT CURRENT_DATE,
    notes      text
);
CREATE TABLE vaccinations (
    id        serial PRIMARY KEY,
    animal_id int NOT NULL REFERENCES animals(id),
    vaccine   text NOT NULL,
    done_on   date NOT NULL
);
INSERT INTO owners (last_name, first_name, phone) VALUES
 ('Коваленко','Ірина','+380501112233'),
 ('Шевчук','Андрій','+380671234567'),
 ('Мельник','Олена','+380931112200');
INSERT INTO animals (name, species, age, status, owner_id, arrived_at) VALUES
 ('Барсик','кіт',3,'на обліку',NULL,'2026-09-01'),
 ('Рекс','собака',5,'на обліку',NULL,'2026-09-10'),
 ('Мурка','кіт',2,'усиновлено',1,'2026-08-15'),
 ('Белла','собака',4,'на обліку',NULL,'2026-10-02'),
 ('Лорд','собака',7,'усиновлено',2,'2026-07-20'),
 ('Сніжок','кролик',1,'на лікуванні',NULL,'2026-11-05'),
 ('Пушок','кіт',6,'на обліку',NULL,'2026-10-20'),
 ('Гоша','папуга',2,'усиновлено',3,'2026-06-30');
INSERT INTO vaccinations (animal_id, vaccine, done_on) VALUES
 (1,'сказ','2026-09-05'),(2,'сказ','2026-09-12'),(2,'чумка','2026-09-12'),
 (4,'сказ','2026-10-05'),(7,'сказ','2026-10-25'),(3,'сказ','2026-08-20');
SELECT 'owners' AS tbl, COUNT(*) FROM owners UNION ALL
SELECT 'animals', COUNT(*) FROM animals UNION ALL
SELECT 'vaccinations', COUNT(*) FROM vaccinations;

-- РЕЗУЛЬТАТ:
-- > DROP TABLE
-- > CREATE TABLE
-- > CREATE TABLE
-- > CREATE TABLE
-- > INSERT 0 3
-- > INSERT 0 8
-- > INSERT 0 6
-- >      tbl      | count 
-- > --------------+-------
-- >  owners       |     3
-- >  animals      |     8
-- >  vaccinations |     6
-- > (3 rows)

-- ======================================================================
-- ЗАВДАННЯ 1. Подання-фільтр: тварини, які зараз на обліку
-- ======================================================================
CREATE VIEW animals_active AS
SELECT id, name, species, age
FROM animals
WHERE status = 'на обліку';

SELECT * FROM animals_active;

-- РЕЗУЛЬТАТ:
-- > CREATE VIEW
-- >  id |  name  | species | age 
-- > ----+--------+---------+-----
-- >   1 | Барсик | кіт     |   3
-- >   2 | Рекс   | собака  |   5
-- >   4 | Белла  | собака  |   4
-- >   7 | Пушок  | кіт     |   6
-- > (4 rows)

-- ======================================================================
-- ЗАВДАННЯ 2. Подання завжди актуальне (SELECT до і після INSERT у базову таблицю)
-- ======================================================================
SELECT COUNT(*) AS before_insert FROM animals_active;
INSERT INTO animals (name, species, age, status) VALUES ('Джек', 'собака', 1, 'на обліку');
SELECT COUNT(*) AS after_insert FROM animals_active;
SELECT * FROM animals_active WHERE name = 'Джек';

-- РЕЗУЛЬТАТ:
-- >  before_insert 
-- > ---------------
-- >              4
-- > (1 row)
-- > 
-- > INSERT 0 1
-- >  after_insert 
-- > --------------
-- >             5
-- > (1 row)
-- > 
-- >  id | name | species | age 
-- > ----+------+---------+-----
-- >   9 | Джек | собака  |   1
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 3. INSERT прямо через просте подання (без status у SELECT подання)
-- ======================================================================
INSERT INTO animals_active (name, species, age) VALUES ('Тузик', 'собака', 2);

-- що потрапило в базову таблицю:
SELECT id, name, species, age, status, owner_id, arrived_at, notes
FROM animals WHERE name = 'Тузик';

-- а що бачить подання:
SELECT * FROM animals_active WHERE name = 'Тузик';

-- РЕЗУЛЬТАТ:
-- > INSERT 0 1
-- >  id | name  | species | age | status | owner_id | arrived_at | notes 
-- > ----+-------+---------+-----+--------+----------+------------+-------
-- >  10 | Тузик | собака  |   2 |        |          | 2026-12-02 | 
-- > (1 row)
-- > 
-- >  id | name | species | age 
-- > ----+------+---------+-----
-- > (0 rows)

-- ======================================================================
-- ЗАВДАННЯ 4. MATERIALIZED VIEW і REFRESH
-- ======================================================================
CREATE MATERIALIZED VIEW animals_active_mat AS
SELECT id, name, species, age
FROM animals
WHERE status = 'на обліку';

SELECT 'ДО INSERT' AS moment,
       (SELECT COUNT(*) FROM animals_active)     AS view_count,
       (SELECT COUNT(*) FROM animals_active_mat) AS mat_count;

INSERT INTO animals (name, species, age, status) VALUES ('Рудий', 'кіт', 1, 'на обліку');

SELECT 'ПІСЛЯ INSERT, ДО REFRESH' AS moment,
       (SELECT COUNT(*) FROM animals_active)     AS view_count,
       (SELECT COUNT(*) FROM animals_active_mat) AS mat_count;

REFRESH MATERIALIZED VIEW animals_active_mat;

SELECT 'ПІСЛЯ REFRESH' AS moment,
       (SELECT COUNT(*) FROM animals_active)     AS view_count,
       (SELECT COUNT(*) FROM animals_active_mat) AS mat_count;

-- РЕЗУЛЬТАТ:
-- > SELECT 5
-- >   moment   | view_count | mat_count 
-- > -----------+------------+-----------
-- >  ДО INSERT |          5 |         5
-- > (1 row)
-- > 
-- > INSERT 0 1
-- >           moment          | view_count | mat_count 
-- > --------------------------+------------+-----------
-- >  ПІСЛЯ INSERT, ДО REFRESH |          6 |         5
-- > (1 row)
-- > 
-- > REFRESH MATERIALIZED VIEW
-- >     moment     | view_count | mat_count 
-- > ---------------+------------+-----------
-- >  ПІСЛЯ REFRESH |          6 |         6
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 5. CREATE OR REPLACE VIEW (нова колонка status лише в кінці списку)
-- ======================================================================
CREATE OR REPLACE VIEW animals_active AS
SELECT id, name, species, age, status
FROM animals
WHERE status = 'на обліку';

SELECT * FROM animals_active;

-- РЕЗУЛЬТАТ:
-- > CREATE VIEW
-- >  id |  name  | species | age |  status   
-- > ----+--------+---------+-----+-----------
-- >   1 | Барсик | кіт     |   3 | на обліку
-- >   2 | Рекс   | собака  |   5 | на обліку
-- >   4 | Белла  | собака  |   4 | на обліку
-- >   7 | Пушок  | кіт     |   6 | на обліку
-- >   9 | Джек   | собака  |   1 | на обліку
-- >  11 | Рудий  | кіт     |   1 | на обліку
-- > (6 rows)

-- ======================================================================
-- ЗАВДАННЯ 6а. Подання з JOIN: INSERT не дозволений
-- ======================================================================
CREATE VIEW animals_with_owners AS
SELECT a.id, a.name, a.species, o.last_name AS owner_last_name
FROM animals a
JOIN owners o ON o.id = a.owner_id;

SELECT * FROM animals_with_owners;

INSERT INTO animals_with_owners (name, species, owner_last_name) VALUES ('Бобік', 'собака', 'Шевчук');

-- РЕЗУЛЬТАТ:
-- > CREATE VIEW
-- >  id | name  | species | owner_last_name 
-- > ----+-------+---------+-----------------
-- >   3 | Мурка | кіт     | Коваленко
-- >   5 | Лорд  | собака  | Шевчук
-- >   8 | Гоша  | папуга  | Мельник
-- > (3 rows)
-- > 
-- > ERROR:  cannot insert into view "animals_with_owners"
-- > DETAIL:  Views that do not select from a single table or view are not automatically updatable.
-- > HINT:  To enable inserting into the view, provide an INSTEAD OF INSERT trigger or an unconditional ON INSERT DO INSTEAD rule.

-- ======================================================================
-- ЗАВДАННЯ 6б. WITH CHECK OPTION
-- ======================================================================
CREATE OR REPLACE VIEW animals_active AS
SELECT id, name, species, age, status
FROM animals
WHERE status = 'на обліку'
WITH CHECK OPTION;

-- (1) рядок, що відповідає WHERE -> проходить
INSERT INTO animals_active (name, species, age, status) VALUES ('Ніка', 'кішка', 1, 'на обліку');

-- (2) рядок, що НЕ відповідає WHERE -> відхиляється
INSERT INTO animals_active (name, species, age, status) VALUES ('Грім', 'собака', 3, 'усиновлено');

-- перевірка: Ніка є, Грім відсутній у базовій таблиці
SELECT id, name, status FROM animals WHERE name IN ('Ніка','Грім');

-- РЕЗУЛЬТАТ:
-- > CREATE VIEW
-- > INSERT 0 1
-- > ERROR:  new row violates check option for view "animals_active"
-- > DETAIL:  Failing row contains (13, Грім, собака, 3, усиновлено, null, 2026-12-02, null).
-- >  id | name |  status   
-- > ----+------+-----------
-- >  12 | Ніка | на обліку
-- > (1 row)
