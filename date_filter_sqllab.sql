-- Здесь получаем границы выбранного периода.
-- Если временной фильтр не задан, используем последние 7 дней.
-- remove_filter=True отключает повторное применение фильтра Superset
-- во внешнем запросе: фильтрация будет выполняться здесь.
{% set tf = get_time_filter(
    "event_datetime",
    default="Last 7 days",
    strftime="%Y-%m-%d %H:%M:%S",
    remove_filter=True
) %}
-- Здесь определяем гранулярность графика.
-- По умолчанию используем дневную гранулярность.
{% set grain = time_grain | default("P1D", true) %}
-- Здесь выбираем функции ClickHouse для округления дат
-- и перехода к следующему временному периоду.
{% if grain == "P1W" %}
    {% set trunc_fn = "toMonday" %}
    {% set add_fn = "addWeeks" %}
{% elif grain == "P1M" %}
    {% set trunc_fn = "toStartOfMonth" %}
    {% set add_fn = "addMonths" %}
{% elif grain == "P3M" %}
    {% set trunc_fn = "toStartOfQuarter" %}
    {% set add_fn = "addQuarters" %}
{% elif grain == "P1Y" %}
    {% set trunc_fn = "toStartOfYear" %}
    {% set add_fn = "addYears" %}
{% else %}
    -- Дневная гранулярность по умолчанию.
    {% set trunc_fn = "toStartOfDay" %}
    {% set add_fn = "addDays" %}
{% endif %}
-- Здесь рассчитываем начало первого полного периода.
-- Если начальная дата фильтра попадает внутрь периода,
-- пропускаем его и переходим к следующему.
{% if tf.from_expr is not none %}
    {% set from_dt_sql = "toDateTime('" ~ tf.from_expr ~ "')" %}
    {% set from_floor =
        "toDateTime(" ~ trunc_fn ~ "(" ~ from_dt_sql ~ "))"
    %}
    {% set from_aligned =
        "if(" ~ from_floor ~ " = " ~ from_dt_sql
        ~ ", " ~ from_floor
        ~ ", " ~ add_fn ~ "(" ~ from_floor ~ ", 1))"
    %}
{% endif %}
-- Здесь рассчитываем конечную границу.
-- Округляем дату окончания до начала текущего периода,
-- чтобы исключить последний неполный период.
-- Граница не включается в выборку.
{% if tf.to_expr is not none %}
    {% set to_dt_sql = "toDateTime('" ~ tf.to_expr ~ "')" %}
    {% set to_aligned =
        "toDateTime(" ~ trunc_fn ~ "(" ~ to_dt_sql ~ "))"
    %}
{% endif %}
with main as (
    select 
        toDate(event_datetime) as dt,
        user_id,
        count(*) as logs_cnt
    from events
    where event_datetime >= '2025-01-01' -- начало отбора данных
        -- Применяем скорректированную начальную дату
        {% if from_aligned is defined %}
            and event_datetime >= {{ from_aligned }}
        {% endif %}
        -- Применяем скорректированную конечную дату
        {% if to_aligned is defined %}
            and event_datetime < {{ to_aligned }}
        {% endif %}  
    group by
        dt,
        user_id
    )
select *
from main
;
