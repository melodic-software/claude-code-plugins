CREATE TEMP TABLE session_events AS
SELECT * FROM cc_logs_from(getvariable('src')) WHERE session_id = getvariable('sid');

SELECT 'events' AS section, event_name, count(*) AS n
FROM session_events GROUP BY event_name ORDER BY n DESC;

SELECT 'hooks' AS section,
  list_filter(attributes_list, lambda x: x.key = 'hook_event')[1].value.stringValue AS hook_event,
  count(*) AS fires,
  round(quantile_cont(ms, 0.5)) AS p50_ms,
  max(ms) AS max_ms,
  sum(ms) AS total_ms
FROM (
  SELECT attributes_list, TRY_CAST(COALESCE(
      list_filter(attributes_list, lambda x: x.key = 'total_duration_ms')[1].value.stringValue,
      list_filter(attributes_list, lambda x: x.key = 'total_duration_ms')[1].value.intValue) AS DOUBLE) AS ms
  FROM session_events WHERE event_name = 'hook_execution_complete')
GROUP BY hook_event ORDER BY fires DESC;

SELECT 'refused' AS section, event_time, tool_name, source
FROM session_events WHERE event_name = 'tool_decision' AND decision = 'reject'
ORDER BY event_sequence;

SELECT 'failed' AS section, event_time, tool_name, error_type
FROM session_events WHERE event_name = 'tool_result' AND success = 'false'
ORDER BY event_sequence;

SELECT 'skills' AS section, event_time, skill_name, invocation_trigger
FROM session_events WHERE event_name = 'skill_activated'
ORDER BY event_sequence;

SELECT 'api_errors' AS section, event_time, model, status_code, error_type
FROM session_events WHERE event_name = 'api_error'
ORDER BY event_sequence;
