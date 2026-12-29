# Курсова робота «Надвеликі бази даних»

**Варіант 4: «Екскурсії»** · від операційної бази до OLAP-куба та звітів на Microsoft SQL Server 2022 (SSIS, SSAS, SSRS)

| | |
|---|---|
| **Автор** | [Прізвище Ім'я По батькові], група [назва групи] |
| **Пояснювальна записка** | [Documentation/Звіт_ПІБ.pdf](Documentation/Звіт_ПІБ.pdf) |
| **Відеодемонстрація** | [YouTube: посилання на відео](https://www.youtube.com/) |

## Про проєкт
Система для туристичної компанії, що організовує автобусні екскурсії. Операційна база `ExcursionsDB` (3НФ) містить маршрути, автобуси, шоферів, замовників, екскурсії, рахунки й платежі за п'ять років. З неї SSIS-пакети переносять дані до сховища `ExcursionsDW` (сузір'я з трьох таблиць фактів і восьми вимірів), над сховищем побудовано багатовимірний куб `ExcursionsCube`, а звіти SSRS беруть дані з операційної бази та з куба.

```mermaid
flowchart LR
    A[(ExcursionsDB<br/>OLTP, 3НФ)] -->|SSIS ETL| B[(ExcursionsDW<br/>сузір'я, SCD2)]
    B -->|SSAS MOLAP| C[ExcursionsCube<br/>OLAP-куб]
    A --> E[SSRS<br/>звіти R1–R5]
    C --> E
```

## Ключові показники
| Складова | Результат |
|---|---|
| Операційна база | 628 565 екскурсій, 590 910 рахунків, 803 627 платежів, 120 000 замовників, 600 автобусів, 2 000 шоферів, 300 маршрутів; період 2021-11-01 … 2026-10-31 |
| Цілісність | 10 первинних і 11 зовнішніх ключів, 19 обмежень CHECK, 4 тригери для 7 бізнес-правил, 16 індексів |
| Сховище | 3 таблиці фактів, 8 вимірів, DimCustomer із SCD Type 2 (120 045 рядків), схема `etl` (аудит, помилки, водяні знаки) |
| ETL | 3 пакети SSIS: головний (`00_Master_ETL`), виміри, факти; інкрементальне завантаження за водяним знаком |
| Куб | 5 груп мір (19 фізичних і 13 обчислюваних мір), 2 KPI, 2 перспективи, 6 річних партицій, агрегації |
| Звіти | 7 звітів SSRS (R1–R5, R4a, R4b); R1 кешується на 30 хвилин |
| Тести | обмеження й тригери 9 із 9; звірка ETL 20 із 20; куб: 8 метрик SQL = MDX |

## Структура репозиторію
```
Kursova_NVBD_Variant_04/
├── README.md
├── Database/           скрипти ExcursionsDB: база, таблиці, обмеження, індекси, тригери, процедури, резервна копія
├── DataGeneration/     генерація тестових даних і перевірка обсягів
├── DataWarehouse/      сховище ExcursionsDW, службова схема etl, моделювання змін замовників
├── Tests/              тести обмежень і тригерів, звірки ETL, продуктивності індексу, валідації куба
├── SSIS_Projects/      пакети ETL (ExcursionsETL)
├── SSAS_Projects/      куб ExcursionsCube (.asdatabase)
├── SSRS_Projects/      звіти (.rdl)
└── Documentation/      записка (PDF), діаграми (PNG, SVG, DOT), ER у Mermaid, скріншоти, тести продуктивності
```

## Порядок відтворення на чистому сервері
Потрібні SQL Server 2022 (Database Engine, Analysis Services у режимі Multidimensional, Integration Services, Reporting Services), SSMS і Visual Studio 2022 із розширеннями для проєктів SSIS, SSAS і SSRS. Скрипти виконуються в SSMS під логіном SQL Server Authentication із правами адміністратора. Паролі в репозиторії не зберігаються: їх вводять під час підключення.

### 1. Операційна база
| № | Файл | Що робить |
|---|------|-----------|
| 1 | `Database/CREATE_DATABASE.sql` | створює БД `ExcursionsDB` |
| 2 | `Database/CREATE_TABLES.sql` | таблиці та первинні ключі |
| 3 | `Database/CREATE_CONSTRAINTS.sql` | UNIQUE, CHECK, FOREIGN KEY |
| 4 | `DataGeneration/01_Generate_Reference_Data.sql` | довідники, автобуси, шофери, 120 000 замовників |
| 5 | `DataGeneration/02_Generate_Excursions.sql` | екскурсії за п'ять років |
| 6 | `DataGeneration/03_Generate_Invoices_Payments.sql` | рахунки та платежі |
| 7 | `Database/CREATE_INDEXES.sql` | індекси |
| 8 | `Database/CREATE_TRIGGERS.sql` | тригери бізнес-правил |
| 9 | `Database/CREATE_PROCEDURES.sql` | процедури та функції |
| 10 | `DataGeneration/04_Verify_Data.sql` | перевірка обсягів, цілісності, продуктивності |

Тригери створюються після генерації, щоб не гальмувати масове завантаження. Кожен скрипт генерації запускається один раз на порожніх таблицях. Повну резервну копію бази створює `Database/BACKUP_ExcursionsDB.sql`.

### 2. Сховище даних
| № | Файл | Що робить |
|---|------|-----------|
| 11 | `DataWarehouse/CREATE_DW.sql` | база `ExcursionsDW`: виміри, таблиці фактів, схема `etl` |
| 12 | `DataWarehouse/CREATE_ETL_STAGING.sql`, `CREATE_ETL_STAGING_INVOICES.sql` | проміжні таблиці |
| 13 | `DataWarehouse/CREATE_ETL_DQ.sql` | таблиці контролю якості: звірка, помилки |

`DataWarehouse/SIMULATE_CUSTOMER_CHANGES.sql` змінює місто в операційній базі для замовників з ID 1001–1100; після повторного запуску ETL у `DimCustomer` з'являються нові версії рядків (демонстрація SCD Type 2).

### 3. ETL, куб і звіти
1. **SSIS.** Пакети `SSIS_Projects/ExcursionsETL/*.dtsx` звертаються до двох проєктних підключень: `DESKTOP-NJFJP6I.ExcursionsDB.sa` (база `ExcursionsDB`) і `DESKTOP-NJFJP6I.ExcursionsDW.sa` (база `ExcursionsDW`). Додайте пакети до проєкту Integration Services, створіть ці підключення з такими самими іменами на своєму сервері (SQL-автентифікація, пароль вводиться вручну) і виконайте `00_Master_ETL`: він запускає `01_Load_Dimensions` і `02_Load_Facts`, веде журнал аудиту й звіряє кількість рядків.
2. **SSAS.** Розгорніть `SSAS_Projects/ExcursionsCube/ExcursionsCube.asdatabase` майстром Analysis Services Deployment Wizard (сервер Analysis Services у режимі Multidimensional), у джерелі даних укажіть свій сервер і пароль, потім виконайте Process Full для бази `ExcursionsCube`.
3. **SSRS.** Звіти `SSRS_Projects/ExcursionsReports/*.rdl` використовують два спільні джерела даних: `ExcursionsDB` (SQL Server; R1, R4, R4a, R4b) і `ExcursionsCube` (Analysis Services; R2, R3, R5). Створіть їх на сервері звітів і завантажте звіти.
4. **Валідація куба.** Виконайте частину A файлу `Tests/08_Validate_Cube.sql` у вікні запиту до Database Engine, а MDX-запити з частини B у вікні запиту до Analysis Services, і порівняйте результати.

Файли резервних копій (`.bak`) до репозиторію не додаються: обмеження GitHub становить 100 МБ на файл. Базу відтворюють скрипти з розділів 1 і 2.

## Тести
| Файл | Що перевіряє | Результат |
|------|--------------|-----------|
| `Tests/05_Test_Constraints_And_Triggers.sql` | CHECK, UNIQUE, FOREIGN KEY, тригери (дані не змінюються) | 9 із 9 |
| `Tests/06_Test_ETL_Reconciliation.sql` | звірка джерело/сховище, SCD Type 2, похідні колонки | 20 із 20 |
| `Tests/07_Index_Performance_Test.sql` | вплив індексу на швидкодію запиту | 82 мс з індексом проти 562 мс без нього (у 6,9 разу) |
| `Tests/08_Validate_Cube.sql` | SQL за сховищем проти MDX-запитів до куба (2025 рік) | 8 метрик збігаються, виручка 2 166 260 905,12 |

Додатково: кеш звіту R1 скоротив повторне виконання з 833–2417 мс до 26–58 мс (за `ExecutionLog3`); типовий аналітичний запит займає 688 мс в операційній базі й близько 0,21 с у кубі (час куба виміряно секундоміром, тому цифра орієнтовна).

## Результати
**Перевірка даних після генерації та історія змін замовників (SCD Type 2)**

<img src="Documentation/Screenshots/01_data_verification.png" width="48%"> <img src="Documentation/Screenshots/02_scd2_customer_versions.png" width="48%">

**SSIS: керування завантаженням вимірів і фактів**

<img src="Documentation/Screenshots/03_ssis_load_dimensions.png" width="40%"> <img src="Documentation/Screenshots/04_ssis_load_facts.png" width="40%">

**SSIS: потоки даних (факти екскурсій і платежів)**

<img src="Documentation/Screenshots/05_dataflow_fact_excursions.png" width="32%"> <img src="Documentation/Screenshots/06_dataflow_fact_payments.png" width="48%">

**Звіти SSRS: R1 (екскурсії за період), R2 (завантаженість автобусів), R3 (фінанси), R4 (виписка замовника), R5 (дашборд маршрутів)**

<img src="Documentation/Screenshots/07_report_R1.png" width="48%"> <img src="Documentation/Screenshots/08_report_R2.png" width="48%">

<img src="Documentation/Screenshots/09_report_R3.png" width="48%"> <img src="Documentation/Screenshots/10_report_R4.png" width="48%">

<img src="Documentation/Screenshots/11_report_R5.png" width="48%">

**Кешування R1 (журнал `ExecutionLog3`: Live проти Cache)**

<img src="Documentation/Screenshots/12_executionlog3_cache.png" width="70%">

**Валідація куба: SQL і MDX**

<img src="Documentation/Screenshots/13_cube_validation_sql.png" width="48%"> <img src="Documentation/Screenshots/14_cube_validation_mdx.png" width="48%">

**Порівняння швидкості: операційна база, куб, вплив індексу**

<img src="Documentation/Screenshots/15_oltp_query_688ms.png" width="32%"> <img src="Documentation/Screenshots/16_cube_query_mdx.png" width="32%"> <img src="Documentation/Screenshots/18_index_test_with_index.png" width="32%">

**Резервна копія сховища**

<img src="Documentation/Screenshots/17_dw_backup_output.png" width="70%">

## Діаграми
19 діаграм у `Documentation/Diagrams/` (PNG, SVG, DOT; огляд усіх у `Diagrams_Preview.pdf`): ER (концептуальна, логічна, фізична), схеми сховища (огляд і три «зірки»), потоки керування та даних SSIS (9 схем), структура куба й виміри (3 схеми). Скрипти генерації `gen_er.py`, `gen_dw.py`, `gen_df.py`, `gen_cube.py` потребують Python 3 і Graphviz. ER-діаграма також є в Mermaid: `Documentation/ER_Diagram.mermaid`.

<img src="Documentation/Diagrams/ER_2_Logical.png" width="48%"> <img src="Documentation/Diagrams/DW_1_Overview.png" width="48%">

## Використані засоби
Microsoft SQL Server 2022 Developer (Database Engine, Analysis Services Multidimensional, Integration Services), SQL Server Reporting Services 2022, SQL Server Management Studio 20.2, Visual Studio 2022, Python 3 і Graphviz (діаграми).
