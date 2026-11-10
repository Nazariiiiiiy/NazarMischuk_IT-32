-- Практика 18, варіант 1 (books)
-- Таблиця books: id, title, author, publication_year, genre, copies_count

-- ===== Завдання 1. Похідне числове значення =====
ALTER TABLE books ADD COLUMN book_age INTEGER
    GENERATED ALWAYS AS (2026 - publication_year) VIRTUAL;

SELECT title, publication_year, book_age FROM books;

-- ===== Завдання 2. Похідний логічний прапорець =====
ALTER TABLE books ADD COLUMN is_poetry INTEGER
    GENERATED ALWAYS AS (genre = 'поезія') VIRTUAL;

SELECT title, genre, is_poetry FROM books;
-- перевірка NULL: рядки, де genre IS NULL, мають is_poetry IS NULL
SELECT title, genre, is_poetry FROM books WHERE genre IS NULL;

-- ===== Завдання 3. Свідома помилка =====
UPDATE books SET book_age = 1 WHERE id = 1;
-- Error: cannot UPDATE generated column "book_age"
UPDATE books SET is_poetry = 1 WHERE id = 1;
-- Error: cannot UPDATE generated column "is_poetry"

-- ===== Завдання 4. Автоматичний перерахунок =====
SELECT title, publication_year, book_age FROM books WHERE title = 'Ворошиловград';  -- 2010 | 16
UPDATE books SET publication_year = 1995 WHERE title = 'Ворошиловград';
SELECT title, publication_year, book_age FROM books WHERE title = 'Ворошиловград';  -- 1995 | 31

-- ===== Завдання 5. WHERE за згенерованим стовпцем =====
SELECT title, publication_year, book_age FROM books WHERE book_age > 40;
