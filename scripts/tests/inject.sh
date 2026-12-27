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

bundle_inject() { t_inject; t_inject2; t_inject3; }
