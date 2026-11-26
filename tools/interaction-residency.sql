-- For traces from interaction-trace.sh. Run with trace_processor_shell TRACE -q FILE.
-- Report all complete SystemUI main-thread doFrame slices starting in each QS gesture,
-- not just presented frames. state_gap_ms is missing coverage, not sleep time.
WITH marks AS (
  SELECT substr(name, 7) AS gesture, ts, lead(ts) OVER (ORDER BY ts, id) AS next_ts
  FROM slice WHERE name GLOB 'sagit:*'
), frames AS (
  SELECT s.id, s.name, s.ts, s.dur, t.utid, m.gesture
  FROM thread t JOIN process p USING (upid)
  JOIN thread_track tt USING (utid) JOIN slice s ON s.track_id = tt.id
  JOIN marks m ON s.ts >= m.ts AND s.ts < m.ts + 650000000
    AND (m.next_ts IS NULL OR s.ts < m.next_ts)
  WHERE p.name = 'com.android.systemui' AND t.tid = p.pid
    AND s.name GLOB 'Choreographer#doFrame*' AND s.dur > 0
    AND (m.gesture GLOB '*-shade' OR m.gesture GLOB '*-expand' OR m.gesture GLOB '*-collapse')
), pieces AS (
  SELECT f.id, st.state, st.cpu,
    min(f.ts + f.dur, st.ts + st.dur) - max(f.ts, st.ts) AS ns
  FROM frames f JOIN thread_state st ON st.utid = f.utid
    AND st.ts < f.ts + f.dur AND st.dur > 0 AND st.ts + st.dur > f.ts
)
SELECT f.gesture, f.ts, f.name, f.dur / 1e6 AS doframe_ms,
  sum(CASE WHEN p.state IN ('R', 'R+') THEN p.ns ELSE 0 END) / 1e6 AS runnable_ms,
  sum(CASE WHEN p.state = 'Running' AND p.cpu BETWEEN 0 AND 3 THEN p.ns ELSE 0 END) / 1e6 AS little_ms,
  sum(CASE WHEN p.state = 'Running' AND p.cpu BETWEEN 4 AND 7 THEN p.ns ELSE 0 END) / 1e6 AS big_ms,
  sum(CASE WHEN p.state NOT IN ('R', 'R+', 'Running') THEN p.ns ELSE 0 END) / 1e6 AS other_ms,
  (f.dur - coalesce(sum(p.ns), 0)) / 1e6 AS state_gap_ms
FROM frames f LEFT JOIN pieces p ON p.id = f.id
GROUP BY f.id ORDER BY f.ts;
