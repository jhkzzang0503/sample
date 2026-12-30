# 시험 묶음 cardready — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh cardready 로
# shellcheck shell=bash
# 묶음순서: 95
# 설명: 카드 준비 명령(#1355) — 화면 시험 · 합쳐 보기 · 카드 · 치우기 (실제 git · 가짜 gh · npm · review · build)
t_cardready() {
  echo "[cardready] 카드 준비 — card-ready.sh"
  mkrepo cr || { bad "시험 레포 준비 실패"; return; }
  local d="$W/cr" work="$W/cr/work" stub="$W/cr/stub" tmp="$W/cr/tmp" out sha60 sha61 sha62 sha63 refs i pid
  mkdir -p "$stub" "$tmp/card-ready-other"
  cd "$work" || return
  git checkout -q prod
  mkdir -p frontend/e2e
  echo '{"name":"x","scripts":{"e2e":"x","app":"x"}}' > frontend/package.json
  echo '// screens' > frontend/e2e/screens.test.mjs
  git add -A; git commit -qm "#1 화면 시험"; git push -q origin prod; git push -q -f origin prod:qa
  git fetch -q origin
  branch "$work" issue/60-a origin/prod frontend/src/main.ts "#60 화면" && branch "$work" issue/61-b origin/prod backend/src/main/java/A.java "#61 서버" \
    && branch "$work" issue/62-c origin/prod frontend/src/main.ts "#62 화면" && branch "$work" issue/63-d origin/prod docs/a.md "#63 문서" || { bad "시험 브랜치 준비 실패"; return; }
  sha60="$(git rev-parse origin/issue/60-a)"; sha61="$(git rev-parse origin/issue/61-b)"; sha62="$(git rev-parse origin/issue/62-c)"; sha63="$(git rev-parse origin/issue/63-d)"
  # dev 에 든 차례는 61 → 60 · 62 는 dev 에 없음 · dev 에만 있는 앱 파일 하나
  git checkout -q -b dev origin/prod && git merge -q --no-ff -m m61 "$sha61" && git merge -q --no-ff -m m60 "$sha60" \
    && echo x > frontend/src/only-dev.ts && git add -A && git commit -qm "#9 dev 만" && git push -q origin dev || { bad "dev 준비 실패"; return; }
  git checkout -q prod
  cat > scripts/review.sh <<'EOF'
[ -z "${STUB_CARD_FAIL:-}" ] || { echo "ERROR: 가짜 카드 실패" >&2; exit 1; }
[ -z "${STUB_CARD_NOTE:-}" ] || echo "$STUB_CARD_NOTE" >&2
echo '{"questions":[{"header":"qa · #60","options":[{"preview":"카드 본문"}]}],"run":"'"${STUB_CARD_TAG:-}"'"}'
EOF
  printf 'echo BUILD >> "%s/calls"\n' "$stub" > scripts/build.sh
  cat > "$stub/gh" <<EOF
#!/usr/bin/env bash
case "\$1 \$2" in
  "auth status") exit 0 ;;
  "pr list") case " \$* " in *" --base qa "*) cat "$stub/qa.tsv" ;; *) : ;; esac ;;
  *) exit 1 ;;
esac
EOF
  cat > "$stub/npm" <<EOF
#!/usr/bin/env bash
echo "npm \$*" >> "$stub/calls"
case "\$1 \$2" in
  "ci "*) mkdir -p node_modules; : > node_modules/.package-lock.json ;;
  "run e2e")
    echo "ENV[\${E2E_ONLY:-}\${E2E_BACKEND_JAR:-}]" >> "$stub/calls"
    grep -q ADDED e2e/screens.test.mjs && echo "덧붙임 보임" >> "$stub/calls"
    [ -z "\${STUB_SLEEP:-}" ] || { : > "$stub/started"; sleep "\$STUB_SLEEP"; }
    [ -z "\${STUB_E2E_FAIL:-}" ] || { printf 'not ok 3 - 홈 숫자\n  [화면] http://x/ — 새 글 0 · 입력 Pwabc123def9\n'; exit 1; }
    echo "ok 1 - 핵심 길" ;;
esac
EOF
  printf '#!/bin/sh\necho v22.0.0\n' > "$stub/node"   # Node 판(보관 열쇠) — WSL 에 node 가 없어도 같게
  chmod +x "$stub/gh" "$stub/npm" "$stub/node"
  printf '11\tissue/60-a\t%s\n12\tissue/61-b\t%s\n13\tissue/62-c\t%s\n' "$sha60" "$sha61" "$sha62" > "$stub/qa.tsv"
  printf 'echo ADDED\n' > "$d/my.mjs"; echo '// ADDED' >> "$d/my.mjs"
  out="$work/.git/card-ready/60"
  run() { : > "$stub/calls"; env PATH="$stub:$PATH" TMPDIR="$tmp" bash "$work/scripts/card-ready.sh" "$@"; }
  left() { ls "$tmp" | tr '\n' ' '; }
  refs="$(git for-each-ref)"

  check "앱 이슈 — 시험 · 합친 판 · 카드 · 부딪힘은 안 됨(종료 1)" 1 "화면 시험: 됨" "" -- run 60
  check "합쳐 보기 — dev 에 든 차례(61 → 60) · 부딪힌 파일 · dev 와 다른 앱 파일" 0 "" "" -- bash -c '
    f="$1/merged.txt"; [ "$(grep -n "합침 PR #12" "$f" | cut -d: -f1)" -lt "$(grep -n "합침 PR #11" "$f" | cut -d: -f1)" ] \
    && grep -q "부딪힘 PR #13 issue/62-c (dev 에 없음) — frontend/src/main.ts" "$f" && grep -q "frontend/src/only-dev.ts" "$f"' _ "$out"
  check "기본은 빌드 · 그림을 하지 않음" 1 "" "" -- grep -qE "BUILD|run app" "$stub/calls"
  [ "$(git for-each-ref)" = "$refs" ] && ok "브랜치 · 원격 참조가 그대로" || bad "참조가 바뀜"
  [ "$(left)" = "card-ready-other " ] && ok "임시 폴더를 지움 · 남의 폴더는 그대로" || bad "임시 폴더" "$(left)"
  check "기준에 PR HEAD · qa · dev" 0 "" "" -- bash -c 'grep -qF "PR #11 → qa $2" "$1/basis.txt" && grep -q "^qa " "$1/basis.txt" && grep -q "^dev " "$1/basis.txt"' _ "$out" "$sha60"
  check "--check — 그대로" 0 "그대로" "" -- run 60 --check

  # 카드에 닿는 것만 (#1491)
  printf '11\tissue/60-a\t%s\n12\tissue/61-b\t%s\n' "$sha60" "$sha61" > "$stub/qa.tsv"
  check "--check — (정상 #1491) 다른 이슈 PR 만 움직이면 그대로" 0 "그대로" "참고: dev" -- run 60 --check
  moveref() { git push -q -f origin "$1" 2>/dev/null || bad "준비: push 실패 ($1) — 다음 사례를 믿을 수 없음"; }
  moveref "$sha63:refs/heads/prod"
  check "--check — (#1491) 대상이 아닌 브랜치(prod)만 움직이면 그대로 · 한 줄 알림" 0 "참고: prod 가 카드 만든 때와 다름" "달라짐" -- run 60 --check
  moveref prod:prod
  moveref "$sha63:refs/heads/dev"
  check "--check — (#1491) dev 만 움직이면 종료 0 · 한 줄 알림" 0 "참고: dev 가 화면 시험 때의 dev 와 다름" "달라짐" -- run 60 --check
  moveref dev:dev
  moveref "$sha63:refs/heads/qa"
  check "--check — (예외 #1491) 대상 브랜치(qa)가 움직이면 달라짐" 1 "달라짐" "" -- run 60 --check
  moveref prod:qa
  printf '11\tissue/60-a\t%s\n' "$sha63" > "$stub/qa.tsv"
  check "--check — (예외 #1491) 이 이슈의 PR HEAD 가 바뀌면 달라짐" 1 "달라짐" "" -- run 60 --check
  printf '12\tissue/61-b\t%s\n' "$sha61" > "$stub/qa.tsv"
  check "--check — PR 이 달라짐" 1 "달라짐" "" -- run 60 --check
  printf '11\tissue/60-a\t%s\n' "$(printf '%040d' 1)" > "$stub/qa.tsv"
  check "--check — (예외 #1491) PR 커밋을 읽지 못하면 그대로라고 하지 않음" 2 "읽지 못함" "카드 그대로" -- run 60 --check
  # 쌓은 앞 이슈의 PR (#1491) — #64 는 #61 위에 쌓음
  git checkout -q -b issue/64-e origin/issue/61-b && mkdir -p docs && echo e > docs/e.md && git add docs/e.md && git commit -qm "#64 뒤" && git push -q origin issue/64-e 2>/dev/null || bad "준비: issue/64-e 실패"; git checkout -q prod
  printf '15\tissue/64-e\t%s\n12\tissue/61-b\t%s\n' "$(git rev-parse origin/issue/64-e)" "$sha61" > "$stub/qa.tsv"
  run 64 > /dev/null 2>&1
  check "--check — (#1491) 쌓은 이슈 카드 그대로" 0 "그대로" "" -- run 64 --check
  printf '15\tissue/64-e\t%s\n12\tissue/61-b\t%s\n' "$(git rev-parse origin/issue/64-e)" "$sha63" > "$stub/qa.tsv"
  check "--check — (예외 #1491) 앞 이슈의 PR 이 바뀌면 달라짐" 1 "달라짐" "" -- run 64 --check
  printf '11\tissue/60-a\t%s\n12\tissue/61-b\t%s\n' "$sha60" "$sha61" > "$stub/qa.tsv"
  check "같은 dev 판은 다시 돌리지 않음 · 부딪힘 없으면 종료 0" 0 "같은 dev 판을" "npm ci" -- run 60
  check "다시 쓴 때는 npm 을 부르지 않음" 1 "" "" -- grep -q npm "$stub/calls"
  check "--add — 다시 돌리고 덧붙인 것을 적음" 0 "덧붙인 시험 있음 — my.mjs" "" -- run 60 --add "$d/my.mjs"
  check "덧붙인 것은 꺼낸 사본에만" 0 "" "" -- bash -c 'grep -q "덧붙임 보임" "$1/calls" && ! git -C "$2" show origin/dev:frontend/e2e/screens.test.mjs | grep -q ADDED && grep -q "덧붙인 시험 있음 — my.mjs" "$3/basis.txt"' _ "$stub" "$work" "$out"
  check "--check 는 덧붙인 기록이 있어도 그대로" 0 "그대로" "" -- run 60 --check

  export STUB_E2E_FAIL=1
  check "실패 — 시험 이름 · 화면 글 · 비밀번호 가림 · 카드는 만듦" 1 "[화면] http://x/ — 새 글 0 · 입력 Pw***" "Pwabc" -- run 60 --rerun
  check "실패한 이름 · 카드 됨 · 실패 로그에도 비밀번호 없음" 0 "" "" -- bash -c '[ -s "$1/card.json" ] && grep -q "not ok 3" "$1/e2e.log" && ! grep -q Pwabc "$1/e2e.log"' _ "$out"
  unset STUB_E2E_FAIL
  check "실패 뒤에는 옛 통과 기록을 쓰지 않음" 0 "화면 시험: 됨" "같은 dev 판" -- run 60

  local lib="$work/.git/card-ready/lib"
  [ "$(ls "$lib" | wc -l)" = 1 ] && ok "라이브러리 한 벌을 보관" || bad "보관한 벌 수" "$(ls "$lib")"
  check "보관분 — 다시 설치하지 않음" 0 "라이브러리 보관분" "npm ci" -- run 60 --rerun
  check "npm ci 를 부르지 않고 시험은 돌림" 0 "" "" -- bash -c 'grep -q "npm run e2e" "$1" && ! grep -q "npm ci" "$1"' _ "$stub/calls"
  rm -f "$lib"/*/node_modules/.package-lock.json
  check "반쯤 된 한 벌은 쓰지 않고 새로 설치" 0 "npm ci" "라이브러리 보관분" -- run 60 --rerun
  mkdir -p "$lib/남의것"
  git checkout -q dev; echo ' ' >> frontend/package-lock.json; git add frontend/package-lock.json; git commit -qm "#9 잠금 파일"; git push -q origin dev; git checkout -q prod
  check "잠금 파일이 바뀌면 새로 설치" 0 "npm ci" "라이브러리 보관분" -- run 60
  git checkout -q dev; echo ' ' >> frontend/package.json; git add frontend/package.json; git commit -qm "#9 package.json 만"; git push -q origin dev; git checkout -q prod
  check "package.json 만 바뀌어도 새로 설치" 0 "npm ci" "라이브러리 보관분" -- run 60
  [ "$(ls "$lib" | wc -l)" = 2 ] && [ -d "$lib/남의것" ] && ok "옛 벌은 지우고 한 벌만 · 이 명령이 만들지 않은 폴더는 그대로" || bad "보관 폴더" "$(ls "$lib")"

  export STUB_CARD_FAIL=1
  check "카드 실패 — 안 됨 · 종료 1 · 나머지는 끝까지" 1 "카드: 안 됨 — review.sh 종료 1" "" -- run 60
  [ ! -e "$out/card.json" ] && ok "옛 카드를 남기지 않음" || bad "옛 카드가 남음"
  unset STUB_CARD_FAIL

  export E2E_ONLY=x E2E_BACKEND_JAR=y
  check "E2E_ONLY · E2E_BACKEND_JAR 은 비우고 돌림" 0 "화면 시험: 됨" "" -- run 60 --rerun
  check "시험에 넘어간 값이 비어 있음" 0 "" "" -- grep -qxF 'ENV[]' "$stub/calls"
  unset E2E_ONLY E2E_BACKEND_JAR
  export STUB_CARD_NOTE="주의: 가짜 안내"
  check "brief 의 주의 줄을 결과에 보임" 0 "주의: 가짜 안내" "" -- run 60
  export STUB_CARD_NOTE="PR #11: 읽지 못함"
  check "읽지 못한 PR 이 있으면 카드는 안 됨" 1 "카드: 안 됨 — 읽지 못한 PR" "" -- run 60
  [ ! -e "$out/card.json" ] && ok "그 카드를 넣지 않음" || bad "카드가 남음"
  export STUB_CARD_NOTE="  □ 이슈 세션 보고의 핵심 결과를 실제 레포에서 직접 다시 돌렸는가"
  check "brief 의 다시 돌리기 안내를 결과에 보임" 0 "핵심 결과를" "" -- run 60
  unset STUB_CARD_NOTE
  # 겹쳐 돌리기 — 먼저 시작한 것(시험이 오래 걸림)이 나중에 끝나도 뒤 실행의 결과를 덮지 않음
  rm -f "$stub/started"
  env PATH="$stub:$PATH" TMPDIR="$tmp" STUB_SLEEP=4 STUB_CARD_TAG=first bash "$work/scripts/card-ready.sh" 60 --rerun --add "$d/my.mjs" > "$d/first.log" 2>&1 & pid=$!
  for ((i = 0; i < 100; i++)); do [ -e "$stub/started" ] && break; sleep 0.2; done
  run 60 > /dev/null 2>&1
  wait "$pid"; i=$?
  [ "$i" = 1 ] && grep -q "카드: 안 됨 — 겹침" "$d/first.log" && ok "겹치면 먼저 것은 안 됨 — 겹침" || bad "겹침 알림" "$i $(cat "$d/first.log")"
  [ -s "$out/card.json" ] && ! grep -q "first" "$out/card.json" && ! grep -q "덧붙인" "$out/basis.txt" && ok "남은 기준 · 카드는 뒤 실행의 것" || bad "결과가 섞임" "$(cat "$out/basis.txt")"

  printf '14\tissue/63-d\t%s\n' "$sha63" > "$stub/qa.tsv"
  check "AI 도구 이슈 — 화면 시험 안 함" 0 "화면 시험: 안 함 — AI 도구 변경" "" -- run 63
  check "옵션을 주면 빌드 · 그림" 0 "빌드: 됨" "화면 그림: 안" -- run 60 --build --shot
  check "빌드 · 그림을 실제로 부름" 0 "" "" -- bash -c 'grep -q BUILD "$1" && grep -q "npm run app" "$1"' _ "$stub/calls"

  git checkout -q dev; echo '{"name":"x","scripts":{"e2e":"x"}}' > frontend/package.json; git add frontend/package.json; git commit -qm "#9 app 없음"; git push -q origin dev; git checkout -q prod
  check "띄워 보기 명령이 없는 판 — 안 함 · 없음 · 이어 감" 0 "화면 그림: 안 함 — 없음" "" -- run 60 --shot

  mkdir -p "$tmp/card-ready-old"; echo 999999 > "$tmp/card-ready-old/pid"
  check "앞 실행이 남긴 폴더는 알리기만" 0 "앞 실행이 남긴 임시 폴더" "" -- run 60
  [ -d "$tmp/card-ready-old" ] && ok "남긴 폴더를 지우지 않음" || bad "남의 폴더를 지움"
  rm -rf "$tmp/card-ready-old"
  export STUB_SLEEP=3; rm -f "$stub/started"
  run 60 --rerun > "$d/int.log" 2>&1 & pid=$!
  for ((i = 0; i < 100; i++)); do [ -e "$stub/started" ] && break; sleep 0.2; done
  kill -TERM "$pid" 2>/dev/null; wait "$pid"
  unset STUB_SLEEP
  [ -e "$stub/started" ] && [ "$(left)" = "card-ready-other " ] && [ ! -e "$out/card.json" ] && ok "끊겨도 임시 폴더가 남지 않고 카드를 만들지 않음" || bad "끊김 뒤 남음" "$(left) $(cat "$d/int.log")"
  unset -f run left moveref
  cd "$HERE" || true
}
bundle_cardready() { t_cardready; }
