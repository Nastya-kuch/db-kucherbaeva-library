-- Лаба 5. 100 000 выдач в главной таблице loans.

SELECT setseed(0.5);   -- одинаковые «случайные» данные при каждом пересоздании базы

-- На время загрузки отключаем триггеры (лимит в 5 книг, журнал): иначе они сработают
-- на каждую из 100 000 строк. Данные мы генерируем сами и знаем, что они верные.
SET session_replication_role = replica;

-- Строки вставляются по порядку loaned_at: даты лежат в таблице по возрастанию,
-- поэтому индекс по дате читает соседние страницы (в статистике это correlation).
INSERT INTO loans (copy_id, reader_id, loaned_at, due_at, returned_at, fine)
SELECT copy_id,
    reader_id,
    loaned_at,
    loaned_at + interval '14 days',
    loaned_at + held,
    CASE WHEN held > interval '14 days'
            THEN 5 * ceil(extract(epoch FROM held - interval '14 days') / 86400)
            ELSE 0 END
FROM (
    SELECT 1 + floor(random() * 15)::integer  AS copy_id,
           11 + floor(random() * 790)::integer AS reader_id,
           now() - interval '21 days' - random() * interval '1000 days' AS loaned_at,
           interval '1 day' + random() * interval '20 days' AS held
    FROM generate_series(1, 100000)
) s
ORDER BY loaned_at;

RESET session_replication_role;

-- Отчёт по книгам из лабы 3 был посчитан до загрузки: обновляем.
REFRESH MATERIALIZED VIEW lib.mv_book_report;