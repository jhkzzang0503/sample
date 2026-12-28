# 시험 묶음 gatelog — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh gatelog 로
# shellcheck shell=bash
# 묶음순서: 125
# 설명: gate-log.sh — 잡은 것 기록 (#891) · 시험 장부 · 같은 열쇠면 저장 결과 재사용(#1012) · 한 줄 덧붙이기 · 같은 날 같은 줄 한 번만 · 건수 표 · 기록을 못 써도 경고만 · 검사로 멈출 때 기록이 남음(pr.sh · guide-inject.sh)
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
  t_ledger
}

# 시험 장부 · 결과 재사용 (#1012) — gate-log.sh ledger · test-scripts.sh 가 묶음 하나를 직접 돌릴 때의 재사용 · 장부
t_ledger() {
  echo "[gatelog] 시험 장부 (#1012) — 한 줄 덧붙임 · 표 · 같은 열쇠면 재사용 · 열쇠가 다르면 다시 · 레포 밖 사본은 재사용 안 함"
  local r="$W/lg" g LD L2
  mkdir -p "$r/scripts"; cp "$HERE/gate-log.sh" "$r/scripts/"; g="$r/scripts/gate-log.sh"; LD="$W/lg-ledger.tsv"
  export TEST_LEDGER_FILE="$LD"
  check "ledger add — 한 줄 덧붙임"                       0 "" "" -- bash "$g" ledger add 직접 judge 4 통과 WSL 아니오
  check "ledger add — 재사용 줄"                          0 "" "" -- bash "$g" ledger add pr.sh judge 0 통과 "Git Bash" 예
  check "ledger add — 실패 줄"                            0 "" "" -- bash "$g" ledger add 직접 check 9 실패 WSL 아니오
  check "장부 — 7칸 · 줄 수 3"                            0 "" "" -- bash -c '[ "$(wc -l < "$1")" = 3 ] && [ "$(awk -F"\t" "NF!=7" "$1" | wc -l)" = 0 ]' _ "$LD"
  check "ledger add — 결과 · 환경 · 재사용 값이 틀리면 거부" 2 "사용법" "" -- bash "$g" ledger add 직접 judge 4 성공 WSL 아니오
  check "ledger table — 묶음별 실행 · 재사용 · 시간 합 · 실패"  0 "check	1	0	9	1" "" -- bash "$g" ledger table
  check "ledger table — 재사용 줄은 시간 합에 안 더함"       0 "judge	1	1	4	0" "" -- bash "$g" ledger table
  check "ledger table --since — 미래 날짜는 기록 없음"      0 "기록 없음" "" -- bash "$g" ledger table --since 2999-01-01
  check "ledger — 기록 파일을 못 쓰면 경고만 · 종료 0"       0 "남기지 못함" "" -- env TEST_LEDGER_FILE="$W/gl-file/x/l.tsv" bash "$g" ledger add 직접 judge 1 통과 WSL 아니오
  # 장부 자리 (#1029) — pr.sh 는 git 없는 임시 사본(prod 판 scripts/)을 부른다: 사본을 레포 폴더에서 부르면 그 레포의 자리에 남고 · 어디서도 못 정하면 주의 한 줄 · 다른 레포 폴더에서는 쓰지 않는다
  local cp="$W/lg-copy" rp="$W/lg-repo" op="$W/lg-other" np="$W/lg-nogit"
  mkdir -p "$cp" "$rp/scripts" "$op" "$np"; cp "$HERE/gate-log.sh" "$HERE/gh-lib.sh" "$cp/"; cp "$HERE/gate-log.sh" "$rp/scripts/"
  git init -q "$rp" && git -C "$rp" add -A && git -C "$rp" -c user.name=t -c user.email=t@t commit -qm 초기; git init -q "$op"
  lgx() { local d="$1" w="$2"; shift 2; ( cd "$d" && env -u TEST_LEDGER_FILE -u GATE_LOG_FILE GIT_CEILING_DIRECTORIES="$W" WORKTREE_DIR="$w" bash "$cp/gate-log.sh" ledger add "$@" ); }
  check "장부 자리 — (정상) 사본을 레포 폴더에서 부르면 그 자리에 한 줄"  0 "" "주의" -- lgx "$rp" "$W/lg-wt1" pr.sh judge 3 통과 WSL 아니오
  check "장부 자리 — 한 줄 · 7칸 · 부른 곳 pr.sh"                      0 "" "" -- bash -c '[ "$(wc -l < "$1")" = 1 ] && [ "$(awk -F"\t" "NF==7 && \$2==\"pr.sh\"" "$1" | wc -l)" = 1 ]' _ "$W/lg-wt1/test-ledger.tsv"
  check "장부 자리 — (예외) 사본을 git 없는 폴더에서 부르면 주의 한 줄 · 종료 0" 0 "자리를 정하지 못해" "" -- lgx "$np" "$W/lg-wt2" pr.sh judge 3 통과 WSL 아니오
  check "장부 자리 — (예외) 다른 레포 폴더에서는 쓰지 않음"            0 "자리를 정하지 못해" "" -- lgx "$op" "$W/lg-wt3" pr.sh judge 3 통과 WSL 아니오
  check "장부 자리 — 못 정한 자리에는 파일이 안 생김"                  0 "" "" -- bash -c '[ ! -e "$1" ] && [ ! -e "$2" ]' _ "$W/lg-wt2" "$W/lg-wt3"
  # test-scripts.sh — 작은 레포(묶음 하나) · 레포 밖 사본
  local m="$W/lg-mini" T; mkdir -p "$W/lg-miniw"; export MINI_W="$W/lg-miniw"
  mkdir -p "$m/scripts/tests" "$m/docs"
  cp "$HERE/test-scripts.sh" "$HERE/test-cache.sh" "$HERE/wsl-run.sh" "$HERE/gate-log.sh" "$m/scripts/"
  # 진짜 common.sh 처럼 TEST_LEDGER_FILE 을 시험용으로 바꾼다(하위 묶음 실행이 진짜 장부에 남는지 보려고) · W 는 바깥 시험의 임시 폴더 안
  printf 'W="$MINI_W"; PASS=0 FAIL=0; SKIPF=/없음\nexport GATE_LOG_FILE="$W/gate-log.tsv" TEST_LEDGER_FILE="$W/test-ledger.tsv"\nok() { PASS=$((PASS+1)); echo "  ✅ $1"; }\n' > "$m/scripts/tests/common.sh"
  printf '# 묶음순서: 1\n# 설명: 시험용\nbundle_zz() { ok "하나"; ok "둘"; }\n' > "$m/scripts/tests/zz.sh"
  printf '# 묶음순서: 2\n# 설명: 시험용 둘\nbundle_zy() { ok "셋"; }\n' > "$m/scripts/tests/zy.sh"
  mkdir -p "$m/.github/ISSUE_TEMPLATE"; echo 'tpl' > "$m/.github/ISSUE_TEMPLATE/a.md"
  echo '# doc' > "$m/docs/a.md"
  git init -q "$m" && git -C "$m" add -A && git -C "$m" -c user.name=t -c user.email=t@t commit -qm 초기
  L2="$W/lg-ledger2.tsv"
  tsz() { local d="$1"; shift; ( cd "$d" && env -u AX_RUNNER -u TEST_SCRIPTS_INNER -u TOOL_TESTS_NO_CACHE _AX_GITBASH_INNER=1 TEST_LEDGER_FILE="$L2" "$@" bash scripts/test-scripts.sh zz ); }
  check "test-scripts — 첫 실행은 돌림 · (재사용) 없음"             0 "결과: 통과 2" "(재사용)" -- tsz "$m"
  check "test-scripts — (정상) 같은 열쇠면 (재사용) 한 줄 · 돌지 않음" 0 "(재사용) zz" "하나" -- tsz "$m"
  check "장부 — 두 줄 · 둘 다 Git Bash(지정) · 둘째는 재사용 예"          0 "" "" -- bash -c '[ "$(wc -l < "$1")" = 2 ] && [ "$(awk -F"\t" "\$3==\"zz\" && \$6==\"Git Bash(지정)\"" "$1" | wc -l)" = 2 ] && [ "$(tail -1 "$1" | cut -f7)" = 예 ]' _ "$L2"
  check "표 — 실행 1 · 재사용 1"                                    0 "zz	1	1	" "" -- env TEST_LEDGER_FILE="$L2" bash "$m/scripts/gate-log.sh" ledger table
  echo "문서 한 줄" >> "$m/docs/a.md"
  check "test-scripts — (예외) docs 가 바뀌면(커밋 전이어도) 다시 돌림"  0 "결과: 통과 2" "(재사용)" -- tsz "$m"
  check "test-scripts — (예외) TOOL_TESTS_NO_CACHE=1 이면 다시 돌림"    0 "결과: 통과 2" "(재사용)" -- tsz "$m" env TOOL_TESTS_NO_CACHE=1
  check "test-scripts — (예외) --full 은 재사용하지 않음"              0 "결과: 통과 2" "(재사용)" -- bash -c 'cd "$1" && env -u AX_RUNNER -u TEST_SCRIPTS_INNER _AX_GITBASH_INNER=1 TEST_LEDGER_FILE="$2" bash scripts/test-scripts.sh zz --full' _ "$m" "$L2"
  check "test-scripts — (예외) 저장 자리 주인이 다르면 쓰지 않음"       0 "결과: 통과 2" "(재사용)" -- bash -c 'cd "$1" && for f in .git/tool-tests-cache/branch-*; do sed -i "s/^owner .*/owner 다른사람/" "$f"; done; env -u AX_RUNNER -u TEST_SCRIPTS_INNER _AX_GITBASH_INNER=1 TEST_LEDGER_FILE="$2" bash scripts/test-scripts.sh zz' _ "$m" "$L2"
  git -C "$m" -c user.name=t -c user.email=t@t commit -qam docs >/dev/null 2>&1; : > "$L2"
  check "test-scripts — (정상 #1012) 정리: 같은 열쇠로 한 번 더 저장" 0 "결과: 통과 2" "" -- tsz "$m"
  echo "틀 한 줄" >> "$m/.github/ISSUE_TEMPLATE/a.md"
  check "test-scripts — (예외 #1012) .github 이슈 틀만 바뀌어도 다시 돌림" 0 "결과: 통과 2" "(재사용)" -- tsz "$m"
  # 실패 결과는 저장하지 않고 · 저장돼 있어도 쓰지 않는다 (우연한 실패가 다른 단계로 넘어가지 않게)
  printf '1\n' > "$W/lg-p"; printf '실패 사례\n' > "$W/lg-f"; : > "$W/lg-nof"
  check "저장 — (예외 #1012) 실패가 든 결과는 저장하지 않음" 0 "" "" -- bash -c '. "$1/scripts/test-cache.sh"; tc_write "$2/x1" "$3" "$4"; [ ! -e "$2/x1" ]' _ "$m" "$W" "$W/lg-p" "$W/lg-f"
  check "저장 — 통과 결과는 저장하고 읽음"                        0 "" "" -- bash -c '. "$1/scripts/test-cache.sh"; tc_write "$2/x2" "$3" "$4" && tc_read "$2/x2" "$2/o-p" "$2/o-f"' _ "$m" "$W" "$W/lg-p" "$W/lg-nof"
  check "저장 — (예외 #1012) 실패가 든 저장 파일은 읽지 않음"       0 "" "" -- bash -c '. "$1/scripts/test-cache.sh"; printf "tool-tests-cache %s\nowner %s\npass 1\nfail 1\n실패\nend\n" "$TC_VER" "$(tc_owner)" > "$2/x3"; ! tc_read "$2/x3" "$2/o-p" "$2/o-f"' _ "$m" "$W"
  # 여럿 · 전체 실행도 묶음마다 진짜 장부에 남긴다(common.sh 가 바꾼 시험용 장부가 아니라)
  : > "$L2"
  check "test-scripts — (정상 #1012) 묶음 여럿도 묶음마다 장부 한 줄"     0 "(재사용) zz" "" -- bash -c 'cd "$1" && env -u AX_RUNNER -u TEST_SCRIPTS_INNER -u TOOL_TESTS_NO_CACHE _AX_GITBASH_INNER=1 TEST_LEDGER_FILE="$2" bash scripts/test-scripts.sh zz zy' _ "$m" "$L2"
  check "장부 — 묶음 여럿 실행으로 두 줄(zz · zy)"                       0 "" "" -- bash -c '[ "$(wc -l < "$1")" = 2 ] && [ "$(cut -f3 "$1" | sort | tr "\n" " ")" = "zy zz " ]' _ "$L2"
  # (#1035) 진짜 장부 자리는 기록 파일(GATE_LOG_FILE) 옆 — common.sh 가 둘 다 임시 폴더로 바꿔도 하위 실행은 진짜 자리에 남기고 시험용 임시 자리에는 안 남긴다
  mkdir -p "$W/lg-realwt"; : > "$W/lg-realwt/test-ledger.tsv"
  check "test-scripts — (정상 #1035) 묶음 여럿 · 장부 자리가 기록 파일 옆이어도 묶음마다 한 줄" 0 "결과: 통과 3" "" -- bash -c 'cd "$1" && env -u AX_RUNNER -u TEST_SCRIPTS_INNER -u TOOL_TESTS_NO_CACHE -u TEST_LEDGER_FILE _AX_GITBASH_INNER=1 GATE_LOG_FILE="$2/gate-log.tsv" bash scripts/test-scripts.sh zz zy' _ "$m" "$W/lg-realwt"
  check "장부 — (#1035) 진짜 자리에 두 줄(zz · zy) · 시험용 임시 자리에는 없음" 0 "" "" -- bash -c '[ "$(wc -l < "$1/test-ledger.tsv")" = 2 ] && [ "$(cut -f3 "$1/test-ledger.tsv" | sort | tr "\n" " ")" = "zy zz " ] && [ ! -e "$2/test-ledger.tsv" ]' _ "$W/lg-realwt" "$MINI_W"
  : > "$W/lg-realwt/test-ledger.tsv"
  check "test-scripts — (정상 #1035) 전체 실행도 묶음마다 한 줄"          0 "결과: 통과 3" "" -- bash -c 'cd "$1" && env -u AX_RUNNER -u TEST_SCRIPTS_INNER -u TOOL_TESTS_NO_CACHE -u TEST_LEDGER_FILE _AX_GITBASH_INNER=1 GATE_LOG_FILE="$2/gate-log.tsv" bash scripts/test-scripts.sh' _ "$m" "$W/lg-realwt"
  check "장부 — (#1035) 전체 실행으로 두 줄"                              0 "" "" -- bash -c '[ "$(wc -l < "$1/test-ledger.tsv")" = 2 ]' _ "$W/lg-realwt"
  # test-cache.sh 가 없는 사본(일부만 복사한 시험 레포)은 재사용 · 장부 없이 그대로 돈다
  mkdir -p "$W/lg-part/scripts/tests"; cp "$HERE/test-scripts.sh" "$HERE/wsl-run.sh" "$W/lg-part/scripts/"; cp "$m/scripts/tests/common.sh" "$m/scripts/tests/zz.sh" "$W/lg-part/scripts/tests/"
  check "test-scripts — (예외 #1012) test-cache.sh 가 없으면 재사용 없이 그대로 돎" 0 "결과: 통과 2" "(재사용)" -- bash -c 'cd "$1" && env -u AX_RUNNER -u TEST_SCRIPTS_INNER _AX_GITBASH_INNER=1 bash scripts/test-scripts.sh zz' _ "$W/lg-part"
  # 레포 밖 사본 — 고치기 전 코드에서 실패하는지 보는 사본 시험이 저장 결과에 가려지지 않아야 한다
  T="$W/lg-copy"; mkdir -p "$T"; git -C "$m" archive HEAD | tar -x -C "$T"
  check "test-scripts — (예외) 레포 밖 사본은 저장 결과를 쓰지 않고 돌림"  0 "결과: 통과 2" "(재사용)" -- tsz "$T"
  check "test-scripts — tool-tests 가 부른 것(TEST_SCRIPTS_INNER)은 장부를 또 쓰지 않음" 0 "" "" -- bash -c 'n="$(wc -l < "$2")"; cd "$1" && env -u AX_RUNNER TEST_SCRIPTS_INNER=1 _AX_GITBASH_INNER=1 TEST_LEDGER_FILE="$2" bash scripts/test-scripts.sh zz >/dev/null 2>&1; [ "$(wc -l < "$2")" = "$n" ]' _ "$m" "$L2"
  unset MINI_W; export TEST_LEDGER_FILE="$W/test-ledger.tsv"
}


bundle_gatelog() { t_gatelog; }
