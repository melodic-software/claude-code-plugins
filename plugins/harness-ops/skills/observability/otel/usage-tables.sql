CREATE TEMP TABLE usage_points AS
SELECT event_time, metric_name, COALESCE(model, 'unknown') AS model, COALESCE(effort, 'unset') AS effort, attr_type, value,
  temporality
FROM usage_source
WHERE metric_name IN ('claude_code.token.usage', 'claude_code.cost.usage')
  AND (getvariable('session') = '' OR session_id = getvariable('session'));

SELECT 'first', COALESCE(strftime(min(event_time), '%Y-%m-%dT%H:%M:%SZ'), '') FROM usage_points;

SELECT DISTINCT 'temporality', metric_name, temporality
FROM usage_points
WHERE event_time >= getvariable('since')::TIMESTAMP
  AND temporality NOT IN ('1', 'AGGREGATION_TEMPORALITY_DELTA');

SELECT 'row', model, effort,
  round(COALESCE(sum(value) FILTER (WHERE attr_type = 'input'), 0))::BIGINT,
  round(COALESCE(sum(value) FILTER (WHERE attr_type = 'output'), 0))::BIGINT,
  COALESCE(sum(value) FILTER (WHERE metric_name = 'claude_code.cost.usage'), 0)::DOUBLE,
  round(COALESCE(sum(value) FILTER (WHERE attr_type = 'cacheRead'), 0))::BIGINT,
  round(COALESCE(sum(value) FILTER (WHERE attr_type = 'cacheCreation'), 0))::BIGINT
FROM usage_points
WHERE event_time >= getvariable('since')::TIMESTAMP
GROUP BY model, effort ORDER BY model, effort;

SELECT 'done';
