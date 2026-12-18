# 시험 묶음 inject — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh inject 로
# shellcheck shell=bash
# 묶음순서: 120
# 설명: guide-inject.sh — 명령 직전 지침 절 보이기 (한 번만 · 압축 뒤 다시 · 이슈 세션 제외 · 깨진 목록 · 지침은 막지 않고 통과 · #560)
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
  cat > "$r/scripts/guide-inject.list" <<'X'
# 시험 목록
scripts/start\.sh +next :: docs/guide/org.md :: 3.16-3 :: origin
scripts/start\.sh :: docs/guide/org.md :: 3.16-1 :: origin
scripts/release\.sh +QAS :: docs/guide/rel.md :: 3.5 :: origin
scripts/conflict\.sh :: docs/guide/rel.md :: 3.7 :: all
scripts/big\.sh :: docs/guide/big.md :: 3.99 :: all
scripts/gone\.sh :: docs/guide/none.md :: 3.1 :: all
scripts/nosec\.sh :: docs/guide/rel.md :: 3.77 :: all
@compact :: origin :: docs/ai-work-guide.md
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
  check "압축 뒤 reset — 다시 읽을 파일 안내"        0  "docs/ai-work-guide.md" "" -- bash "$g" reset --session s1 --role origin
  check "reset 뒤 — 같은 절이 다시 보임"             10 "QAS 본문 첫 줄" "" -- show s1 "bash scripts/release.sh QAS" origin
  ( cd "$r" && git checkout -q issue/9-x ); check "reset 이슈 브랜치 — <번호> 가 9 로" 0 "first-9.txt" "<번호>" -- bash "$g" reset --session s4
  ( cd "$r" && git checkout -q prod )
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

bundle_inject() { t_inject; }
