-- lab_work_21.sql
-- Практика 21. Написання функцій у PostgreSQL (PL/pgSQL)
-- Виконано в PostgreSQL 16 на базі shelter з Практики 19/20. Результати наведено в коментарях `-- >`.

-- ======================================================================
-- ПІДГОТОВКА: очищення можливих результатів попереднього запуску
-- ======================================================================
DROP FUNCTION IF EXISTS age_in_months(integer);
DROP FUNCTION IF EXISTS age_category(integer);
DROP FUNCTION IF EXISTS age_category_naive(integer);
DROP FUNCTION IF EXISTS animals_by_species(text);
DROP FUNCTION IF EXISTS bad_commit();
DROP FUNCTION IF EXISTS species_summary();
DROP FUNCTION IF EXISTS species_summary_bigint();
DROP FUNCTION IF EXISTS species_summary_real();
DROP FUNCTION IF EXISTS species_summary_num();
DROP FUNCTION IF EXISTS species_summary_varchar();
DROP INDEX IF EXISTS idx_animals_age;
DROP INDEX IF EXISTS idx_animals_age_cat;

-- РЕЗУЛЬТАТ:
-- > NOTICE:  function age_in_months(pg_catalog.int4) does not exist, skipping
-- > DROP FUNCTION
-- > NOTICE:  function age_category(pg_catalog.int4) does not exist, skipping
-- > DROP FUNCTION
-- > NOTICE:  function age_category_naive(pg_catalog.int4) does not exist, skipping
-- > DROP FUNCTION
-- > NOTICE:  function animals_by_species(text) does not exist, skipping
-- > DROP FUNCTION
-- > NOTICE:  function bad_commit() does not exist, skipping
-- > DROP FUNCTION
-- > NOTICE:  function species_summary() does not exist, skipping
-- > DROP FUNCTION
-- > NOTICE:  function species_summary_bigint() does not exist, skipping
-- > DROP FUNCTION
-- > NOTICE:  function species_summary_real() does not exist, skipping
-- > DROP FUNCTION
-- > NOTICE:  function species_summary_num() does not exist, skipping
-- > DROP FUNCTION
-- > NOTICE:  function species_summary_varchar() does not exist, skipping
-- > DROP FUNCTION
-- > NOTICE:  index "idx_animals_age" does not exist, skipping
-- > DROP INDEX
-- > NOTICE:  index "idx_animals_age_cat" does not exist, skipping
-- > DROP INDEX

-- ======================================================================
-- ЗАВДАННЯ 1. Скалярна функція з обчисленням: вік у місяцях
-- ======================================================================
CREATE OR REPLACE FUNCTION age_in_months(age_years INTEGER)
RETURNS INTEGER AS $$
BEGIN
    RETURN age_years * 12;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

SELECT id, name, age, age_in_months(age) AS age_months
FROM animals
ORDER BY id;

-- РЕЗУЛЬТАТ:
-- > CREATE FUNCTION
-- >  id |  name  | age | age_months 
-- > ----+--------+-----+------------
-- >   1 | Барсик |   3 |         36
-- >   2 | Рекс   |   5 |         60
-- >   3 | Мурка  |   2 |         24
-- >   4 | Белла  |   4 |         48
-- >   5 | Лорд   |   7 |         84
-- >   6 | Сніжок |   1 |         12
-- >   7 | Пушок  |   6 |         72
-- >   8 | Гоша   |   2 |         24
-- >   9 | Джек   |   1 |         12
-- >  10 | Тузик  |   2 |         24
-- >  11 | Рудий  |   1 |         12
-- >  12 | Ніка   |   1 |         12
-- > (12 rows)

-- ======================================================================
-- ЗАВДАННЯ 2. Скалярна функція з IF/ELSIF/ELSE: вікова категорія
-- ======================================================================
-- Спочатку наївна версія без перевірки NULL (щоб побачити проблему):
CREATE OR REPLACE FUNCTION age_category_naive(age_years INTEGER)
RETURNS TEXT AS $$
BEGIN
    IF age_years < 1 THEN
        RETURN 'малюк';
    ELSIF age_years < 7 THEN
        RETURN 'дорослий';
    ELSE
        RETURN 'старший';
    END IF;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- Остаточна версія: NULL обробляється явно
CREATE OR REPLACE FUNCTION age_category(age_years INTEGER)
RETURNS TEXT AS $$
BEGIN
    IF age_years IS NULL THEN
        RETURN 'невідомо';
    ELSIF age_years < 1 THEN
        RETURN 'малюк';
    ELSIF age_years < 7 THEN
        RETURN 'дорослий';
    ELSE
        RETURN 'старший';
    END IF;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- Перевірка на реальних даних:
SELECT name, age, age_category(age) AS category FROM animals ORDER BY age, id;

-- Перевірка меж і NULL (0, 1, 6, 7, NULL, а також від'ємне значення):
SELECT v AS age,
       age_category_naive(v) AS naive,
       age_category(v)       AS fixed
FROM (VALUES (-1), (0), (1), (6), (7), (NULL)) AS t(v);

-- РЕЗУЛЬТАТ:
-- > CREATE FUNCTION
-- > CREATE FUNCTION
-- >   name  | age | category 
-- > --------+-----+----------
-- >  Сніжок |   1 | дорослий
-- >  Джек   |   1 | дорослий
-- >  Рудий  |   1 | дорослий
-- >  Ніка   |   1 | дорослий
-- >  Мурка  |   2 | дорослий
-- >  Гоша   |   2 | дорослий
-- >  Тузик  |   2 | дорослий
-- >  Барсик |   3 | дорослий
-- >  Белла  |   4 | дорослий
-- >  Рекс   |   5 | дорослий
-- >  Пушок  |   6 | дорослий
-- >  Лорд   |   7 | старший
-- > (12 rows)
-- > 
-- >  age |  naive   |  fixed   
-- > -----+----------+----------
-- >   -1 | малюк    | малюк
-- >    0 | малюк    | малюк
-- >    1 | дорослий | дорослий
-- >    6 | дорослий | дорослий
-- >    7 | старший  | старший
-- >      | старший  | невідомо
-- > (6 rows)

-- ======================================================================
-- ЗАВДАННЯ 3. Функція, що повертає таблицю (RETURNS TABLE + RETURN QUERY)
-- ======================================================================
CREATE OR REPLACE FUNCTION animals_by_species(p_species TEXT)
RETURNS TABLE(id INTEGER, name TEXT, age INTEGER) AS $$
BEGIN
    RETURN QUERY
    SELECT a.id, a.name, a.age FROM animals a WHERE a.species = p_species;
END;
$$ LANGUAGE plpgsql;

SELECT * FROM animals_by_species('кіт');

-- те саме прямим запитом:
SELECT id, name, age FROM animals WHERE species = 'кіт';

-- перевірка збігу: різниця в обидва боки має бути порожньою
SELECT * FROM animals_by_species('кіт')
EXCEPT
SELECT id, name, age FROM animals WHERE species = 'кіт';

SELECT id, name, age FROM animals WHERE species = 'кіт'
EXCEPT
SELECT * FROM animals_by_species('кіт');

-- інше значення параметра і неіснуюче:
SELECT * FROM animals_by_species('собака');
SELECT * FROM animals_by_species('дракон');

-- РЕЗУЛЬТАТ:
-- > CREATE FUNCTION
-- >  id |  name  | age 
-- > ----+--------+-----
-- >   1 | Барсик |   3
-- >   3 | Мурка  |   2
-- >   7 | Пушок  |   6
-- >  11 | Рудий  |   1
-- > (4 rows)
-- > 
-- >  id |  name  | age 
-- > ----+--------+-----
-- >   1 | Барсик |   3
-- >   3 | Мурка  |   2
-- >   7 | Пушок  |   6
-- >  11 | Рудий  |   1
-- > (4 rows)
-- > 
-- >  id | name | age 
-- > ----+------+-----
-- > (0 rows)
-- > 
-- >  id | name | age 
-- > ----+------+-----
-- > (0 rows)
-- > 
-- >  id | name  | age 
-- > ----+-------+-----
-- >   2 | Рекс  |   5
-- >   4 | Белла |   4
-- >   5 | Лорд  |   7
-- >   9 | Джек  |   1
-- >  10 | Тузик |   2
-- > (5 rows)
-- > 
-- >  id | name | age 
-- > ----+------+-----
-- > (0 rows)

-- ======================================================================
-- ЗАВДАННЯ 4. Свідома помилка: COMMIT усередині функції
-- ======================================================================
CREATE OR REPLACE FUNCTION bad_commit()
RETURNS VOID AS $$
BEGIN
    INSERT INTO animals (name, species, age, status) VALUES ('Тест-COMMIT', 'кіт', 1, 'на обліку');
    COMMIT;
END;
$$ LANGUAGE plpgsql;

-- CREATE FUNCTION пройшов успішно (вище). Помилка виникає лише під час виклику:
SELECT bad_commit();

-- те саме з ROLLBACK:
CREATE OR REPLACE FUNCTION bad_rollback()
RETURNS VOID AS $$
BEGIN
    ROLLBACK;
END;
$$ LANGUAGE plpgsql;
SELECT bad_rollback();

-- рядок 'Тест-COMMIT' не збережено:
SELECT COUNT(*) AS test_rows FROM animals WHERE name = 'Тест-COMMIT';

-- РЕЗУЛЬТАТ:
-- > CREATE FUNCTION
-- > ERROR:  invalid transaction termination
-- > CONTEXT:  PL/pgSQL function bad_commit() line 4 at COMMIT
-- > CREATE FUNCTION
-- > ERROR:  invalid transaction termination
-- > CONTEXT:  PL/pgSQL function bad_rollback() line 3 at ROLLBACK
-- >  test_rows 
-- > -----------
-- >          0
-- > (1 row)

-- ======================================================================
-- ЗАВДАННЯ 5. Функція в WHERE, порівняння з CASE та індекси
-- ======================================================================
-- Функція в WHERE:
SELECT id, name, age FROM animals WHERE age_category(age) = 'старший';

-- Те саме з розгорнутою логікою через CASE прямо у WHERE:
SELECT id, name, age
FROM animals
WHERE CASE
          WHEN age IS NULL THEN 'невідомо'
          WHEN age < 1 THEN 'малюк'
          WHEN age < 7 THEN 'дорослий'
          ELSE 'старший'
      END = 'старший';

-- Звичайний індекс по age: чи допоможе він?
CREATE INDEX idx_animals_age ON animals (age);
SET enable_seqscan = off;  -- забороняємо seq scan, щоб побачити, чи може планувальник узяти індекс
EXPLAIN SELECT id, name, age FROM animals WHERE age_category(age) = 'старший';

-- Індекс за виразом (можливо, бо age_category оголошено IMMUTABLE):
CREATE INDEX idx_animals_age_cat ON animals (age_category(age));
EXPLAIN SELECT id, name, age FROM animals WHERE age_category(age) = 'старший';
RESET enable_seqscan;

-- РЕЗУЛЬТАТ:
-- >  id | name | age 
-- > ----+------+-----
-- >   5 | Лорд |   7
-- > (1 row)
-- > 
-- >  id | name | age 
-- > ----+------+-----
-- >   5 | Лорд |   7
-- > (1 row)
-- > 
-- > CREATE INDEX
-- > SET
-- >                                   QUERY PLAN                                   
-- > -------------------------------------------------------------------------------
-- >  Seq Scan on animals  (cost=10000000000.00..10000000004.15 rows=1 width=40)
-- >    Filter: (age_category(age) = 'старший'::text)
-- >  JIT:
-- >    Functions: 4
-- >    Options: Inlining true, Optimization true, Expressions true, Deforming true
-- > (5 rows)
-- > 
-- > CREATE INDEX
-- >                                      QUERY PLAN                                     
-- > ------------------------------------------------------------------------------------
-- >  Index Scan using idx_animals_age_cat on animals  (cost=0.14..8.15 rows=1 width=40)
-- >    Index Cond: (age_category(age) = 'старший'::text)
-- > (2 rows)
-- > 
-- > RESET

-- ======================================================================
-- ЗАВДАННЯ 6. Точний збіг типів у RETURN QUERY
-- ======================================================================
-- 6.1. Помилкова версія: колонка кількості оголошена як INTEGER, а COUNT(*) повертає BIGINT
CREATE OR REPLACE FUNCTION species_summary()
RETURNS TABLE(species_name TEXT, cnt INTEGER) AS $$
BEGIN
    RETURN QUERY
    SELECT a.species, COUNT(*)
    FROM animals a
    GROUP BY a.species
    ORDER BY a.species;
END;
$$ LANGUAGE plpgsql;

SELECT * FROM species_summary();

-- РЕЗУЛЬТАТ:
-- > CREATE FUNCTION
-- > ERROR:  structure of query does not match function result type
-- > DETAIL:  Returned type bigint does not match expected type integer in column 2.
-- > CONTEXT:  SQL statement "SELECT a.species, COUNT(*)
-- >     FROM animals a
-- >     GROUP BY a.species
-- >     ORDER BY a.species"
-- > PL/pgSQL function species_summary() line 3 at RETURN QUERY

-- ======================================================================
-- ЗАВДАННЯ 6 (продовження). Виправлення 1: приведення COUNT(*)::INTEGER
-- ======================================================================
CREATE OR REPLACE FUNCTION species_summary()
RETURNS TABLE(species_name TEXT, cnt INTEGER) AS $$
BEGIN
    RETURN QUERY
    SELECT a.species, COUNT(*)::INTEGER
    FROM animals a
    GROUP BY a.species
    ORDER BY a.species;
END;
$$ LANGUAGE plpgsql;

SELECT * FROM species_summary();

-- РЕЗУЛЬТАТ:
-- > CREATE FUNCTION
-- >  species_name | cnt 
-- > --------------+-----
-- >  кролик       |   1
-- >  кіт          |   4
-- >  кішка        |   1
-- >  папуга       |   1
-- >  собака       |   5
-- > (5 rows)

-- ======================================================================
-- ЗАВДАННЯ 6 (продовження). Виправлення 2: тип BIGINT в оголошенні
-- ======================================================================
CREATE OR REPLACE FUNCTION species_summary_bigint()
RETURNS TABLE(species_name TEXT, cnt BIGINT) AS $$
BEGIN
    RETURN QUERY
    SELECT a.species, COUNT(*)
    FROM animals a
    GROUP BY a.species
    ORDER BY a.species;
END;
$$ LANGUAGE plpgsql;

SELECT * FROM species_summary_bigint();

-- РЕЗУЛЬТАТ:
-- > CREATE FUNCTION
-- >  species_name | cnt 
-- > --------------+-----
-- >  кролик       |   1
-- >  кіт          |   4
-- >  кішка        |   1
-- >  папуга       |   1
-- >  собака       |   5
-- > (5 rows)

-- ======================================================================
-- ЗАВДАННЯ 6 (продовження). Типи інших колонок: AVG(INTEGER) -> NUMERIC, а не REAL; TEXT vs VARCHAR
-- ======================================================================
-- Типи колонок таблиці:
SELECT column_name, data_type FROM information_schema.columns
WHERE table_name = 'animals' AND column_name IN ('species','age') ORDER BY column_name;
SELECT pg_typeof(AVG(age)) AS avg_age_type, pg_typeof(COUNT(*)) AS count_type FROM animals;

-- AVG(age) оголошено як REAL -> помилка
CREATE OR REPLACE FUNCTION species_summary_real()
RETURNS TABLE(species_name TEXT, avg_age REAL) AS $$
BEGIN
    RETURN QUERY
    SELECT a.species, AVG(a.age) FROM animals a GROUP BY a.species ORDER BY a.species;
END;
$$ LANGUAGE plpgsql;
SELECT * FROM species_summary_real();

-- AVG(age) оголошено як NUMERIC -> працює
CREATE OR REPLACE FUNCTION species_summary_num()
RETURNS TABLE(species_name TEXT, avg_age NUMERIC) AS $$
BEGIN
    RETURN QUERY
    SELECT a.species, ROUND(AVG(a.age), 1) FROM animals a GROUP BY a.species ORDER BY a.species;
END;
$$ LANGUAGE plpgsql;
SELECT * FROM species_summary_num();

-- species (TEXT у таблиці) оголошено як VARCHAR -> помилка
CREATE OR REPLACE FUNCTION species_summary_varchar()
RETURNS TABLE(species_name VARCHAR, cnt BIGINT) AS $$
BEGIN
    RETURN QUERY
    SELECT a.species, COUNT(*) FROM animals a GROUP BY a.species ORDER BY a.species;
END;
$$ LANGUAGE plpgsql;
SELECT * FROM species_summary_varchar();

-- РЕЗУЛЬТАТ:
-- >  column_name | data_type 
-- > -------------+-----------
-- >  age         | integer
-- >  species     | text
-- > (2 rows)
-- > 
-- >  avg_age_type | count_type 
-- > --------------+------------
-- >  numeric      | bigint
-- > (1 row)
-- > 
-- > CREATE FUNCTION
-- > ERROR:  structure of query does not match function result type
-- > DETAIL:  Returned type numeric does not match expected type real in column 2.
-- > CONTEXT:  SQL statement "SELECT a.species, AVG(a.age) FROM animals a GROUP BY a.species ORDER BY a.species"
-- > PL/pgSQL function species_summary_real() line 3 at RETURN QUERY
-- > CREATE FUNCTION
-- >  species_name | avg_age 
-- > --------------+---------
-- >  кролик       |     1.0
-- >  кіт          |     3.0
-- >  кішка        |     1.0
-- >  папуга       |     2.0
-- >  собака       |     3.8
-- > (5 rows)
-- > 
-- > CREATE FUNCTION
-- > ERROR:  structure of query does not match function result type
-- > DETAIL:  Returned type text does not match expected type character varying in column 1.
-- > CONTEXT:  SQL statement "SELECT a.species, COUNT(*) FROM animals a GROUP BY a.species ORDER BY a.species"
-- > PL/pgSQL function species_summary_varchar() line 3 at RETURN QUERY
