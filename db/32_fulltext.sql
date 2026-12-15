-- Лаба 5 (а). Полнотекстовый поиск: отзывы читателей на книги, 100 000 строк текста.


CREATE TABLE lib.reviews (
    id        integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    book_id   integer NOT NULL REFERENCES books (id)   ON DELETE RESTRICT,
    reader_id integer NOT NULL REFERENCES readers (id) ON DELETE RESTRICT,
    body      text NOT NULL
);

SELECT setseed(0.5);

-- Текст отзыва: 6-10 случайных слов из небольшого словаря. Слово «шедевр» встречается
-- примерно в 0,3% отзывов: по такому редкому слову индекс помогает.
INSERT INTO lib.reviews (book_id, reader_id, body)
SELECT 1 + floor(random() * 10)::integer,
       11 + floor(random() * 790)::integer,
    (SELECT string_agg(
                (ARRAY['книга', 'читал', 'интересный', 'сюжет', 'автор', 'герои', 'язык', 'финал',
                        'глава', 'страницы', 'перечитаю', 'рекомендую', 'скучно', 'увлекательно',
                        'классика', 'перевод', 'издание', 'обложка', 'история', 'время', 'очень',
                        'хорошо', 'понравилась', 'советую', 'долго', 'быстро', 'слишком', 'мало',
                        'много', 'жизнь', 'мысли', 'герой'])[1 + floor(random() * 32)::integer], ' ')
        FROM generate_series(1, 6 + g % 5)) || CASE WHEN random() < 0.003 THEN ' шедевр' ELSE '' END
FROM generate_series(1, 100000) AS g;

-- Индексы на внешних ключах (таблица больше 1000 строк).
CREATE INDEX reviews_book_id_idx   ON lib.reviews (book_id);
CREATE INDEX reviews_reader_id_idx ON lib.reviews (reader_id);

-- GIN-индекс по tsvector: для каждого слова (лексемы) хранит список строк, где оно есть.
CREATE INDEX reviews_body_fts_idx ON lib.reviews USING gin (to_tsvector('russian', body));

VACUUM ANALYZE lib.reviews;