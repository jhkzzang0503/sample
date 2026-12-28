# 시험 묶음 release — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh release 로
# shellcheck shell=bash
# 묶음순서: 30
# 설명: release.sh — 빌드 실패면 태그 없음 + 오류 파일을 바꾼 이슈 번호 · 성공이면 빌드 → 태그 → Release  (빌드가 도는 사례만 — Git Bash · dry-run 사례는 releasedry 묶음 · #1016)
# ============================================================ release
mkgh() {   # 가짜 gh — 로그인 · 권한 · Release 모두 성공으로 답한다
  mkdir -p "$W/stub"
  cat > "$W/stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목-$3" ;;
  "pr list") cat "$STUB_PRS" ;;
  "release view") n="$(printf '%s ' "$@" | grep -oE 'board-demo-[a-z.-]+\.(jar|tar\.gz)' | head -1)"; wc -c < "$STUB_OUT/$n" | tr -d ' ' ;;
  *) exit 0 ;;
esac
EOF
  chmod +x "$W/stub/gh"
}
t_release() {
  echo "[release] 빌드 → 태그 → Release (가짜 gh)"
  mkgh; mkrepo rl || { bad "시험 레포 준비 실패"; return; }
  local R="$W/rl/work" PATHBAK="$PATH"
  export PATH="$(cd "$W/stub" && pwd):$PATH" STUB_OUT="$W/rl/work/build/qas"
  cd "$R" || return
  # qa: #7 정상 → 빌드 실패 커밋(#8 이 A.java 를 깨뜨림)
  git checkout -q qa; echo '// ok' >> frontend/src/main.ts; git commit -qam "#7 좋은 변경"
  printf '#!/bin/sh\necho "backend/src/main/java/A.java:1: error: broken"\nexit 1\n' > backend/gradlew
  echo 'broken' >> backend/src/main/java/A.java; git commit -qam "#8 깨뜨림"; git push -q origin qa
  local before; before="$(git ls-remote --tags origin | wc -l | tr -d ' ')"
  check "빌드 실패 → 종료 코드 1 · 태그 안 만듦 · 이슈 번호 표시" 1 "A.java ← #8" "태그 생성" -- bash scripts/release.sh QAS 20261204
  [ "$(git ls-remote --tags origin | wc -l | tr -d ' ')" = "$before" ] && ok "원격 태그 수 그대로" || bad "빌드 실패인데 태그가 생김"
  [ -z "$(git tag -l 'QAS-20261204-*')" ] && ok "로컬 태그도 없음" || bad "로컬 태그가 생김"
  # 고침 → 성공
  printf '#!/bin/sh\nmkdir -p build/libs; echo jar > build/libs/b.jar; exit 0\n' > backend/gradlew
  git commit -qam "#9 고침"; git push -q origin qa
  check "빌드 성공 → 태그 → Release" 0 "완료: QAS-20261204-01" "" -- bash scripts/release.sh QAS 20261204
  grep -q 'refs/tags/QAS-20261204-01$' <<< "$(git ls-remote --tags origin)" && ok "태그 QAS-20261204-01 이 원격에 있음" || bad "태그가 없음"
  grep -q "commit=$(git rev-parse origin/qa)" build/qas/build-info.txt && ok "빌드한 커밋 = 태그 커밋(qa 최신)" || bad "빌드 커밋이 다름"
  grep -q 'ref=QAS-20261204-01' build/qas/build-info.txt && ok "build-info 의 ref = 태그 이름" || bad "build-info ref 가 태그와 다름"
  # 둘째 QAS — 직전 검수 뒤 새 커밋이 있는 이슈만 「이번 신규」 (#476)
  echo '// more' >> frontend/src/main.ts; git commit -qam "#11 새 변경"; git push -q origin qa; local s11 s7; s11="$(git rev-parse HEAD)"; s7="$(git log --format=%H --grep='^#7 ' -1)"
  check "QAS 포함 — 이번 신규 · qa 에만 있음(이전부터) 두 갈래" 0 "qa 에만 있음(이전부터): #7 #8 #9" "" -- bash scripts/release.sh QAS 20261205 --dry-run
  check "QAS 포함 — 직전 검수 뒤 이슈만 신규" 0 "이번 신규: #11 " "이번 신규: #7" -- bash scripts/release.sh QAS 20261205 --dry-run
  # next-tag --commit: 빌드 뒤 qa 가 움직이면 태그하지 않음
  local old; old="$(git rev-parse origin/qa)"; git commit -q --allow-empty -m "#10 더"; git push -q origin qa
  check "빌드 뒤 qa 가 움직이면 태그하지 않음(--tip)" 1 "움직였습니다" "" -- bash scripts/next-tag.sh QAS 20261205 --create --commit "$old" --tip -m x
  check "next-tag --commit 은 qa 에 들어 있는 지난 커밋에도 태그할 수 있음(--tip 없이)" 0 "태그 생성: QAS-20261205-01" "" -- bash scripts/next-tag.sh QAS 20261205 --create --commit "$old" -m x
  git tag -d QAS-20261205-01 >/dev/null
  # 시점 방식 (#829) — QAS <번호> = 그 이슈가 qa 에 마지막으로 머지된 시점
  export STUB_PRS="$W/rl/prs.tsv"
  printf '3\tissue/11-n\t%s\tMERGED\t%s\n1\tissue/7-g\t%s\tMERGED\t%s\n' "$s11" "$s11" "$s7" "$s7" > "$STUB_PRS"
  check "QAS 11 — 그 시점까지 자동 포함 · 뒤(#10)는 다음 릴리스로 남음" 0 "다음 릴리스로 남음: #10 " "" -- bash scripts/release.sh QAS 11 20261205 --dry-run
  check "QAS 11 — 기준 커밋 = #11 머지 커밋 · 자동 포함" 0 "기준 origin/qa @ ${s11:0:8}" "" -- bash scripts/release.sh QAS 11 20261205 --dry-run
  check "QAS 7 — 기준이 직전 검수보다 앞이면 멈춤" 1 "앞이거나 같습니다" "" -- bash scripts/release.sh QAS 7 20261205 --dry-run
  check "QAS 99 — qa 에 머지된 적 없으면 멈춤" 1 "머지된 적이 없습니다" "" -- bash scripts/release.sh QAS 99 20261205 --dry-run
  printf '3\tconflict/11-qa\t%s\tOPEN\t\n' "$s11" > "$STUB_PRS"
  check "QAS — 열린 conflict/n-qa PR 이 있으면 멈춤" 1 "머지 전" "" -- bash scripts/release.sh QAS 11 20261205 --dry-run
  printf '3\tissue/11-n\t%s\tMERGED\t%s\n' "$s11" "$s11" > "$STUB_PRS"
  check "QAS 11 실제 — 태그는 기준 커밋(#11 머지)에 달리고 #10 은 빠짐" 0 "완료: QAS-20261205-01" "" -- bash scripts/release.sh QAS 11 20261205
  [ "$(git rev-parse 'QAS-20261205-01^{commit}')" = "$s11" ] && ok "태그 = 기준 커밋(qa 최신 아님)" || bad "태그가 기준 커밋이 아님"
  grep -q "commit=$s11" build/qas/build-info.txt && ok "빌드 커밋 = 기준 커밋" || bad "빌드 커밋이 기준과 다름"
  unset STUB_PRS
  export PATH="$PATHBAK"; unset STUB_OUT
  cd "$HERE" || true
}

# release.sh PROD --accept — 미리보기 뒤 구간(태그 · 빌드 · 릴리스 기록 · 이슈 댓글) 가짜 gh 로 끝까지 (#913) — 실제 레포 · 실제 릴리스 아님(레포 밖 임시 레포)
#  · 릴리스 기록의 「사람 확인으로 포함」 줄 · 이슈 댓글 문구(사람 확인 / PR 번호)
#  · 번호를 준 릴리스에서 이슈의 운영 PR 이 둘(재작업)이고 하나가 기준 시점 뒤면 시점 안의 PR 로 「포함」 기록 (#913 항목 8)
t_releaseacceptreal() {
  echo "[release] PROD --accept 실제 구간 — 릴리스 기록 · 이슈 댓글 (가짜 gh · #913)"
  mkrepo rb || { bad "시험 레포 준비 실패"; return; }
  local R="$W/rb/work" stub="$W/rb/stub" c81 c83 c85 PATHBAK="$PATH" before="$FAIL"
  mkdir -p "$stub"
  cat > "$stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목-$3" ;;
  "pr list") cat "$STUB_PRS" ;;
  "issue comment") echo "COMMENT $3 $5" >> "$STUB_LOG" ;;
  "release create") n=""; for a in "$@"; do [ "$n" = 1 ] && cp "$a" "$STUB_LOG.notes"; n=0; [ "$a" = --notes-file ] && n=1; done; exit 0 ;;
  "release view") f="$(printf '%s ' "$@" | grep -oE 'board-demo-[a-z.-]+\.(jar|tar\.gz)' | head -1)"; wc -c < "$STUB_OUT/$f" | tr -d ' ' ;;
  *) exit 0 ;;
esac
EOF
  chmod +x "$stub/gh"
  (
    cd "$R" || exit 1
    git checkout -q prod
    printf '#!/bin/sh\nmkdir -p build/libs; echo jar > build/libs/b.jar; exit 0\n' > backend/gradlew; chmod +x backend/gradlew; git add -A; git commit -qm "빌드 도우미"
    echo a81 >> backend/src/main/java/A.java; git commit -qam "#81 앱 변경"; c81="$(git rev-parse HEAD)"
    echo a84 >> backend/src/main/java/A.java; git commit -qam "#84 prod PR 없이 들어옴"
    echo a83 >> backend/src/main/java/A.java; git commit -qam "#83 앱 변경"; c83="$(git rev-parse HEAD)"
    git tag -a QAS-20261215-01 -m q; git push -q origin prod QAS-20261215-01 || exit 1
    echo a81b >> backend/src/main/java/A.java; git commit -qam "#81 재작업"; c85="$(git rev-parse HEAD)"; git push -q origin prod || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/rb/prs.tsv" STUB_LOG="$W/rb/log" STUB_OUT="$R/build/prod"
    : > "$STUB_LOG"
    # #81 의 운영 PR 이 둘 — 81(시점 앞) · 91(시점 뒤 재작업)
    printf '81\tissue/81-x\t%s\tMERGED\t%s\n91\tissue/81-r\t%s\tMERGED\t%s\n83\tissue/83-x\t%s\tMERGED\t%s\n' "$c81" "$c81" "$c85" "$c85" "$c83" "$c83" > "$STUB_PRS"
    check "PROD 83 --accept 84 실제 — 태그 · 빌드 · Release 기록까지 끝남" 0 "완료: PROD-20261215-01" "" -- bash scripts/release.sh PROD 83 --accept 84 20261215
    grep -qF -e "- 사람 확인으로 포함: #84 (prod PR 없음 · 검수 태그 포함은 확인)" "$STUB_LOG.notes" && ok "릴리스 기록 — 「사람 확인으로 포함」 줄" || bad "릴리스 기록에 「사람 확인으로 포함」 줄이 없음" "$(cat "$STUB_LOG.notes" 2>/dev/null)"
    grep -qF "COMMENT 84 prod 반영 완료 — 사람 확인으로 포함(prod PR 없음) · 태그 PROD-20261215-01" "$STUB_LOG" && ok "이슈 댓글 — 사람 확인으로 포함한 #84" || bad "#84 댓글 문구가 다름" "$(cat "$STUB_LOG")"
    grep -qF "COMMENT 83 prod 반영 완료 — PR #83 · 태그 PROD-20261215-01" "$STUB_LOG" && ok "이슈 댓글 — PR 번호가 있는 #83" || bad "#83 댓글 문구가 다름" "$(cat "$STUB_LOG")"
    grep -qF "COMMENT 81 prod 반영 완료 — PR #81 · 태그" "$STUB_LOG" && ! grep -qF "PR #91" "$STUB_LOG" "$STUB_LOG.notes" && ok "재작업 PR 이 둘이면 기준 시점 안의 PR(#81)로 기록 — 시점 뒤 PR #91 아님(항목 8)" || bad "#81 의 PR 이 시점 뒤 PR 로 기록됨" "$(cat "$STUB_LOG"; cat "$STUB_LOG.notes")"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/rb/pass"
  ) || { bad "release PROD --accept 실제 구간 시험"; return; }
  PASS="$(cat "$W/rb/pass")"
  export PATH="$PATHBAK"
}

# release.sh PROD — 묶음 PR(#1456 · pr.sh --bundle)에 든 이슈가 미리보기 뒤 구간(릴리스 기록 · 이슈 댓글)에서 이슈마다 그 PR 번호로 남는지 — 가짜 gh · 레포 밖 임시 레포
t_releasebundlereal() {
  echo "[release] PROD 묶음 PR 실제 구간 — 릴리스 기록 · 이슈 댓글 (가짜 gh · #1456)"
  mkrepo rbb || { bad "시험 레포 준비 실패"; return; }
  local R="$W/rbb/work" stub="$W/rbb/stub" c81 c83 c85 PATHBAK="$PATH" before="$FAIL"
  mkdir -p "$stub"
  cat > "$stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목-$3" ;;
  "pr list") case "$*" in *number,body*) printf '83\t%s\n' "$(printf '연결 이슈: #83\n<!-- 묶음 -->\n## 함께 들어가는 이슈 (1건)\n- #84 제목\n<!-- /묶음 -->\n' | base64 -w0)" ;; *) cat "$STUB_PRS" ;; esac ;;
  "issue comment") echo "COMMENT $3 $5" >> "$STUB_LOG" ;;
  "release create") n=""; for a in "$@"; do [ "$n" = 1 ] && cp "$a" "$STUB_LOG.notes"; n=0; [ "$a" = --notes-file ] && n=1; done; exit 0 ;;
  "release view") f="$(printf '%s ' "$@" | grep -oE 'board-demo-[a-z.-]+\.(jar|tar\.gz)' | head -1)"; wc -c < "$STUB_OUT/$f" | tr -d ' ' ;;
  *) exit 0 ;;
esac
EOF
  chmod +x "$stub/gh"
  (
    cd "$R" || exit 1
    git checkout -q prod
    printf '#!/bin/sh\nmkdir -p build/libs; echo jar > build/libs/b.jar; exit 0\n' > backend/gradlew; chmod +x backend/gradlew; git add -A; git commit -qm "빌드 도우미"
    echo a81 >> backend/src/main/java/A.java; git commit -qam "#81 앱 변경"; c81="$(git rev-parse HEAD)"
    echo a84 >> backend/src/main/java/A.java; git commit -qam "#84 prod PR 없이 들어옴"
    echo a83 >> backend/src/main/java/A.java; git commit -qam "#83 앱 변경"; c83="$(git rev-parse HEAD)"
    git tag -a QAS-20261215-01 -m q; git push -q origin prod QAS-20261215-01 || exit 1
    echo a81b >> backend/src/main/java/A.java; git commit -qam "#81 재작업"; c85="$(git rev-parse HEAD)"; git push -q origin prod || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/rbb/prs.tsv" STUB_LOG="$W/rbb/log" STUB_OUT="$R/build/prod"
    : > "$STUB_LOG"
    # #81 의 운영 PR 이 둘 — 81(시점 앞) · 91(시점 뒤 재작업)
    printf '81\tissue/81-x\t%s\tMERGED\t%s\n91\tissue/81-r\t%s\tMERGED\t%s\n83\tissue/83-x\t%s\tMERGED\t%s\n' "$c81" "$c81" "$c85" "$c85" "$c83" "$c83" > "$STUB_PRS"
    check "(정상) PROD 83 실제 — 묶음 PR #83 에 든 #84 는 --accept 없이 태그 · 빌드 · Release 기록까지 끝남" 0 "완료: PROD-20261215-01" "prod PR 이 없습니다" -- bash scripts/release.sh PROD 83 20261215
    grep -qE -e "#84 .*\(PR #83\)" "$STUB_LOG.notes" && grep -qE -e "#83 .*\(PR #83\)" "$STUB_LOG.notes" && ok "(정상) 릴리스 기록 — 묶인 #84 와 맨 위 #83 이 이슈마다 한 줄 · 둘 다 PR #83" || bad "릴리스 기록에 묶인 이슈 줄이 없음" "$(cat "$STUB_LOG.notes" 2>/dev/null)"
    grep -qF "COMMENT 84 prod 반영 완료 — PR #83 · 태그 PROD-20261215-01" "$STUB_LOG" && ok "(정상) 이슈 댓글 — 묶인 #84 에 「PR #83」" || bad "#84 댓글 문구가 다름" "$(cat "$STUB_LOG")"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/rbb/pass"
  ) || { bad "release PROD 묶음 실제 구간 시험"; return; }
  PASS="$(cat "$W/rbb/pass")"
  export PATH="$PATHBAK"
}

bundle_release() { t_release; t_releaseacceptreal; t_releasebundlereal; }
