-- Лаба 5. Индексы под запросы темы и индексы на внешних ключах.

-- 1. История читателя: WHERE reader_id = ?  Это же индекс на внешний ключ loans.reader_id.
-- INCLUDE (fine) делает его покрывающим: сумма штрафов читателя берётся из индекса.
CREATE INDEX loans_reader_id_idx ON loans (reader_id) INCLUDE (fine);

-- 2. Составной: WHERE copy_id = ? AND loaned_at в диапазоне. Сначала колонка с «=», потом диапазон.
-- Он же индекс на внешний ключ loans.copy_id (начинается с copy_id).
CREATE INDEX loans_copy_loaned_idx ON loans (copy_id, loaned_at);

-- 3. Выдачи за период: WHERE loaned_at между двумя датами.
CREATE INDEX loans_loaned_at_idx ON loans (loaned_at);

-- 4. только книги на руках, их единицы на 100 000 строк.
--    Запрос «что просрочено сейчас» читает крошечный индекс вместо всей таблицы.
CREATE INDEX loans_active_due_idx ON loans (due_at) WHERE returned_at IS NULL;

-- Свежая статистика для планировщика и карта видимости для Index Only Scan.
VACUUM ANALYZE loans;
VACUUM ANALYZE readers;