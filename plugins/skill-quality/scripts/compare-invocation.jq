def delta($t; $b): if $t == null or $b == null then null else $t - $b end;
def r3: . * 1000 | round / 1000;
def interval($bs; $ts; $s):
  def pos($r): [$r.cases[]? | select(.split == $s and .expect_trigger == true)];
  def hit: if .predicted == true then 1 else 0 end;
  pos($bs) as $bc | pos($ts) as $tc
  | ($bc | map(.id) | sort) as $bi
  | if $bi != ($tc | map(.id) | sort) or ($bi | length) < 2 or ($bi | unique | length) != ($bi | length)
    then null
    else ($bc | map({key: .id, value: hit}) | from_entries) as $bh
      | [$tc[] | hit - $bh[.id]] as $d
      | ($d | length) as $n
      | ($d | add / $n) as $m
      | ((($d | map(. - $m | . * .) | add) / ($n - 1)) | sqrt * 1.96 / ($n | sqrt)) as $h
      | [([$m - $h, -1] | max | r3), ([$m + $h, 1] | min | r3)] end;
def noise($i): if $i == null then null else ($i[0] <= 0 and $i[1] >= 0) end;
($b[0].skills) as $bs | ($t[0].skills) as $ts |
{
  method_baseline: $b[0].method,
  method_treatment: $t[0].method,
  skills: [
    $ts[] as $t |
    ($bs[] | select(.skill == $t.skill)) as $bb |
    def split($s):
      $bb.splits[$s] as $x | $t.splits[$s] as $y
      | interval($bb; $t; $s) as $i
      | {
          trigger_rate_baseline: $x.trigger_rate,
          trigger_rate_treatment: $y.trigger_rate,
          trigger_rate_delta: delta($y.trigger_rate; $x.trigger_rate),
          trigger_rate_delta_interval: $i,
          trigger_rate_within_noise: noise($i),
          false_trigger_rate_baseline: $x.false_trigger_rate,
          false_trigger_rate_treatment: $y.false_trigger_rate,
          false_trigger_rate_delta: delta($y.false_trigger_rate; $x.false_trigger_rate)
        };
    { skill: $t.skill, train: split("train"), validation: split("validation") }
  ]
}
