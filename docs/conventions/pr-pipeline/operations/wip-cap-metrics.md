# WIP cap: report fields

| Field | Meaning |
|---|---|
| `countable_lane_prs` | Open lane PRs not held; null when the listing failed. |
| `held_lane_prs` | Open lane PRs held. |
| `held_oldest_age_hours` | Hours since the oldest held PR opened; null with none. |
| `held_over_alarm_count` | Held PRs older than `held-alarm-hours`. |
| `wip_cap` | The WIP cap in effect. |
| `wip_cap_source` | `computed` from the merge rate, or `config` (`limits.wip-cap`). |
| `wip_min_cap` | The floor under the computed cap. |
| `held_cap`, `held_alarm_hours` | The held buffer's cap and alarm age. |
| `merged_lane_prs_window`, `merge_rate_per_hour`, `merge_rate_window_hours`, `target_lead_time_hours` | The merge rate and its inputs. |
| `admitted_lane_prs_window`, `admission_cap`, `opened_to_merged_ratio` | Lane PRs opened in the window and their cap. |
| `queued_issues`, `queued_total` | Queued issues with no open lane PR and no blocker that still blocks (at most 30 blocker reads; an unread issue counts), and those plus the held lane PRs; null when a read failed. |
| `queued_cap`, `admission_factor`, `admission_min_per_hour` | The queued cap and its inputs. |
| `wip_over`, `held_over`, `admission_over`, `queued_over`, `held_alarm` | Which limit is crossed. |
| `alert` | Any of the five. |
| `pause_from`, `paused` | The pause date and whether the lane pauses now. |
| `pause_reason` | `wip` while paused; null otherwise. |
| `pause_basis` | `read` from this run's reads; `unknown` when a read the pause depends on failed, so the run holds. |
| `admission_open`, `admission_reason`, `admission_room` | Whether new admissions are open; `queued`, `search-incomplete` or `config-unreadable` while paused, null otherwise; admissions left before the cap, null when nothing gates them. |
| `admission_basis` | `read`; `fail-open` when the queued count could not be read; `search-incomplete` when a search answered `incomplete_results: true`; `config-unreadable` when the base config could not be read; otherwise `not-read` under `reads: pause`. |
