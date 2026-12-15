-- Лаба 5. Производительность (тема: Библиотека). Формат описан в docs/scenarios.md.
-- Запуск: dbcheck run demo/lab5.sql --sql
-- Шаги «до» удаляют индекс внутри транзакции и откатывают её: индекс возвращается на место.

-- 1. В главной таблице loans не меньше 100 000 строк
-- expect: true
SELECT count(*) >= 100000 FROM loans;

-- 2. Запрос 1 «история читателя» до индекса: читается вся таблица
-- expect: plan seq
BEGIN;
DROP INDEX loans_reader_id_idx;
EXPLAIN ANALYZE SELECT * FROM loans WHERE reader_id = 42;
ROLLBACK;

-- 3. Запрос 1 после индекса на внешнем ключе reader_id
-- expect: plan loans_reader_id_idx
EXPLAIN ANALYZE SELECT * FROM loans WHERE reader_id = 42;

-- 4. Запрос 2 «выдачи экземпляра за период» до индексов (убираем все, что могут помочь)
-- expect: plan seq
BEGIN;
DROP INDEX loans_copy_loaned_idx;
DROP INDEX loans_loaned_at_idx;
EXPLAIN ANALYZE SELECT * FROM loans
WHERE copy_id = 7 AND loaned_at >= now() - interval '400 days' AND loaned_at < now() - interval '300 days';
ROLLBACK;

-- 5. Запрос 2 после составного индекса (copy_id, loaned_at): равенство, потом диапазон
-- expect: plan loans_copy_loaned_idx
EXPLAIN ANALYZE SELECT * FROM loans
WHERE copy_id = 7 AND loaned_at >= now() - interval '400 days' AND loaned_at < now() - interval '300 days';

-- 6. Запрос 3 «выдачи за неделю» до индексов
-- expect: plan seq
BEGIN;
DROP INDEX loans_loaned_at_idx;
DROP INDEX loans_copy_loaned_idx;
EXPLAIN ANALYZE SELECT * FROM loans
WHERE loaned_at >= now() - interval '60 days' AND loaned_at < now() - interval '53 days';
ROLLBACK;

-- 7. Запрос 3 после индекса по loaned_at
-- expect: plan loans_loaned_at_idx
EXPLAIN ANALYZE SELECT * FROM loans
WHERE loaned_at >= now() - interval '60 days' AND loaned_at < now() - interval '53 days';

-- 8. Индекс по loaned_at есть, но база его не использует: условие с функцией над колонкой
-- expect: plan seq
EXPLAIN ANALYZE SELECT count(*) FROM loans
WHERE date_trunc('month', loaned_at) = date_trunc('month', now() - interval '60 days');

-- 9. Тот же смысл, переписанный в диапазон по голой колонке: индекс снова работает
-- expect: plan loans_loaned_at_idx
EXPLAIN ANALYZE SELECT count(*) FROM loans
WHERE loaned_at >= date_trunc('month', now() - interval '60 days')
  AND loaned_at <  date_trunc('month', now() - interval '60 days') + interval '1 month';

-- 10. Просроченные книги на руках до частичного индекса
-- expect: plan seq
BEGIN;
DROP INDEX loans_active_due_idx;
EXPLAIN ANALYZE SELECT id, reader_id, due_at FROM loans
WHERE returned_at IS NULL AND due_at < now() ORDER BY due_at;
ROLLBACK;

-- 11. Те же просроченные книги после частичного индекса (только строки с returned_at IS NULL)
-- expect: plan loans_active_due_idx
EXPLAIN ANALYZE SELECT id, reader_id, due_at FROM loans
WHERE returned_at IS NULL AND due_at < now() ORDER BY due_at;

-- 12. Сумма штрафов читателя берётся только из покрывающего индекса (reader_id) INCLUDE (fine)
-- expect: plan only
EXPLAIN ANALYZE SELECT sum(fine) FROM loans WHERE reader_id = 42;

-- 13. Размеры таблицы и всех индексов
SELECT 'loans (таблица)' AS object, pg_size_pretty(pg_relation_size('loans')) AS size
UNION ALL
SELECT indexrelid::regclass::text, pg_size_pretty(pg_relation_size(indexrelid))
FROM pg_index WHERE indrelid = 'loans'::regclass
UNION ALL
SELECT 'все индексы loans', pg_size_pretty(pg_indexes_size('loans'));

-- 14. Полнотекстовый поиск до GIN-индекса: tsvector считается для каждой из 100 000 строк
-- expect: plan seq
BEGIN;
DROP INDEX lib.reviews_body_fts_idx;
EXPLAIN ANALYZE SELECT id, book_id FROM lib.reviews
WHERE to_tsvector('russian', body) @@ plainto_tsquery('russian', 'шедевр');
ROLLBACK;

-- 15. Тот же поиск после GIN-индекса по to_tsvector('russian', body)
-- expect: plan reviews_body_fts_idx
EXPLAIN ANALYZE SELECT id, book_id FROM lib.reviews
WHERE to_tsvector('russian', body) @@ plainto_tsquery('russian', 'шедевр');

-- 16. Для сравнения LIKE с процентом в начале: обычный и GIN-индексы тут не помогают
-- expect: plan seq
EXPLAIN ANALYZE SELECT id, book_id FROM lib.reviews WHERE body LIKE '%шедевр%';

-- 17. Сумма штрафов читателя до покрывающего индекса: читается вся таблица (для сравнения с шагом 12)
-- expect: plan seq
BEGIN;
DROP INDEX loans_reader_id_idx;
EXPLAIN ANALYZE SELECT sum(fine) FROM loans WHERE reader_id = 42;
ROLLBACK;