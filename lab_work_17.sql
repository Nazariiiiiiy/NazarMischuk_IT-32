-- Практика 17, варіант 1 (books)
-- УВАГА: перед запуском перевірте .schema books і COUNT(*), MAX(id) (див. lab_work_17.md)

-- ===== Завдання 1. Наївний імпорт =====
CREATE TABLE books_staging (
    title TEXT, author TEXT, publication_year INTEGER, genre TEXT, copies_count INTEGER
);
.mode csv
.import --skip 1 v1_raw_rows.csv books_staging
SELECT COUNT(*) FROM books_staging;          -- 10
SELECT * FROM books_staging LIMIT 1;         -- title = "Тореадори з Васюківки;Всеволод Нестайко;1973;повість;4"
DELETE FROM books_staging;

-- ===== Завдання 2. Правильний імпорт =====
.mode csv
.separator ";"
.import --skip 1 v1_raw_rows.csv books_staging
SELECT COUNT(*) FROM books_staging;          -- 10, попереджень немає
SELECT * FROM books_staging LIMIT 5;

-- ===== Завдання 3. Контроль якості =====
SELECT SUM(title = '') AS title_empty, SUM(author = '') AS author_empty,
       SUM(publication_year = '') AS year_empty, SUM(genre = '') AS genre_empty,
       SUM(copies_count = '') AS copies_empty
FROM books_staging;                          -- 0, 0, 2, 0, 0

SELECT typeof(publication_year), COUNT(*) FROM books_staging GROUP BY 1;  -- integer 8, text 2
SELECT typeof(copies_count), COUNT(*) FROM books_staging GROUP BY 1;      -- integer 10

SELECT title, author, publication_year, genre, copies_count, COUNT(*) AS cnt
FROM books_staging
GROUP BY title, author, publication_year, genre, copies_count
HAVING COUNT(*) > 1;                         -- Солодка Даруся, cnt = 2

.schema books

-- ===== Завдання 4. Перенесення =====
SELECT COUNT(*), MAX(id) FROM books;         -- ПЕРЕД: (3, 3) -- замініть своїми!
INSERT INTO books (title, author, publication_year, genre, copies_count)
SELECT DISTINCT title, author, NULLIF(publication_year, ''), genre, copies_count
FROM books_staging;
SELECT COUNT(*) FROM books;                  -- ПІСЛЯ: 12 (приріст 9)
SELECT id, title FROM books WHERE publication_year IS NULL;  -- 2 рядки
DROP TABLE books_staging;

-- ===== Завдання 5. Експорт =====
.headers on
.mode csv
.output books_export.csv
SELECT * FROM books WHERE id > 3;            -- 3 = MAX(id) до перенесення
.output stdout
