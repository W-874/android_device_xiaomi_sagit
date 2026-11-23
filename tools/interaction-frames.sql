-- One row per presented UI layer frame; join SF by display token for presentation time.
-- Pass to trace_processor_shell TRACE -q interaction-frames.sql; redirect CSV to file.
WITH windows AS (
  SELECT substr(name,7) AS gesture, ts, lead(ts) OVER (ORDER BY ts) AS next_ts
  FROM slice WHERE name GLOB 'sagit:*'
), frames AS (
  SELECT w.gesture, a.surface_frame_token AS token, a.ts, a.dur, a.jank_type AS app_jank,
         d.ts+d.dur AS presented, d.dur AS sf_dur, d.jank_type AS sf_jank,
         row_number() OVER (PARTITION BY w.gesture,d.display_frame_token ORDER BY a.ts DESC,a.id DESC) AS ix
  FROM windows w JOIN actual_frame_timeline_slice a ON a.ts >= w.ts
    AND a.ts < w.ts + CASE WHEN w.gesture GLOB 'home-*' OR w.gesture GLOB 'drawer-*'
                           THEN 1600000000 ELSE 650000000 END
    AND (w.next_ts IS NULL OR a.ts < w.next_ts)
  JOIN actual_frame_timeline_slice d ON d.display_frame_token=a.display_frame_token AND d.layer_name IS NULL
  WHERE a.dur>0 AND d.dur>0 AND a.present_type NOT LIKE '%Dropped%'
    AND ((w.gesture GLOB 'home-*' OR w.gesture GLOB 'drawer-*') AND a.layer_name LIKE '%QuickstepLauncher#%'
     OR (w.gesture NOT GLOB 'home-*' AND w.gesture NOT GLOB 'drawer-*') AND a.layer_name LIKE '%VRI-NotificationShade#%')
)
SELECT gesture, token, ts, dur/1e6 AS app_timeline_ms, sf_dur/1e6 AS sf_timeline_ms,
 (presented-lag(presented) OVER (PARTITION BY gesture ORDER BY presented))/1e6 AS present_interval_ms,
 app_jank, sf_jank FROM frames WHERE ix=1 ORDER BY ts;
