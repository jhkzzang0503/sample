# 시험 묶음 gatelog — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh gatelog 로
# shellcheck shell=bash
# 묶음순서: 125
# 설명: gate-log.sh — 잡은 것 기록 (#891) · 한 줄 덧붙이기 · 같은 날 같은 줄 한 번만 · 건수 표 · 기록을 못 써도 경고만 · 검사로 멈출 때 기록이 남음(pr.sh · guide-inject.sh)
# ============================================================ gatelog — gate-log.sh (#891)
t_gatelog() {
  echo "[gatelog] 잡은 것 기록 — 덧붙임 · 표 · 못 써도 통과 · 실제 도구가 남김"
  local r="$W/gl" g L
  mkdir -p "$r/scripts"
  cp "$HERE/gate-log.sh" "$r/scripts/gate-log.sh"; g="$r/scripts/gate-log.sh"; L="$W/gl-log.tsv"
  export GATE_LOG_FILE="$L"
  # 덧붙이기 — 6칸(날짜 · 도구 · 검사 · #이슈 · 결과 · 사유) 한 줄
  check "add — 한 줄 덧붙임"                           0  "" "" -- bash "$g" add pr.sh 혼입 891 막음 "혼입 검사 실패"
  check "기록 — 6칸 · #이슈 · 결과"                    0  "" "" -- bash -c '[ "$(awk -F"\t" "NF==6 && \$4==\"#891\" && \$5==\"막음\"" "$1" | wc -l)" = 1 ]' _ "$L"
  check "add — 사유의 탭 · 줄바꿈은 공백 · 한 줄 유지"  0  "" "" -- bash "$g" add pr.sh 보안 12 "확인 필요" $'앞\t뒤\n둘째'
  check "기록 — 줄 수 2 · 칸 수 모두 6"                0  "" "" -- bash -c '[ "$(wc -l < "$1")" = 2 ] && [ "$(awk -F"\t" "NF!=6" "$1" | wc -l)" = 0 ]' _ "$L"
  check "add --once — 같은 날 같은 줄은 안 더함"        0  "" "" -- bash -c 'bash "$1" add review.sh 카드 5 "확인 필요" x --once; bash "$1" add review.sh 카드 5 "확인 필요" x --once; [ "$(grep -c "review.sh" "$2")" = 1 ]' _ "$g" "$L"
  check "add — 결과가 막음 · 확인 필요가 아니면 거부"    2  "결과는" "" -- bash "$g" add pr.sh 혼입 1 통과 x
  # 표
  check "table — 도구 · 검사 · 결과별 건수"            0  "2	pr.sh	혼입	막음" "" -- bash -c 'bash "$1" add pr.sh 혼입 7 막음 y; bash "$1" table' _ "$g"
  check "table --since — 미래 날짜는 기록 없음"         0  "기록 없음" "" -- bash "$g" table --since 2999-01-01
  check "table — 기록 파일이 없으면 기록 없음"          0  "기록 없음" "" -- env GATE_LOG_FILE="$W/gl-없음.tsv" bash "$g" table
  # 못 써도 경고만 — 도구 결과(종료 코드)는 그대로
  : > "$W/gl-file"
  check "못 쓰면 경고만 · 종료 0"                       0  "남기지 못함" "" -- env GATE_LOG_FILE="$W/gl-file/x/log.tsv" bash "$g" add pr.sh 혼입 1 막음 x
  # 실제 도구가 남기는지 — guide-inject.sh 의 block · show 와 pr.sh 의 검사 실패 길
  local ir="$W/gl-inj"; mkdir -p "$ir/scripts" "$ir/docs"
  cp "$HERE/guide-inject.sh" "$HERE/gate-log.sh" "$ir/scripts/"
  git init -q "$ir"; git -C "$ir" checkout -q -b issue/891-x 2>/dev/null; git -C "$ir" commit -q --allow-empty -m 초기
  printf '### 3.1 절\n\n본문\n' > "$ir/docs/g.md"
  printf 'scripts/blk\\.sh :: block :: all :: 대신 이 명령 :: docs/g.md 3.1\nscripts/shw\\.sh :: docs/g.md :: 3.1 :: all\n' > "$ir/scripts/guide-inject.list"
  export GUIDE_INJECT_STATE="$W/gl-state"; : > "$L"
  check "block — 종료 2 · 출력 그대로"                  2  "[block] 대신 이 명령" "" -- bash "$ir/scripts/guide-inject.sh" show --session g1 --cmd "bash scripts/blk.sh" --role issue
  check "show — 종료 10 · 출력 그대로"                  10 "[show]" "" -- bash "$ir/scripts/guide-inject.sh" show --session g1 --cmd "bash scripts/shw.sh" --role issue
  check "기록 — block 막음 · show 확인 필요 · #891"      0  "" "" -- bash -c '[ "$(awk -F"\t" "\$2==\"guide-inject.sh\" && \$4==\"#891\"" "$1" | wc -l)" = 2 ] && grep -q "막음" "$1" && grep -q "확인 필요" "$1"' _ "$L"
  : > "$L"
  check "GUIDE_INJECT_OFF — 기록도 안 남김"             0  "" "" -- bash -c 'GUIDE_INJECT_OFF=1 bash "$1" show --session g2 --cmd "bash scripts/blk.sh" --role issue; [ ! -s "$2" ]' _ "$ir/scripts/guide-inject.sh" "$L"
  unset GATE_LOG_FILE GUIDE_INJECT_STATE
  export GATE_LOG_FILE="$W/gate-log.tsv"
}

bundle_gatelog() { t_gatelog; }
