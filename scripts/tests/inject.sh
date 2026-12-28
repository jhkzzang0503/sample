# 시험 묶음 inject — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh inject 로
# shellcheck shell=bash
# 묶음순서: 120
# 설명: guide-inject.sh — 명령 직전 지침 절 보이기 (#560) · 직접 명령 막기 · 알림 · 조각 앞머리 판정 · 승인 선행 기록 · 끄기 (#644)
# ============================================================ inject — guide-inject.sh (#560)
t_inject() {
  echo "[inject] 명령 직전 지침 절 — 처음 한 번 · 다시 보임 · 역할 · 깨져도 통과"
  local r="$W/inject" g
  mkdir -p "$r/scripts" "$r/docs/guide" "$W/inject-state"
  cp "$HERE/guide-inject.sh" "$r/scripts/guide-inject.sh"; g="$r/scripts/guide-inject.sh"
  git init -q "$r"; git -C "$r" checkout -q -b prod 2>/dev/null; git -C "$r" commit -q --allow-empty -m 초기
  cat > "$r/docs/guide/rel.md" <<'X'
### 3.5 검수 — 「QAS」

QAS 본문 첫 줄
QAS 본문 둘째 줄

### 3.7 운영

PROD 본문
X
  cat > "$r/docs/guide/org.md" <<'X'
### 3.16 운영

**1. 시작**

시작 본문

**3. 단계**

단계 본문

**4. 소통**

소통 본문
X
  cat > "$r/docs/guide/big.md" <<'X'
### 3.99 큰 절
X
  local i; for i in $(seq 1 400); do echo "아주 긴 줄 $i 가나다라마바사아자차카타파하 가나다라마바사아자차카타파하" >> "$r/docs/guide/big.md"; done
  cat > "$r/docs/guide/adm.md" <<'X'
# 관리

> 안내

**`issues.sh` 공통** — 머리 본문 확인받는 것 / 묻지 않는 것

종료 코드: 머리 끝줄

### 3.1 작성

작성 본문

### 3.12 담당

담당 본문

### 3.13 마일스톤

마일스톤 본문
X
  { echo "### 3.88 한글 긴 절"; for i in $(seq 1 100); do echo "가나다라마바사아자차카타파하가나다라마바사아자차카타파하가나다라마바사 $i"; done; echo "한글 끝줄표시"; } > "$r/docs/guide/kor.md"
  cat > "$r/scripts/guide-inject.list" <<'X'
# 시험 목록
scripts/start\.sh +next :: docs/guide/org.md :: 3.16-3 :: origin
scripts/start\.sh :: docs/guide/org.md :: 3.16-1 :: origin
scripts/release\.sh +QAS :: docs/guide/rel.md :: 3.5 :: origin
scripts/conflict\.sh :: docs/guide/rel.md :: 3.7 :: all
scripts/big\.sh :: docs/guide/big.md :: 3.99 :: all
scripts/issues\.sh +assign :: docs/guide/adm.md :: 3.12 :: origin
scripts/issues\.sh +milestone +(add|create|move|remove) :: docs/guide/adm.md :: 3.13 :: origin
scripts/issues\.sh +(check|cleanup|scope) :: docs/guide/adm.md :: 공통 :: origin
scripts/epic\.sh +(new|link|add|start|done|move|close) :: docs/guide/adm.md :: 3.1 :: origin
scripts/kor\.sh :: docs/guide/kor.md :: 3.88 :: all
scripts/issues\.sh +.*--yes :: note :: all :: --yes 는 미리보기를 본 뒤에만 :: docs/guide/adm.md 3.12
scripts/issues\.sh +check :: block :: issue :: 체크는 원래 세션 :: docs/guide/adm.md 3.12
scripts/gone\.sh :: docs/guide/none.md :: 3.1 :: all
scripts/nosec\.sh :: docs/guide/rel.md :: 3.77 :: all
@compact :: origin :: docs/ai-work-guide.md docs/guide/origin-session.md
@compact :: issue :: first-<번호>.txt · prompt-<번호>.txt
X
  export GUIDE_INJECT_STATE="$W/inject-state"
  show() { bash "$g" show --session "$1" --cmd "$2" ${3:+--role "$3"}; }

  check "처음 실행 — 그 절만 보이고 종료 10"      10 "QAS 본문 둘째 줄" "PROD 본문" -- show s1 "bash scripts/release.sh QAS" origin
  check "다시 실행 — 아무것도 안 보이고 통과"      0  "" "QAS 본문" -- show s1 "bash scripts/release.sh QAS" origin
  check "다른 세션 — 다시 보임"                    10 "QAS 본문 첫 줄" "" -- show s2 "bash scripts/release.sh QAS" origin
  check "목록에 없는 명령 — 통과"                  0  "" "본문" -- show s1 "ls -la" origin
  check "3.16-3 — 그 항목만 (1 · 4 항목 제외)"      10 "단계 본문" "소통 본문" -- show s1 "bash scripts/start.sh next 5" origin
  check "3.16-1 — start.sh next 가 아닌 start.sh"   10 "시작 본문" "단계 본문" -- show s1 "bash scripts/start.sh 5 x --from a" origin
  check "이슈 세션 — 원래 세션 전용 절은 안 보임"    0  "" "본문" -- show s3 "bash scripts/release.sh QAS" issue
  check "이슈 세션 — 모두용 절은 보임"              10 "PROD 본문" "" -- show s3 "bash scripts/conflict.sh 3" issue
  ( cd "$r" && git checkout -q -b issue/9-x ) && check "역할 생략 + 이슈 브랜치 — 이슈 세션으로 봄" 0 "" "본문" -- bash "$g" show --session s4 --cmd "bash scripts/release.sh QAS"
  ( cd "$r" && git checkout -q prod )
  # 핫픽스 브랜치(hotfix/…)의 세션도 이슈 세션으로 봄 (#1291) — 실제 목록으로 승인 · 릴리스 · 완료 처리가 막히고, 원래 세션(prod)은 전처럼 막히지 않음
  ( cd "$r" && git checkout -q -b hotfix/9-fix ) && check "역할 생략 + 핫픽스 브랜치 — (정상 #1291) 이슈 세션으로 봄(원래 세션 전용 절 안 보임)" 0 "" "본문" -- bash "$g" show --session s5 --cmd "bash scripts/release.sh QAS"
  check "핫픽스 브랜치 — (예외 #1291) 승인은 막힘(2)"      2 "[block]" "" -- env GUIDE_INJECT_LIST="$HERE/guide-inject.list" bash "$g" show --session s5 --cmd "bash scripts/review.sh approve qa pr:1 --merge"
  check "핫픽스 브랜치 — (예외 #1291) 릴리스는 막힘(2)"    2 "[block]" "" -- env GUIDE_INJECT_LIST="$HERE/guide-inject.list" bash "$g" show --session s5 --cmd "bash scripts/release.sh PROD 9"
  check "핫픽스 브랜치 — (예외 #1291) 완료 처리는 막힘(2)" 2 "[block]" "" -- env GUIDE_INJECT_LIST="$HERE/guide-inject.list" bash "$g" show --session s5 --cmd "bash scripts/issues.sh finish 9 --yes"
  rm -f "$r/../first-9.txt"; check "핫픽스 브랜치 — (예외 #1291) 첫 지시 파일이 없으면 압축 뒤 안내가 없는 파일 대신 읽을 지침을 가리킴" 0 "docs/ai-work-guide.md · docs/guide/issue-session.md" "prompt-9.txt" -- bash "$g" reset --session s5h
  ( cd "$r" && git checkout -q prod )
  check "원래 세션(prod 브랜치 · 역할 생략) — (회귀 #1291) 완료 처리는 전처럼 막히지 않음" 0 "" "[block]" -- bash -c 'GUIDE_INJECT_LIST="$2" bash "$1" show --session s6p --cmd "bash scripts/issues.sh finish 9"; [ $? != 2 ]' _ "$g" "$HERE/guide-inject.list"
  check "압축 뒤 reset — 다시 읽을 파일 안내"        0  "docs/ai-work-guide.md" "" -- bash "$g" reset --session s1 --role origin
  check "reset 뒤 — 같은 절이 다시 보임"             10 "QAS 본문 첫 줄" "" -- show s1 "bash scripts/release.sh QAS" origin
  ( cd "$r" && git checkout -q issue/9-x ); echo x > "$r/../first-9.txt"; check "reset 이슈 브랜치 — <번호> 가 9 로(첫 지시 파일이 있을 때)" 0 "first-9.txt · prompt-9.txt" "<번호>" -- bash "$g" reset --session s4; rm -f "$r/../first-9.txt"
  ( cd "$r" && git checkout -q prod )
  # #1049 — 이슈 관리 절 보이기 · 머리 단락 · 글자 기준 잘림
  check "issues.sh assign — 3.12 만 보임"            10 "담당 본문" "마일스톤 본문" -- show m1 "bash scripts/issues.sh assign 5 someone" origin
  check "issues.sh milestone add — 3.13"             10 "마일스톤 본문" "담당 본문" -- show m1 "bash scripts/issues.sh milestone add next 5" origin
  check "issues.sh milestone create — 3.13 (다른 세션)" 10 "마일스톤 본문" "" -- show m2 "bash scripts/issues.sh milestone create 12/15" origin
  check "issues.sh milestone move · remove — 3.13"    10 "마일스톤 본문" "" -- show m3 "bash scripts/issues.sh milestone move 5" origin
  check "issues.sh check — 머리 단락만 (끝줄까지)"     10 "머리 끝줄" "작성 본문" -- show m1 "bash scripts/issues.sh check 5 all --evidence x" origin
  check "머리 — 같은 세션 다시 실행은 통과"             0  "" "머리 본문" -- show m1 "bash scripts/issues.sh scope 5 --body-file f" origin
  check "본 절 뒤 --yes — 막지 않고 note 한 줄(11) · 절은 다시 안 뜸" 11 "[note] --yes 는" "머리 본문" -- show m1 "bash scripts/issues.sh scope 5 --body-file f --yes" origin
  check "본 절 뒤 다른 show 줄은 겹쳐 안 뜸(start.sh next 를 본 뒤 start.sh next)" 0 "" "시작 본문" -- bash -c 'bash "$1" show --session sn --cmd "bash scripts/start.sh next 5" --role origin >/dev/null; bash "$1" show --session sn --cmd "bash scripts/start.sh next 5" --role origin' _ "$g"
  check "issues.sh scope — 머리 (다른 세션)"           10 "머리 본문" "" -- show m4 "bash scripts/issues.sh scope 5 --body-file f" origin
  check "issues.sh cleanup — 머리 (다른 세션)"         10 "머리 본문" "" -- show m5 "bash scripts/issues.sh cleanup 5" origin
  check "epic.sh new — 3.1"                           10 "작성 본문" "머리 본문" -- show m1 "bash scripts/epic.sh new --title x --body-file f" origin
  check "epic.sh start · link · add · done · move · close — 3.1" 10 "작성 본문" "" -- show m6 "bash scripts/epic.sh close 5" origin
  check "epic.sh list · show · gather · check — 읽기 전용은 통과" 0 "" "본문" -- show m7 "bash scripts/epic.sh list" origin
  check "epic.sh show — 통과"                          0  "" "본문" -- show m7 "bash scripts/epic.sh show 5" origin
  check "이슈 세션 — issues.sh assign · epic.sh 새 줄 안 뜸" 0 "" "본문" -- show m8 "bash scripts/issues.sh assign 5 x" issue
  check "이슈 세션 — epic.sh new 안 뜸"                 0  "" "본문" -- show m8 "bash scripts/epic.sh new --title x" issue
  check "이슈 세션 — issues.sh check 는 막힘 그대로"     2  "[block] 체크는 원래 세션" "" -- show m8 "bash scripts/issues.sh check 5 all" issue
  check "한글 절(9500자 안 · 바이트로는 넘음) — C 로캘에서도 끝줄까지" 10 "한글 끝줄표시" "원문:" -- env LC_ALL=C bash "$g" show --session k1 --cmd "bash scripts/kor.sh" --role origin
  check "한글 절 — UTF-8 로캘에서도 끝줄까지"           10 "한글 끝줄표시" "원문:" -- env LC_ALL=C.UTF-8 bash "$g" show --session k2 --cmd "bash scripts/kor.sh" --role origin
  check "실제 목록 — reset 의 원래 세션 읽을 목록에 issue-admin 없음" 0 "origin-session.md" "issue-admin" -- env GUIDE_INJECT_LIST="$HERE/guide-inject.list" bash "$g" reset --session m1 --role origin
  check "실제 목록 — 이슈 세션 reset 목록은 그대로"        0  "first-<번호>.txt" "origin-session" -- env GUIDE_INJECT_LIST="$HERE/guide-inject.list" bash "$g" reset --session m9 --role issue
  # #1425 — 옮긴 절(origin-start.md)이 실제 레포에서 명령 직전에 끝 줄까지 보이고 · 압축 뒤 다시 보이고 · 압축 뒤 읽을 목록에는 없음
  local real="$HERE/guide-inject.sh"
  check "실제 레포 — start.sh 직전 3.16-1 은 origin-start.md"   10 "원문 docs/guide/origin-start.md" "원문:" -- bash "$real" show --session z1 --cmd "bash scripts/start.sh 5 x" --role origin
  check "실제 레포 — 3.16-1 끝 줄까지"                         10 "\`WORKTREE_DIR\`)로 다시 만든다." "원문:" -- bash "$real" show --session z2 --cmd "bash scripts/start.sh 5 x" --role origin
  check "실제 레포 — start.sh next 직전 3.16-3 끝 줄까지"      10 "그 줄의 \`start.sh next\` 로 만든다." "원문:" -- bash "$real" show --session z3 --cmd "bash scripts/start.sh next 5 dev" --role origin
  check "실제 레포 — 압축 뒤 읽을 목록에 origin-start 없음"    0  "docs/guide/origin-session.md" "origin-start" -- bash "$real" reset --session z1 --role origin
  check "실제 레포 — reset 뒤 3.16-1 이 다시 보임"             10 "원문 docs/guide/origin-start.md" "" -- bash "$real" show --session z1 --cmd "bash scripts/start.sh 5 x" --role origin
  # #1425 — 원래 세션이 시작 · 압축 때 읽는 목록 셋(AGENTS 17 · 공통 3장 목차 · 압축 안내)이 같음
  local root="$HERE/.." l1 l2 l3
  l1="$(grep '^@compact :: origin :: ' "$HERE/guide-inject.list" | sed 's/^.* :: //' | tr -d '\r' | tr ' ' '\n' | sort | tr '\n' ' ')"
  l2="$(grep -- '- 원래 세션: ' "$root/AGENTS.md" | sed 's/ 전부.*//' | grep -oE 'docs/[A-Za-z/_-]+\.md' | sort | tr '\n' ' ')"
  l3="$({ echo docs/ai-work-guide.md; grep '시작 · 압축 때 읽음' "$root/docs/ai-work-guide.md" | grep -oE 'docs/[A-Za-z/_-]+\.md'; } | sort | tr '\n' ' ')"
  check "실제 레포 — 원래 세션 읽을 목록: AGENTS 17 = 압축 안내"  0 "[$l1]" "" -- echo "[$l2]"
  check "실제 레포 — 원래 세션 읽을 목록: 3장 목차 = 압축 안내"   0 "[$l1]" "" -- echo "[$l3]"
  check "긴 절 — 9500자까지만 · 원문 위치"           10 "원문: docs/guide/big.md 3.99" "아주 긴 줄 400 " -- show s5 "bash scripts/big.sh" all

  # ---- 깨져도 막지 않는다 — 모두 종료 0 · 출력 없음 ----
  check "지침 파일 없음 — 통과"                      0  "" "지침" -- show s6 "bash scripts/gone.sh" all
  check "지침에 절 없음 — 통과"                      0  "" "지침" -- show s6 "bash scripts/nosec.sh" all
  check "세션 ID 없음 — 통과(한 번만을 못 지키므로 안 보임)" 0 "" "지침" -- bash "$g" show --cmd "bash scripts/release.sh QAS" --role origin
  check "명령 없음 — 통과"                           0  "" "지침" -- bash "$g" show --session s6 --role origin
  check "목록 없음 — 통과"                           0  "" "지침" -- env GUIDE_INJECT_LIST="$W/inject/없는목록" bash "$g" show --session s6 --cmd "bash scripts/release.sh QAS" --role origin
  : > "$W/inject/빈목록"
  check "빈 목록 — 통과"                             0  "" "지침" -- env GUIDE_INJECT_LIST="$W/inject/빈목록" bash "$g" show --session s6 --cmd "bash scripts/release.sh QAS" --role origin
  printf '깨진 줄\n[[[ :: x\n(( :: a :: b :: all\n' > "$W/inject/깨진목록"
  check "깨진 목록(정규식 오류 포함) — 통과"          0  "" "지침" -- env GUIDE_INJECT_LIST="$W/inject/깨진목록" bash "$g" show --session s6 --cmd "((" --role origin
  : > "$W/inject/파일"
  check "본 기록 자리를 못 만듦 — 통과(보이면 반복되므로 안 보임)" 0 "" "지침" -- env GUIDE_INJECT_STATE="$W/inject/파일/x" bash "$g" show --session s7 --cmd "bash scripts/release.sh QAS" --role origin
  check "알 수 없는 하위 명령 — 통과"                0  "" "" -- bash "$g" nope --x
  check "check — 없는 파일 · 절을 알림(종료 1)"      1  "없는 절: docs/guide/none.md 3.1" "" -- bash "$g" check
}

# ============================================================ inject2 — 막기 · 알림 · 조각 판정 (#644)
t_inject2() {
  echo "[inject] 직접 명령 막기 · 알림 · 조각 앞머리 판정 · 승인 선행 · 끄기"
  local r="$W/inject2" g
  mkdir -p "$r/scripts" "$r/docs/guide" "$W/inject2-state"
  cp "$HERE/guide-inject.sh" "$r/scripts/guide-inject.sh"; g="$r/scripts/guide-inject.sh"
  git init -q "$r"; git -C "$r" checkout -q -b prod 2>/dev/null; git -C "$r" commit -q --allow-empty -m 초기
  printf '### 3.10 브리핑\n\n브리핑 본문\n' > "$r/docs/guide/rel.md"
  printf '# 근거\n' > "$r/docs/g.md"
  cat > "$r/scripts/guide-inject.list" <<'X'
scripts/review\.sh +approve :: block :: issue :: 이슈 세션은 승인 못 함 :: docs/g.md 1장
scripts/review\.sh +approve :: need:brief :: origin :: 먼저 브리핑 :: docs/g.md 3.10
scripts/review\.sh +brief :: record:brief :: origin
scripts/review\.sh +brief :: docs/guide/rel.md :: 3.10 :: origin
scripts/release\.sh +.*--dry-run :: pass :: issue
scripts/release\.sh +QAS :: block :: issue :: 이슈 세션은 릴리스 못 함 :: docs/g.md 3.16
gh +pr +merge :: block :: all :: scripts/review.sh approve 로 :: docs/g.md 1장 11
gh +pr +create :: block :: all :: scripts/pr.sh 로 :: docs/g.md 3.3
gh +issue +list :: note :: all :: scripts/issues.sh list 로 :: docs/g.md 3.11
scripts/start\.sh :: docs/guide/rel.md :: 3.10 :: all
X
  export GUIDE_INJECT_STATE="$W/inject2-state"
  show() { bash "$g" show --session "$1" --cmd "$2" ${3:+--role "$3"}; }

  # 오탐 — 글자만 있고 명령이 아닌 것은 걸리지 않는다 (#560 실제 사용 오탐 재현)
  check "heredoc 안의 스크립트 · gh 이름 — 통과"      0 "" "[" -- show h1 $'cat <<\'EOF\'\nscripts/start.sh gh pr merge 5\nEOF\nls' origin
  check "따옴표 안의 글 — 통과"                       0 "" "[" -- show h1 'gh issue comment 5 --body "gh pr merge 와 scripts/start.sh 설명"' origin
  check "인자로 쓴 이름 — 통과"                       0 "" "[" -- show h1 'git commit -m x && grep -n gh-pr-merge docs' origin
  check "bash scripts/… 조각 — 스크립트 안 gh 는 안 봄" 0 "" "[" -- show h1 'bash scripts/pr.sh issue/1-x 1 dev --merge' issue
  # 직접 명령 막기 — 어디에 붙어 있어도 조각의 앞머리면 걸린다
  check "gh pr merge — 막고 대신 쓸 것을 알림(2)"      2 "[block] scripts/review.sh approve" "" -- show h2 'gh pr merge 5 --squash' origin
  check "cd … && gh pr merge — 조각으로 나눠 막음"     2 "[block]" "" -- show h2 'cd /x && gh pr merge 5' origin
  check "느린 길(GNU awk 아님) — 직접 명령은 그대로 막힘(2)"  2 "[block] scripts/review.sh approve" "" -- env GUIDE_INJECT_SLOW=1 bash "$g" show --session h3 --cmd 'cd /x && gh pr merge 5' --role origin
  check "느린 길 — 목록에 없는 명령은 통과(0)"                  0 "" "[" -- env GUIDE_INJECT_SLOW=1 bash "$g" show --session h3 --cmd 'ls -la | wc -l' --role origin
  check "앞에 NAME=값 — 막음"                          2 "[block]" "" -- show h2 'GH_X=1 gh pr merge 5' issue
  check "\$(gh pr create …) — 막음"                    2 "[block] scripts/pr.sh" "" -- show h2 'echo $(gh pr create --title x)' origin
  check "막기는 같은 명령을 다시 실행해도 막힘"          2 "[block]" "" -- show h2 'gh pr merge 5' origin
  # 역할
  check "이슈 세션 release.sh QAS — 막음"              2 "[block] 이슈 세션은 릴리스" "" -- show h3 'bash scripts/release.sh QAS' issue
  check "이슈 세션 release.sh --dry-run — 통과"         0 "" "[" -- show h3 'bash scripts/release.sh QAS --dry-run' issue
  # 승인 선행 기록
  check "원래 세션 approve — brief 기록 없으면 막음"     2 "[block] 먼저 브리핑" "" -- show a1 'bash scripts/review.sh approve qa pr:1' origin
  check "이슈 세션 approve — 항상 막음"                 2 "[block] 이슈 세션은 승인" "" -- show a1 'bash scripts/review.sh approve qa pr:1' issue
  check "brief — 절 보임(10) · 기록도 남김"             10 "[show]" "" -- show a1 'bash scripts/review.sh brief --dialog' origin
  check "같은 세션 approve — brief 기록 있어 통과"        0 "" "[" -- show a1 'bash scripts/review.sh approve qa pr:1' origin
  check "다른 세션 approve — 기록 없어 막음"             2 "[block]" "" -- show a2 'bash scripts/review.sh approve qa pr:1' origin
  bash "$g" reset --session a1 --role origin >/dev/null
  check "압축 뒤에도 brief 기록은 남음"                  0 "" "[" -- show a1 'bash scripts/review.sh approve qa pr:1' origin
  # 카드 준비 명령(#1355)이 만든 카드도 브리핑함 — 실제 목록 · --check · -h 만으로는 아님
  real() { env GUIDE_INJECT_LIST="$HERE/guide-inject.list" bash "$g" show --session "$1" --cmd "$2" --role origin; }
  real c1 'bash scripts/card-ready.sh 5 --check' >/dev/null 2>&1; real c1 'bash scripts/card-ready.sh -h' >/dev/null 2>&1
  check "card-ready --check · -h 만 → approve 막음"       2 "[block]" "" -- real c1 'bash scripts/review.sh approve qa pr:1'
  real c2 'bash scripts/card-ready.sh 5 --shot' >/dev/null 2>&1
  check "card-ready 로 카드 → approve 통과"                0 "" "[block]" -- real c2 'bash scripts/review.sh approve qa pr:1'
  unset -f real
  # 알림
  check "알림 줄 — 막지 않고 한 줄 · 종료 11"            11 "[note] scripts/issues.sh list 로" "" -- show n1 'gh issue list --limit 3' origin
  check "알림과 막기가 함께면 막기가 이김"               2 "[block]" "" -- show n1 'gh issue list && gh pr merge 5' origin
  # #560 show 동작 그대로 — 조각 판정으로도 처음 한 번 · 다시 통과
  check "show — 처음 한 번 보이고 10"                   10 "브리핑 본문" "" -- show s1 'cd /x && bash scripts/start.sh 5 x' origin
  check "show — 다시 실행하면 통과"                      0 "" "브리핑" -- show s1 'bash scripts/start.sh 5 x' origin
  # 끄기 · 오류는 통과
  check "끄는 변수(환경) — 통과"                         0 "" "[" -- env GUIDE_INJECT_OFF=1 bash "$g" show --session o1 --cmd 'gh pr merge 5' --role origin
  check "명령 줄 앞에 붙인 끄는 변수 — 무효(막음)"       2 "[block]" "" -- show o1 'GUIDE_INJECT_OFF=1 gh pr merge 5' origin
  check "세션 ID 없어도 막기는 동작"                     2 "[block]" "" -- bash "$g" show --cmd 'gh pr merge 5' --role origin
  check "세션 ID 없으면 선행 조건은 통과"                0 "" "[" -- bash "$g" show --cmd 'bash scripts/review.sh approve qa pr:1' --role origin
  printf '깨진 줄\n(( :: block :: all :: x :: y\nscripts/x :: block\n' > "$r/깨진"
  check "깨진 목록 — 통과"                               0 "" "[block]" -- env GUIDE_INJECT_LIST="$r/깨진" bash "$g" show --session o2 --cmd 'gh pr merge 5' --role origin
  # 목록 점검
  check "check — 새 목록 이상 없음"                      0 "이상 없음" "" -- env GUIDE_INJECT_LIST="$r/scripts/guide-inject.list" bash "$g" check
  printf 'gh +x :: block :: all :: 안내만\ngh +y :: block :: 아무나 :: 안내 :: docs/g.md 1\ngh +z :: note :: all :: 안내 :: docs/없는.md 1\n' > "$r/나쁜목록"
  check "check — 칸 · 역할 · 근거 파일 오류를 알림(1)"    1 "안내 · 근거 칸 없음" "" -- env GUIDE_INJECT_LIST="$r/나쁜목록" bash "$g" check
  check "check — 역할 오류"                              1 "역할 칸 오류" "" -- env GUIDE_INJECT_LIST="$r/나쁜목록" bash "$g" check
  check "check — 없는 근거 파일"                         1 "없는 근거 파일: docs/없는.md" "" -- env GUIDE_INJECT_LIST="$r/나쁜목록" bash "$g" check
}

# ============================================================ inject3 — 메시지 층 (#679)
t_inject3() {
  echo "[inject] 메시지 층 — 🟦 · 🟧 알림 · 보고 두 칸 검사 · 릴리스 질문 막기 · 깨져도 통과"
  local r="$W/inject3" g
  mkdir -p "$r/scripts" "$r/docs"
  cp "$HERE/guide-inject.sh" "$r/scripts/guide-inject.sh"; g="$r/scripts/guide-inject.sh"
  git init -q "$r"; git -C "$r" checkout -q -b prod 2>/dev/null; git -C "$r" commit -q --allow-empty -m 초기
  printf '# 근거\n' > "$r/docs/g.md"
  cat > "$r/scripts/guide-inject.list" <<'X'
@msg-in :: all :: - :: 받음 표시를 쓴다 :: docs/g.md 12
@msg-out :: all :: - :: 보냄 표시를 쓴다 :: docs/g.md 12
@report-shape :: issue :: 한 일 · 확인한 것 :: 보고 모양 :: docs/g.md 9
@report-need :: issue :: 스스로 정한 것 · 지우거나 합친 것 :: 두 칸이 있어야 한다 :: docs/g.md 16
@ask-block :: origin :: 릴리스 · 만들까요 :: 릴리스는 묻지 않는다 :: docs/g.md 0장
@open-block :: origin :: - :: 메시지로 시작한 턴이라 못 연다 :: docs/g.md 3.16-1
X
  export GUIDE_INJECT_STATE="$W/inject3-state"
  local full=$'한 일: x\n확인한 것: y\n스스로 정한 것: 없음\n지우거나 합친 것: 없음'
  local nof=$'한 일: x\n확인한 것: y\n스스로 정한 것: 없음'
  echo "$full" > "$r/full.txt"; echo "$nof" > "$r/nof.txt"

  check "msg-in — 🟦 안내 한 줄 · 종료 11"            11 "[note] 받음 표시" "" -- bash "$g" msg-in --role issue
  # (#919) 세션 열기 막기 — msg-in 이 「메시지로 시작한 턴」을 기록 · 새 사람 턴 시작(turn-human)에만 지움 · 기록이 없거나 깨져도 통과
  check "open-check — 기록 없음이면 통과"            0  "" "[block]" -- bash "$g" open-check --session S919 --role origin
  check "msg-in(세션 있음) — 기록 남기고 안내 11"      11 "[note] 받음 표시" "" -- bash "$g" msg-in --session S919 --role origin
  check "open-check — 메시지로 시작한 턴이면 막음(2)"  2  "[block] 메시지로 시작한 턴" "" -- bash "$g" open-check --session S919 --role origin
  check "open-check — 막힘 안내에 사람만 푼다는 말"     2  "사람의 다음 메시지" "" -- bash "$g" open-check --session S919 --role origin
  check "open-check — 다른 세션은 영향 없음"          0  "" "[block]" -- bash "$g" open-check --session OTHER --role origin
  check "open-check — 세션 ID 없으면 통과"            0  "" "[block]" -- bash "$g" open-check --role origin
  check "open-check — 끼어든 사람 말(기록 안 지움)이면 계속 막음" 2 "[block]" "" -- bash "$g" open-check --session S919 --role origin
  check "open-check — 끄는 변수면 통과"               0  "" "[block]" -- env GUIDE_INJECT_OFF=1 bash "$g" open-check --session S919 --role origin
  check "turn-human — 기록 지움 · 종료 0"             0  "" "" -- bash "$g" turn-human --session S919
  check "open-check — 새 사람 턴 뒤에는 통과"         0  "" "[block]" -- bash "$g" open-check --session S919 --role origin
  check "msg-in(세션 없음) — 기록 안 남김"            11 "[note] 받음 표시" "" -- bash "$g" msg-in --role origin
  check "open-check — 기록 없으면 통과(세션 없음 msg-in)" 0 "" "[block]" -- bash "$g" open-check --session NONE --role origin
  check "turn-human — 세션 ID 없어도 종료 0"          0  "" "" -- bash "$g" turn-human
  check "msg-out — 🟧 안내 한 줄 · 종료 11"           11 "[note] 보냄 표시" "" -- bash "$g" msg-out --role origin
  check "두 칸 없는 보고 — 막음(2) · 빠진 칸을 알림"    2  "빠진 칸: 「지우거나 합친 것」" "" -- bash "$g" send-check --role issue --text "$nof"
  check "두 칸 없는 보고(파일) — 막음"                2  "[block]" "" -- bash "$g" send-check --role issue --text-file "$r/nof.txt"
  check "두 칸이 있으면(「없음」 포함) — 통과"          0  "" "[block]" -- bash "$g" send-check --role issue --text "$full"
  check "보고 모양이 아닌 메시지 — 통과"               0  "" "[block]" -- bash "$g" send-check --role issue --text "작업 폴더로 이동 요청함"
  check "원래 세션의 메시지 — 두 칸 검사 안 함"         0  "" "[block]" -- bash "$g" send-check --role origin --text "$nof"
  check "릴리스 + 만들까요 질문 — 막음(2)"            2  "[block] 릴리스는 묻지 않는다" "" -- bash "$g" ask-check --role origin --text "검수 릴리스 만들까요?"
  check "릴리스만 있는 질문 — 통과"                    0  "" "[block]" -- bash "$g" ask-check --role origin --text "릴리스 담당이 누구인가요?"
  check "만들까요만 있는 질문 — 통과"                  0  "" "[block]" -- bash "$g" ask-check --role origin --text "PR 을 만들까요?"
  check "이슈 세션의 질문 — 검사 안 함"                0  "" "[block]" -- bash "$g" ask-check --role issue --text "릴리스 만들까요"
  check "끄는 변수(환경) — 통과"                       0  "" "[block]" -- env GUIDE_INJECT_OFF=1 bash "$g" ask-check --role origin --text "릴리스 만들까요"
  # (#913) 보고 틀(pr.sh)이 실제 guide-inject.list 의 보고 조건 낱말을 모두 칸으로 가진다 — 틀에서 칸을 지워도 「보고 모양 아님」으로 지나가던 틈
  local shape w miss=""
  shape="$(awk -F' :: ' '$1 == "@report-shape" { print $3 }' "$HERE/guide-inject.list")"
  while IFS= read -r w; do [ -z "$w" ] || grep -qE "echo \"$w( |:)" "$HERE/pr.sh" || miss="$miss $w"; done < <(printf '%s\n' "$shape" | sed 's/ · /\n/g')
  [ -n "$shape" ] && [ -z "$miss" ] && ok "pr.sh 보고 틀 — 보고 조건 낱말($shape)이 모두 칸으로 있음(#913)" || bad "pr.sh 보고 틀에 없는 칸:${miss:- (조건 줄을 못 읽음)}" "$shape"
  # 깨져도 막지 않는다
  check "글 없음 — 통과"                               0  "" "[block]" -- bash "$g" send-check --role issue
  check "없는 글 파일 — 통과"                          0  "" "[block]" -- bash "$g" send-check --role issue --text-file "$r/없음.txt"
  check "목록 없음 — 통과"                             0  "" "[" -- env GUIDE_INJECT_LIST="$r/없는목록" bash "$g" ask-check --role origin --text "릴리스 만들까요"
  printf '깨진 줄\n@ask-block :: origin\n@report-shape\n@report-need :: issue :: - :: x\n' > "$r/깨진"
  check "깨진 목록 — 통과"                             0  "" "[block]" -- env GUIDE_INJECT_LIST="$r/깨진" bash "$g" ask-check --role origin --text "릴리스 만들까요"
  check "깨진 목록(두 칸 줄) — 통과"                    0  "" "[block]" -- env GUIDE_INJECT_LIST="$r/깨진" bash "$g" send-check --role issue --text "$nof"
  check "깨진 목록 msg-in — 통과"                      0  "" "[" -- env GUIDE_INJECT_LIST="$r/깨진" bash "$g" msg-in --role issue
  # 목록 점검
  check "check — 새 @ 줄 이상 없음"                    0  "이상 없음" "" -- env GUIDE_INJECT_LIST="$r/scripts/guide-inject.list" bash "$g" check
  printf '@ask-block :: 아무나 :: 릴리스 :: 안내 :: docs/g.md 1\n@report-need :: issue :: - :: 안내 :: docs/g.md 1\n@msg-in :: all :: - :: 안내 :: docs/없는.md 1\n' > "$r/나쁜목록"
  check "check — @ 줄 역할 · 낱말 · 근거 파일 오류"      1  "역할 칸 오류" "" -- env GUIDE_INJECT_LIST="$r/나쁜목록" bash "$g" check
  check "check — 낱말 칸 없음"                         1  "낱말 칸 없음" "" -- env GUIDE_INJECT_LIST="$r/나쁜목록" bash "$g" check
  check "check — 없는 근거 파일"                       1  "없는 근거 파일: docs/없는.md" "" -- env GUIDE_INJECT_LIST="$r/나쁜목록" bash "$g" check
}

# ============================================================ inject4 — 역할 기록 (#1385)
t_inject4() {
  echo "[inject] 역할 기록 — 원래 레포 폴더에 남은 이슈 세션 막기 · 압축 뒤 안내 · 원래 세션은 그대로 · 기록이 없거나 깨지면 전과 같음"
  local r="$W/inject4" g wt="$W/inject4-wt" st="$W/inject4-state" first next m1 m2 c
  mkdir -p "$r/scripts" "$wt" "$st"
  cp "$HERE/guide-inject.sh" "$r/scripts/guide-inject.sh"; g="$r/scripts/guide-inject.sh"
  git init -q "$r"; git -C "$r" checkout -q -b prod 2>/dev/null; git -C "$r" commit -q --allow-empty -m 초기
  echo x > "$wt/first-7.txt"; echo x > "$wt/prompt-7.txt"; echo x > "$wt/first-8.txt"
  export GUIDE_INJECT_STATE="$st" GUIDE_INJECT_LIST="$HERE/guide-inject.list"
  # 지시 글은 start.sh 가 실제로 내는 줄에서 뽑는다 — start.sh 가 모양을 바꾸면 아래 사례가 실패한다
  first="$(grep -m1 -F 'echo "#$2 이슈 세션 첫 지시 — ' "$HERE/start.sh" | sed -E 's/^ *echo "//; s/"$//')"
  next="$(grep -m1 -F 'echo "#$N 이슈 세션 지시 — $T · ' "$HERE/start.sh" | sed -E 's/^ *echo "//; s/"$//')"
  first="${first//\$2/7}"; first="${first//\$ffw/$wt/first-7.txt}"
  next="${next//\$N/7}"; next="${next//\$T/수정 · 시험}"; next="${next//\$(winpath \"\$PF\")/$wt/prompt-7.txt}"
  m1="$r/m1.txt"; printf '%s\n' "$first" > "$m1"
  m2="$r/m2.txt"; printf '원래 세션 확인(2026-12-27): 계획 승인\n%s\n' "$next" > "$m2"
  show() { bash "$g" show --session "$1" --cmd "$2"; }
  nob() { show "$1" "$2"; [ $? != 2 ]; }   # 막히지 않음(절 보이기 10 · 통과 0 은 됨)

  # 정상 — 원래 레포 폴더(prod)에 남은 이슈 세션: 첫 지시 메시지를 받으면 승인 · 릴리스 · 완료 처리 · 단계 지시가 막힌다
  check "start.sh 의 지시 글 두 모양을 뽑음(모양이 바뀌면 여기서 실패)" 0 "" "" -- bash -c '[ -n "$1" ] && [ -n "$2" ]' _ "$first" "$next"
  check "첫 지시 메시지를 받음(msg-in + 글) — 안내는 그대로 11"   11 "[note]" "" -- bash "$g" msg-in --session I1 --text-file "$m1"
  check "남은 이슈 세션 — review.sh approve 막힘(2)"            2 "이슈 세션은 승인하지 않는다" "" -- show I1 "bash scripts/review.sh approve qa pr:1 --merge"
  check "남은 이슈 세션 — release.sh 막힘(2)"                   2 "[block]" "" -- show I1 "bash scripts/release.sh QAS 7"
  check "남은 이슈 세션 — issues.sh finish 막힘(2)"             2 "[block]" "" -- show I1 "bash scripts/issues.sh finish 7 --yes"
  check "남은 이슈 세션 — start.sh next 막힘(2) · 푸는 길(기록 파일)을 알림" 2 "role-I1" "" -- show I1 "bash scripts/start.sh next 7"
  check "다음 지시(확인 줄 + 지시 줄)를 프롬프트로 받음(turn-human + 글) — 막힘" 2 "[block]" "" -- bash -c 'bash "$1" turn-human --session I2 --text-file "$2"; bash "$1" show --session I2 --cmd "bash scripts/issues.sh finish 7"' _ "$g" "$m2"
  check "기록에는 번호 · 파일 경로만(글 전문 없음)"               0 "" "이미 읽고" -- cat "$st/role-I1"
  # 정상 — 압축 뒤: 이슈 세션용 읽을 파일 안내 · 기록은 남아 계속 막힘
  check "남은 이슈 세션 reset — 이슈 세션용 안내(번호 7)"         0 "first-7.txt · prompt-7.txt" "origin-session" -- bash "$g" reset --session I1
  check "reset 뒤에도 역할 기록이 남아 막힘"                     2 "[block]" "" -- show I1 "bash scripts/issues.sh finish 7"
  # 예외 — 원래 세션: 첫 지시를 만들고(start.sh) · 보내고(send-check) · 읽어도 원래 세션 · 지시 글이 들어와도 바뀌지 않음
  nob O1 "bash scripts/start.sh new --title x --body-file f" >/dev/null 2>&1; nob O1 "bash scripts/start.sh next 7 --text 수정" >/dev/null 2>&1; nob O1 "bash scripts/start.sh next 7 --text 수정" >/dev/null 2>&1
  bash "$g" send-check --session O1 --text-file "$m1" >/dev/null 2>&1; bash "$g" msg-out --session O1 >/dev/null 2>&1
  check "원래 세션 — 첫 지시를 만들고 보내도 역할 기록 없음"       0 "" "" -- bash -c '[ ! -e "$1/role-O1" ]' _ "$st"
  check "원래 세션 — 완료 처리가 막히지 않음"                    0 "" "[block]" -- nob O1 "bash scripts/issues.sh finish 7"
  bash "$g" msg-in --session O1 --text-file "$m1" >/dev/null 2>&1
  check "원래 세션 표시가 있으면 지시 글이 들어와도 이슈 세션으로 보지 않음" 0 "" "[block]" -- nob O1 "bash scripts/issues.sh finish 7"
  bash "$g" reset --session O1 >/dev/null 2>&1; bash "$g" msg-in --session O1 --text-file "$m1" >/dev/null 2>&1
  check "압축(reset) 뒤에도 원래 세션 표시가 남음"                0 "" "[block]" -- nob O1 "bash scripts/issues.sh finish 7"
  check "원래 세션 reset — 원래 세션용 안내 그대로"               0 "origin-session.md" "first-" -- bash "$g" reset --session O1
  # 이슈 세션이 치는 start.sh ack · 도움말(-h)은 원래 세션 표시가 아니다
  for c in "bash scripts/start.sh ack 7" "bash scripts/start.sh -h" "bash scripts/start.sh next -h" "bash scripts/start.sh 7 x --help"; do show A1 "$c" >/dev/null 2>&1; show A1 "$c" >/dev/null 2>&1; done
  bash "$g" msg-in --session A1 --text-file "$m1" >/dev/null 2>&1
  check "start.sh ack · -h 만 친 세션 — 표시가 없어 지시 글로 이슈 세션이 됨" 2 "[block]" "" -- show A1 "bash scripts/issues.sh finish 7"
  # 원래 세션 표시의 다른 길 — epic.sh start · 브리핑 기록(rec:brief) · 옵션이 앞에 온 start.sh
  for c in "E1|bash scripts/epic.sh start 5 2" "E2|bash scripts/card-ready.sh 5 --shot" "E3|bash scripts/review.sh brief --dialog" "E4|bash scripts/start.sh --from local_x 7 abc"; do
    show "${c%%|*}" "${c#*|}" >/dev/null 2>&1; show "${c%%|*}" "${c#*|}" >/dev/null 2>&1; bash "$g" msg-in --session "${c%%|*}" --text-file "$m1" >/dev/null 2>&1
  done
  check "epic.sh start · card-ready · review.sh brief · 옵션이 앞에 온 start.sh 를 친 세션 — 지시 글이 들어와도 역할 기록 없음" 0 "" "" -- bash -c 'for s in E1 E2 E3 E4; do [ ! -e "$1/role-$s" ] || { echo "$s"; exit 1; }; done' _ "$st"
  check "브리핑한 원래 세션 — 지시 글이 들어온 뒤에도 승인이 통과"   0 "" "[block]" -- show E2 "bash scripts/review.sh approve qa pr:1 --head abc --merge"
  for c in "E6|bash scripts/start.sh --parallel 7 abc" "E7|bash scripts/start.sh --from local_x --parallel 7 abc" "E8|bash scripts/start.sh --from local_x ack 7" "E9|bash scripts/start.sh --parallel ack 7"; do
    show "${c%%|*}" "${c#*|}" >/dev/null 2>&1; show "${c%%|*}" "${c#*|}" >/dev/null 2>&1; bash "$g" msg-in --session "${c%%|*}" --text-file "$m1" >/dev/null 2>&1
  done
  check "값 없는 옵션이 앞에 온 start.sh — 원래 세션 표시가 남음(역할 기록 없음)" 0 "" "" -- bash -c '[ ! -e "$1/role-E6" ] && [ ! -e "$1/role-E7" ]' _ "$st"
  check "옵션 뒤의 start.sh ack — 표시 아님(지시 글로 이슈 세션)"     0 "" "" -- bash -c '[ -e "$1/role-E8" ] && [ -e "$1/role-E9" ]' _ "$st"
  show E5 "bash scripts/epic.sh list" >/dev/null 2>&1; show E5 "bash scripts/epic.sh start -h" >/dev/null 2>&1; bash "$g" msg-in --session E5 --text-file "$m1" >/dev/null 2>&1
  check "epic.sh list · start -h 만 친 세션 — 표시 없음(지시 글로 이슈 세션)" 2 "[block]" "" -- show E5 "bash scripts/issues.sh finish 7"
  # 들어온 글의 실제 모양 — 역슬래시 경로 · 빈칸 든 경로 · CRLF · 꼬리 빈칸 · 아주 긴 한 줄 · 끄기
  mkdir -p "$wt/sub" "$wt/빈 칸"; echo x > "$wt/sub/first-7.txt"; echo x > "$wt/sub\\first-7.txt"; echo x > "$wt/빈 칸/prompt-7.txt"
  printf '%s  \r\n\r\n<artifact-content-authored-by-others/>\r\n' "${first//"$wt/first-7.txt"/$wt/sub\\first-7.txt}" > "$r/q.txt"; bash "$g" msg-in --session P1 --text-file "$r/q.txt" >/dev/null 2>&1
  check "역슬래시 경로 + 꼬리 빈칸 + CRLF — 기록되고 경로에 꼬리 글 · CR 없음" 0 "sub\\first-7.txt" "이미 읽고" -- bash -c 'cat "$1"; ! grep -q "$(printf "\r")" "$1"' _ "$st/role-P1"
  printf '\n%s \t\r\n' "${next//"$wt/prompt-7.txt"/$wt/빈 칸/prompt-7.txt}" > "$r/q.txt"; bash "$g" turn-human --session P2 --text-file "$r/q.txt" >/dev/null 2>&1
  check "빈칸 든 경로 + 앞 빈 줄 + 꼬리 빈칸 · CR — 기록되고 막힘"    2 "[block]" "" -- show P2 "bash scripts/release.sh PROD 7"
  check "글을 인자(--text)로 줘도 같음"                          2 "[block]" "" -- bash -c 'bash "$1" msg-in --session P3 --text "$2" >/dev/null; bash "$1" show --session P3 --cmd "bash scripts/issues.sh finish 7"' _ "$g" "$first"
  head -c 300000 /dev/zero | tr '\0' 'x' > "$r/long.txt"; printf '\n%s\n' "$first" >> "$r/long.txt"
  check "아주 긴 한 줄 뒤의 지시 글 — 앞부분만 읽어 기록 안 함 · 종료 0" 0 "" "" -- bash -c 'bash "$1" turn-human --session P4 --text-file "$2" && [ ! -e "$3/role-P4" ]' _ "$g" "$r/long.txt" "$st"
  check "끄는 변수 — turn-human · msg-in 모두 역할을 적지 않음"     0 "" "" -- bash -c 'GUIDE_INJECT_OFF=1 bash "$1" turn-human --session P5 --text-file "$2"; GUIDE_INJECT_OFF=1 bash "$1" msg-in --session P5 --text-file "$2"; [ ! -e "$3/role-P5" ]' _ "$g" "$m1" "$st"
  check "turn-human + 글 — 「메시지로 시작한 턴」 기록은 전처럼 지움"  0 "" "[block]" -- bash -c 'bash "$1" msg-in --session P6 >/dev/null; bash "$1" turn-human --session P6 --text-file "$2"; bash "$1" open-check --session P6 --role origin' _ "$g" "$m1"
  # 보고 칸 검사 · 질문 창 검사 — 세션 ID 를 주면 역할 기록으로 정한다(없으면 전과 같음)
  check "남은 이슈 세션의 보고(세션 ID 있음) — 두 칸이 없으면 막힘(2)" 2 "빠진 칸" "" -- bash "$g" send-check --session I1 --text $'한 일: x\n확인한 것: y'
  check "세션 ID 없는 send-check — 전과 같이 통과"                0 "" "[block]" -- bash "$g" send-check --text $'한 일: x\n확인한 것: y'
  check "원래 세션의 send-check(세션 ID 있음) — 통과"             0 "" "[block]" -- bash "$g" send-check --session O1 --text $'한 일: x\n확인한 것: y'
  check "원래 세션의 릴리스 질문(세션 ID 있음) — 전처럼 막힘"       2 "[block]" "" -- bash "$g" ask-check --session O1 --text "검수 릴리스 만들까요?"
  # 예외 — 기록이 없거나 깨지면 지금과 같은 방법(브랜치)으로 정한다
  bash "$g" msg-in --session N1 >/dev/null 2>&1
  check "글 없이 온 msg-in(옛 연결) — 전과 같이 원래 세션"        0 "" "[block]" -- nob N1 "bash scripts/issues.sh finish 7"
  printf '보고 — 받은 글:\n%s\n' "$first" > "$r/q.txt"; bash "$g" msg-in --session N2 --text-file "$r/q.txt" >/dev/null 2>&1
  check "지시 글이 첫 줄이 아님(인용) — 기록 안 함"               0 "" "" -- bash -c '[ ! -e "$1/role-N2" ]' _ "$st"
  printf '%s\n' "${first//first-7.txt/first-9.txt}" > "$r/q.txt"; bash "$g" msg-in --session N3 --text-file "$r/q.txt" >/dev/null 2>&1
  printf '%s\n' "${first//first-7.txt/first-8.txt}" > "$r/q.txt"; bash "$g" msg-in --session N3 --text-file "$r/q.txt" >/dev/null 2>&1
  bash "$g" msg-in --session N3 --text-file "$r/없는글.txt" >/dev/null 2>&1; bash "$g" msg-in --text-file "$m1" >/dev/null 2>&1
  check "없는 지시 파일 · 번호가 다른 파일 · 읽지 못한 글 · 세션 ID 없음 — 기록 안 함" 0 "" "" -- bash -c '[ ! -e "$1/role-N3" ] && [ "$(ls "$1" | grep -c "^role-")" = 10 ]' _ "$st"
  printf '깨진 기록\n' > "$st/role-N4"; printf 'issue\t일곱\t%s\n' "$wt/first-7.txt" > "$st/role-N5"; : > "$st/role-N6"
  check "깨진 역할 기록(모양 다름) — 원래 세션"                   0 "" "[block]" -- nob N4 "bash scripts/issues.sh finish 7"
  check "깨진 역할 기록(번호 아님 · 빈 파일) — 원래 세션"          0 "" "[block]" -- bash -c 'bash "$1" show --session N5 --cmd "bash scripts/release.sh QAS 7"; a=$?; bash "$1" show --session N6 --cmd "bash scripts/release.sh QAS 7"; [ $a != 2 ] && [ $? != 2 ]' _ "$g"
  : > "$r/파일"
  check "기록 자리를 못 만듦 — 전과 같이 통과"                   11 "[note]" "" -- env GUIDE_INJECT_STATE="$r/파일/x" bash "$g" msg-in --session N7 --text-file "$m1"
  check "--role origin 을 주면 기록이 있어도 그 역할"             0 "" "[block]" -- bash -c 'bash "$1" show --session I1 --cmd "bash scripts/issues.sh finish 7" --role origin; [ $? != 2 ]' _ "$g"
  # 경계 — 작업 폴더로 옮긴 이슈 세션 · 보조 세션의 판정은 전과 같다(핫픽스는 t_inject 의 #1291 사례)
  check "보조 세션(prod · 기록 없음) — 원래 세션으로 봄"          0 "" "[block]" -- nob S1 "bash scripts/issues.sh finish 7"
  ( cd "$r" && git checkout -q -b issue/9-x ); echo x > "$r/../first-9.txt"
  check "옮긴 이슈 세션(이슈 브랜치 · 기록 없음) — 전처럼 막힘"     2 "[block]" "" -- show M1 "bash scripts/issues.sh finish 9"
  check "옮긴 이슈 세션 — 원래 세션 표시가 있어도 브랜치가 먼저"    2 "[block]" "" -- show O1 "bash scripts/issues.sh finish 9"
  check "옮긴 이슈 세션 reset — 번호는 브랜치 것(9)"              0 "first-9.txt · prompt-9.txt" "first-7" -- bash "$g" reset --session I1
  rm -f "$r/../first-9.txt"; ( cd "$r" && git checkout -q prod )
  unset -f nob; unset GUIDE_INJECT_LIST
}

# ============================================================ inject5 — 자리 · 브랜치 구하기 (#1465)
t_inject5() {
  echo "[inject] 자리 · 브랜치를 바깥 프로그램 없이 — 작업 폴더 · 분리된 HEAD · 직접 읽지 못할 때 · 부르는 모양 · 기록 파일 이어 쓰기"
  local r="$W/inject5" wt="$W/inject5-wt" st="$W/inject5-state" g
  mkdir -p "$r/scripts" "$r/sub/scripts" "$r/docs" "$st"
  cp "$HERE/guide-inject.sh" "$r/scripts/"; cp "$HERE/guide-inject.sh" "$r/sub/scripts/"; g="$r/scripts/guide-inject.sh"
  printf '### 1 절\n\n절 본문\n' > "$r/docs/g.md"
  printf 'zzblk :: block :: issue :: 대신 안내 :: docs/g.md 1\nzzshw :: docs/g.md :: 1 :: all\n' > "$r/scripts/guide-inject.list"
  cp "$r/scripts/guide-inject.list" "$r/sub/scripts/"
  git init -q "$r"; git -C "$r" checkout -q -b prod 2>/dev/null; git -C "$r" add -A; git -C "$r" commit -q -m 초기
  git -C "$r" worktree add -q -b issue/5-x "$wt" 2>/dev/null
  unset GUIDE_INJECT_LIST; export GUIDE_INJECT_STATE="$st"

  check "작업 폴더(.git 이 파일)의 이슈 브랜치 — 이슈 세션으로 막힘(2)"  2 "[block]" "" -- bash "$wt/scripts/guide-inject.sh" show --session w1 --cmd zzblk
  check "원래 폴더(prod) — 원래 세션(0)"                                0 "" "[block]" -- bash "$g" show --session w2 --cmd zzblk
  check "GIT_DIR 이 이슈 작업 폴더를 가리키면 git 이 보는 대로(2)"      2 "[block]" "" -- env GIT_DIR="$r/.git/worktrees/${wt##*/}" bash "$g" show --session w3 --cmd zzblk
  git -C "$wt" checkout -q --detach
  check "분리된 HEAD — 원래 세션(0)"                                    0 "" "[block]" -- bash "$wt/scripts/guide-inject.sh" show --session w4 --cmd zzblk
  git -C "$r" checkout -q -b issue/6-y
  check ".git 이 없는 자리(직접 읽지 못함) — git 으로 되돌아가 막힘(2)"  2 "[block]" "" -- bash "$r/sub/scripts/guide-inject.sh" show --session w5 --cmd zzblk
  check "부르는 모양 — / 없이"                                          2 "[block]" "" -- bash -c 'cd "$1/scripts" && bash guide-inject.sh show --session c1 --cmd zzblk' _ "$r"
  check "부르는 모양 — 상대 경로"                                       2 "[block]" "" -- bash -c 'cd "$1" && bash scripts/guide-inject.sh show --session c2 --cmd zzblk' _ "$r"
  check "부르는 모양 — 위로 올라간 상대 경로"                           2 "[block]" "" -- bash -c 'cd "$1/docs" && bash ../scripts/guide-inject.sh show --session c3 --cmd zzblk' _ "$r"
  check "부르는 모양 — 절대 경로"                                       2 "[block]" "" -- bash "$g" show --session c4 --cmd zzblk
  check "부르는 모양 — / 에서 상대 경로"                                2 "[block]" "" -- bash -c 'cd / && bash "${1#/}" show --session c6 --cmd zzblk' _ "$g"   # Git Bash 에서만 뜻이 있다 — WSL 에서는 // 가 / 와 같아 늘 통과
  if command -v cygpath >/dev/null 2>&1; then   # 역슬래시 경로는 Windows(Git Bash)에서만 뜻이 있다
    check "부르는 모양 — 역슬래시 경로"                                 2 "[block]" "" -- bash -c 'cd "$2" && bash "$(cygpath -w "$1")" show --session c5 --cmd zzblk' _ "$g" "$st"
  else
    echo "  — 건너뜀: 역슬래시 경로 사례(Windows Git Bash 가 아님)"
  fi
  local rt="$W/inject5-rt"
  if git init -q --ref-format=reftable "$rt" 2>/dev/null; then   # reftable 은 HEAD 파일이 「.invalid」 — 옛 git 은 이 형식을 만들지 못함
    mkdir -p "$rt/scripts"; cp "$r/scripts/"* "$rt/scripts/"; git -C "$rt" symbolic-ref HEAD refs/heads/issue/7-z
    check "reftable 저장소의 이슈 브랜치 — git 으로 되돌아가 막힘(2)"     2 "[block]" "" -- bash "$rt/scripts/guide-inject.sh" show --session w6 --cmd zzblk
  fi
  check "(대조) 기록이 없는 세션 — 절이 뜸(10)"                          10 "[show]" "" -- bash "$g" show --session fresh1 --cmd zzshw
  printf 'docs/g.md#1\n' > "$st/seen-local_ab-12.c_3"
  check "전에 만든 기록 파일을 이어 씀 — 본 절은 다시 안 뜸(0)"          0 "" "[show]" -- bash "$g" show --session local_ab-12.c_3 --cmd zzshw
  printf 'docs/g.md#1\n' > "$st/seen-______id_x_y"
  check "영문 밖 글자 ID — 파일 이름이 전과 같음(바이트마다 _)"          0 "" "[show]" -- env LC_ALL=C.UTF-8 bash "$g" show --session "한글id/x y" --cmd zzshw
  unset GUIDE_INJECT_STATE
}

bundle_inject() { t_inject; t_inject2; t_inject3; t_inject4; t_inject5; }
