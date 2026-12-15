# Библиотека

Тема № 2: **Библиотека**. База хранит книги, авторов, физические экземпляры, читателей и выдачи; нужна библиотекарю, чтобы знать, у кого какая книга и когда её вернуть.

| | |
| --- | --- |
| Главная таблица | `loans` (выдачи) |
| Связь N:M | `books` и `authors` через `book_authors` |
| Бизнес-правило | Не больше 5 книг на руках у одного читателя |
| СУБД | PostgreSQL 17 в Docker |

## Задания курса

Правила курса, установка и порядок сдачи: [docs/README.md](docs/README.md).

| Лаба | Задание |
| --- | --- |
| 1. Модель данных и схема | [docs/lab-1.md](docs/lab-1.md) |
| 2. Запросы | [docs/lab-2.md](docs/lab-2.md) |
| 3. Логика в базе | [docs/lab-3.md](docs/lab-3.md) |
| 4. Транзакции и доступ | [docs/lab-4.md](docs/lab-4.md) |
| 5. Производительность | [docs/lab-5.md](docs/lab-5.md) |
| Витрина к защите | [docs/showcase.md](docs/showcase.md) |

## Как запустить

```bash
cp .env.example .env
docker compose up -d
dbcheck run demo/lab1.sql
```

В `.env` нужно задать пароли: `POSTGRES_PASSWORD`, `APP_READER_PASSWORD` и `APP_WRITER_PASSWORD` (образцы в `.env.example`).

Работа с базой: `docker compose exec db psql -U postgres -d app`. Сценарии выполняются в `psql` командой `\i /demo/lab1.sql`.

После изменения скриптов в `db/` базу нужно пересоздать: `docker compose down -v && docker compose up -d`.

## ER-диаграмма

```mermaid
erDiagram
    books ||--o{ book_authors : ""
    authors ||--o{ book_authors : ""
    books ||--o{ copies : "имеет экземпляры"
    copies ||--o{ loans : "выдаётся"
    readers ||--o{ loans : "берёт"

    authors {
        int id PK
        text full_name
        int birth_year
    }
    books {
        int id PK
        text title
        int published_year
        int pages
        text isbn UK
    }
    book_authors {
        int book_id PK, FK
        int author_id PK, FK
    }
    copies {
        int id PK
        int book_id FK
        text inventory_number UK
        text condition
    }
    readers {
        int id PK
        text full_name
        text email UK
    }
    loans {
        int id PK
        int copy_id FK
        int reader_id FK
        timestamptz loaned_at
        timestamptz due_at
        timestamptz returned_at
        numeric fine
        timestamptz updated_at
    }
```

Связующая таблица `book_authors`: у книги может быть несколько авторов, а у автора несколько книг.

Колонка `loans.updated_at` добавлена в лабе 3. Объекты, которые добавляют лабы 3-5 (представления, функции, журнал `lib.loans_audit`, отзывы `lib.reviews`), лежат в отдельной схеме `lib` и на диаграмме не показаны: в схеме `public` остаются 6 таблиц лаб 1-2.

## Ограничения

| Ограничение | Таблица и колонки | Зачем |
| --- | --- | --- |
| `UNIQUE` | `books(isbn)` | у каждой книги свой ISBN, дублей быть не может |
| `UNIQUE` | `copies(inventory_number)` | инвентарный номер однозначно определяет экземпляр |
| `UNIQUE` | `readers(email)` | один email на одного читателя |
| `CHECK` | `books(pages)`, `books(published_year)`, `authors(birth_year)` | числа должны быть положительными |
| `CHECK` | `copies(condition)` | состояние только `good`, `worn` или `damaged` |
| `CHECK` | `loans(fine)` | штраф не может быть отрицательным |
| `CHECK` | `loans(due_at > loaned_at)` | срок возврата позже момента выдачи |
| `CHECK` | `loans(returned_at IS NULL OR returned_at >= loaned_at)` | книгу нельзя вернуть раньше, чем выдали |

## Что сделано по лабам

| Лаба | Что сделано | Сценарий |
| --- | --- | --- |
| 1 | Схема из 6 таблиц, ключи и ограничения, тестовые данные, генерация 1000+ строк, три плохие вставки | `demo/lab1.sql` |
| 2 | 16 запросов: JOIN (до 4 таблиц), GROUP BY и HAVING, «сироты» через LEFT JOIN, подзапросы (IN, скалярный, NOT EXISTS), INSERT/UPDATE/DELETE в транзакциях с откатом; ★ CTE, ROW_NUMBER, SUM OVER, LAG, рекурсивный CTE | `demo/lab2.sql` |
| 3 | 2 представления, функции `issue_book` и `return_book`, триггер лимита в 5 книг, триггер `updated_at`, журнал `loans_audit`; ★ материализованное представление и поиск с фильтрами, ★★ журнал в `jsonb` и состояние на дату | `demo/lab3.sql` |
| 4 | Откат транзакции при ошибке, гонка и её исправление через `FOR UPDATE`, роли `app_reader` и `app_writer` с паролями из `.env`; ★ изоляция (`READ COMMITTED` и `REPEATABLE READ`) и взаимоблокировка, ★★ Row Level Security и резервная копия | `demo/lab4.sql`, `demo/race.sql`, `demo/race_fixed.sql`, `demo/isolation_rc.sql`, `demo/isolation_rr.sql`, `demo/deadlock.sql`, `demo/rls.sql` |
| 5 | 100 000 выдач скриптом `generate_series`, индексы под запросы (обычный, составной, на внешних ключах), планы «до / после» через `EXPLAIN ANALYZE`, случай, когда индекс не помогает; ★ частичный и покрывающий индексы, ★★ полнотекстовый поиск (GIN) | `demo/lab5.sql` |

## Нормализация

Исходная плоская таблица, в которой всё хранится в одном месте:

`loan_flat(loan_id, loaned_at, reader_name, reader_email, book_title, isbn, authors, inventory_number, condition)`

| loan_id | reader_name | reader_email | book_title | isbn | authors | inventory_number |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Иван Петров | ivan@example.com | Пикник на обочине | 978-5-0000-0005-9 | Аркадий Стругацкий, Борис Стругацкий | INV-005 |
| 2 | Иван Петров | ivan@example.com | Пикник на обочине | 978-5-0000-0005-9 | Аркадий Стругацкий, Борис Стругацкий | INV-015 |

**Где повторы.** Имя и email читателя записаны в каждой его выдаче. Название, ISBN и список авторов книги записаны в каждой выдаче любого её экземпляра. Если читатель сменит email или в названии найдут опечатку, править придётся много строк, и где-то останется старое значение.

**1НФ: в каждой ячейке одно значение.** В поле `authors` список через запятую. Выносим авторов в таблицу `authors`, а связь с книгами в `book_authors` (по строке на пару книга-автор).

**2НФ: неключевые столбцы зависят от всего ключа.** Название и ISBN зависят только от книги, а не от выдачи. Выносим их в `books`. Инвентарный номер и состояние зависят от экземпляра, выносим в `copies`.

**3НФ: неключевые столбцы не зависят друг от друга.** Имя и email определяются читателем, а не выдачей. Выносим в `readers`. В `loans` остаются только ссылки на экземпляр и читателя и данные самой выдачи (даты, штраф).

## Типы данных

| Что хранится | Тип | Почему |
| --- | --- | --- |
| Штраф (`loans.fine`) | `numeric(10, 2)` | деньги нельзя хранить во `float`: он хранит числа приближённо |
| Даты выдачи и возврата | `timestamptz` | момент времени с учётом часового пояса |
| Состояние экземпляра (`copies.condition`) | `text` + `CHECK (condition IN (...))` | допустимы только три значения |
| Ключи | `integer GENERATED ALWAYS AS IDENTITY` | искусственный номер, который выдаёт сама база |

Статус выдачи (на руках или возвращена) отдельной колонкой не хранится: он выводится из `returned_at` (`IS NULL` значит книга на руках). Так данные не дублируются.

## Что происходит при удалении

| Связь | ON DELETE | Причина |
| --- | --- | --- |
| `book_authors.book_id` → `books` | CASCADE | связь «книга–автор» не нужна без книги |
| `book_authors.author_id` → `authors` | RESTRICT | нельзя удалить автора, пока за ним числятся книги |
| `copies.book_id` → `books` | RESTRICT | нельзя удалить книгу, у которой есть экземпляры |
| `loans.copy_id` → `copies` | RESTRICT | история выдач не должна пропадать |
| `loans.reader_id` → `readers` | RESTRICT | нельзя удалить читателя с историей выдач |
| `lib.reviews.book_id` → `books` | RESTRICT | нельзя удалить книгу, на которую есть отзывы |
| `lib.reviews.reader_id` → `readers` | RESTRICT | нельзя удалить читателя, у которого есть отзывы |

Оговорка: `CASCADE` у `book_authors.book_id` сработает, только если у книги нет экземпляров, потому что `copies` удерживает книгу через `RESTRICT`.

## Логика в базе (лаба 3)

Всё, что добавляет лаба 3, лежит в схеме `lib`, чтобы не смешиваться с таблицами лаб 1-2 (скрипты `db/10_views.sql`, `db/11_functions.sql`, `db/12_triggers.sql`).

| Объект | Что делает |
| --- | --- |
| `lib.v_loan_card` | карточка выдачи: читатель, книга, экземпляр, статус (на руках, просрочена, возвращена) |
| `lib.v_reader_load` | сколько книг на руках у читателя и сколько ещё можно взять |
| `lib.mv_book_report` | отчёт по книгам (материализованное представление, обновляется `REFRESH MATERIALIZED VIEW`) |
| `lib.book_free_copies(книга)`, `lib.reader_active_loans(читатель)` | функции со значением |
| `lib.issue_book(читатель, экземпляр, дней)` | бизнес-операция: выдать книгу, возвращает номер выдачи |
| `lib.return_book(выдача)` | бизнес-операция: принять книгу, штраф 5 за каждый начатый день просрочки |
| `lib.search_loans(...)` | поиск выдач, любой из трёх фильтров можно не передавать |
| `lib.loan_state_at(выдача, момент)` | состояние выдачи на заданный момент по журналу |

Триггеры на таблице `loans`:

| Триггер | Когда | Что делает |
| --- | --- | --- |
| `trg_check_reader_limit` | `BEFORE INSERT OR UPDATE OF reader_id, returned_at` | не даёт держать на руках больше 5 книг, иначе ошибка «У читателя N уже 5 книг на руках» |
| `trg_set_updated_at` | `BEFORE UPDATE` | ставит в `updated_at` время последнего изменения |
| `trg_log_loan_change` | `AFTER INSERT OR UPDATE OR DELETE` | пишет в журнал `lib.loans_audit` старую и новую строку (`jsonb`), кто и когда изменил |

## Гонка

Правило темы: не больше 5 книг на руках у одного читателя. Триггер `trg_check_reader_limit` из лабы 3 считает книги читателя перед вставкой, но на уровне `READ COMMITTED` не видит незафиксированную вставку другой сессии.

Шаги гонки (`demo/race.sql`):

1. У читателя 4 книги на руках, лимит 5.
2. Окно A начинает транзакцию и выдаёт пятую книгу, но ещё не фиксирует.
3. Окно B в тот же момент выдаёт шестую: триггер не видит выдачу окна A, считает 4 книги и пропускает.
4. A и B делают `COMMIT`: на руках 6 книг, правило нарушено (проверка `[check]` возвращает `false`).

Исправление (`db/20_race_fix.sql`, `demo/race_fixed.sql`): функция `lib.issue_book` перед вставкой блокирует строку читателя командой `SELECT ... FOR UPDATE`. Окно B упирается в эту блокировку и ждёт. Когда A делает `COMMIT`, B продолжает, триггер видит уже пятую книгу и отказывает (`[check]` возвращает `true`). Блокируется общая строка, читатель, поэтому две выдачи одному читателю выстраиваются в очередь. Заодно блокируется экземпляр, чтобы одну книгу не выдали двоим. Порядок блокировок всегда один (читатель, потом экземпляр), чтобы не получить взаимоблокировку.

## Роли

`app_reader` читает только представления `lib.v_loan_card` и `lib.v_reader_load`. `app_writer` не меняет таблицы напрямую, а вызывает бизнес-операции `lib.issue_book` и `lib.return_book`, которые работают с правами владельца (`SECURITY DEFINER`). Пароли ролей хранятся в `.env`, в репозитории только `.env.example`.

## Row Level Security

Роль `app_member` видит в `loans` только выдачи читателя из настройки `app.reader_id` (`db/22_rls.sql`, `demo/rls.sql`). Владелец таблицы и суперпользователь политики не замечают.

## Резервная копия

Копия делается внутри контейнера утилитой `pg_dump` в сжатом формате (`-Fc`), восстанавливается в чистую базу утилитой `pg_restore`.

1. Число строк в основной базе:

   ```bash
   docker compose exec -T db psql -U postgres -d app -t -A -c "SELECT count(*) FROM loans"
   ```

2. Создать копию:

   ```bash
   docker compose exec -T db pg_dump -U postgres -d app -Fc -f /tmp/app.dump
   ```

3. Создать чистую базу и восстановить копию:

   ```bash
   docker compose exec -T db createdb -U postgres app_restore
   docker compose exec -T db pg_restore -U postgres -d app_restore /tmp/app.dump
   ```

4. Проверить, что данные на месте, число должно совпасть с шагом 1:

   ```bash
   docker compose exec -T db psql -U postgres -d app_restore -t -A -c "SELECT count(*) FROM loans"
   ```

5. Удалить тестовую базу:

   ```bash
   docker compose exec -T db dropdb -U postgres --force app_restore
   ```

Файл `/tmp/app.dump` лежит внутри контейнера и пропадёт вместе с ним. Чтобы сохранить копию на компьютере: `docker compose cp db:/tmp/app.dump app.dump` (этот файл в git не добавляется).

Роли в копию не входят, потому что они принадлежат кластеру, а не базе. При восстановлении на другом сервере сначала нужно создать роли (`db/21_roles.sql` или `pg_dumpall --roles-only`).

## Производительность

В главной таблице `loans` 102 010 строк: скрипт `db/30_bigdata.sql` генерирует 100 000 выдач через `generate_series`. Все они возвращённые, чтобы не менять данные лаб 2-4, а на время загрузки триггеры отключены (`session_replication_role = replica`). Индексы создаёт `db/31_indexes.sql`, полнотекстовый поиск `db/32_fulltext.sql`. Время получено командой `EXPLAIN ANALYZE` (`demo/lab5.sql`).

| Запрос | Индекс | До | После |
| --- | --- | --- | --- |
| История читателя: `WHERE reader_id = 42` | `loans_reader_id_idx` | Seq Scan, 3.12 мс | Bitmap Heap Scan, 0.16 мс |
| Выдачи экземпляра за период: `copy_id = 7 AND loaned_at` в диапазоне | составной `loans_copy_loaned_idx (copy_id, loaned_at)` | Seq Scan, 5.04 мс | Bitmap Heap Scan, 0.22 мс |
| Выдачи за неделю: `loaned_at` в диапазоне | `loans_loaned_at_idx` | Seq Scan, 9.55 мс | Index Scan, 0.16 мс |
| ★ Просроченные книги на руках | частичный `loans_active_due_idx WHERE returned_at IS NULL` | Seq Scan, 3.40 мс | Index Scan, 0.04 мс |
| ★ Сумма штрафов читателя | покрывающий `loans_reader_id_idx INCLUDE (fine)` | Seq Scan, X мс (шаг 17) | Index Only Scan, 0.04 мс |
| ★★ Поиск слова «шедевр» в отзывах | GIN `reviews_body_fts_idx` по `to_tsvector('russian', body)` | Seq Scan, 210.85 мс | Bitmap Heap Scan, 0.55 мс |

Пример плана «до» (выдачи за неделю): база прочитала всю таблицу и отбросила 101 216 строк.

```
Seq Scan on loans  (cost=0.00..3600.25 rows=801 width=47) (actual time=0.017..9.524 rows=794 loops=1)
  Filter: ((loaned_at >= (now() - '60 days'::interval)) AND (loaned_at < (now() - '53 days'::interval)))
  Rows Removed by Filter: 101216
Execution Time: 9.551 ms
```

После индекса `loans_loaned_at_idx` тот же запрос выполняет `Index Scan` и читает только 794 нужные строки за 0.16 мс (в 60 раз быстрее).

**Когда индекс не помогает.**

- Индекс по `loaned_at` есть, но запрос `WHERE date_trunc('month', loaned_at) = ...` читает всю таблицу (Seq Scan, 20.27 мс): в B-дереве лежат значения `loaned_at`, а не результат функции, поэтому искать по выражению нельзя. Если переписать условие в диапазон `loaned_at >= ... AND loaned_at < ...`, индекс работает (Index Only Scan, 0.35 мс).
- `LIKE '%шедевр%'` читает всю таблицу отзывов (Seq Scan, 24.57 мс): слово стоит в середине строки, а индексы ищут по началу значения или по лексемам. Полнотекстовый поиск через GIN находит те же 284 отзыва за 0.55 мс.

**Размеры** (`pg_size_pretty`): таблица `loans` 8400 kB, индексы: `loans_pkey` 2248 kB, `loans_reader_id_idx` 2576 kB, `loans_copy_loaned_idx` 3160 kB, `loans_loaned_at_idx` 2224 kB, `loans_active_due_idx` 16 kB, всего 10224 kB. Индексы вместе занимают больше самой таблицы. Частичный индекс почти не занимает места: в него попадают только книги на руках.

**Цена индексов.** Каждый индекс занимает место и обновляется при каждой вставке, изменении и удалении выдачи, поэтому запись становится медленнее. Индексы на внешних ключах нужны для соединений и для проверки ссылочной целостности.