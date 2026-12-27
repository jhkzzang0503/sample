# 시험 묶음 conflict — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh conflict 로
# shellcheck shell=bash
# 묶음순서: 70
# 설명: conflict-merge.sh · pr.sh 사전 충돌 확인 · rerere (실제 git)
# ============================================================ conflict
t_conflict() {
  echo "[conflict] conflict-merge.sh · pr.sh 사전 충돌 확인 — 레포 밖 임시 레포 (실제 git)"
  mkrepo conflict || { bad "시험 레포 준비 실패"; return; }
  local work="$W/conflict/work" ok_before
  (
    cd "$work" || exit 1
    export CONFLICT_DIR="$W/conflict/cw"
    git remote get-url origin >/dev/null || exit 1
    git checkout -q prod && echo "line=base" > docs/c.md && git add -A && git commit -qm "base" && git push -q origin prod 2>/dev/null || exit 1
    git checkout -q qa && git merge -q prod && git push -q origin qa 2>/dev/null; git checkout -q -b dev qa && git push -q origin dev 2>/dev/null
    # #2 는 c.md 를 mine 으로, dev · qa 에 들어간 #1 은 같은 줄을 theirs 로
    git checkout -q -b issue/2-a prod && echo "line=mine" > docs/c.md && git commit -qam "#2 mine" && git push -q origin issue/2-a 2>/dev/null
    git checkout -q dev && echo "line=theirs" > docs/c.md && printf 'Title\n=======\n' > docs/s.md && git add -A && git commit -qm "#1 theirs" && git push -q origin dev 2>/dev/null
    git checkout -q qa && echo "line=theirs" > docs/c.md && git commit -qam "#1 theirs" && git push -q origin qa 2>/dev/null
    git checkout -q issue/2-a && git fetch -q origin
    CM="bash scripts/conflict-merge.sh"
    check "pr.sh 사전 확인 — dev 와 충돌이면 이슈 브랜치 PR 을 만들지 않음 · 충돌 파일 · conflict-merge 안내" 1 "충돌 파일: docs/c.md" "충돌 사전 확인: 없음" -- bash scripts/pr.sh issue/2-a 2 dev --dry-run
    check "conflict-merge dev — 충돌에서 멈춤 (종료 3) · 직접 풀 파일" 3 "직접 풀 파일:" "" -- $CM 2 dev
    [ -d "$CONFLICT_DIR/2-dev" ] && ok "작업 폴더가 레포 밖에 만들어짐" || bad "작업 폴더 없음"
    check "같은 임시 브랜치가 이미 있으면 멈춤 · 지우지 않음 (종료 1)" 1 "이미 있습니다" "" -- $CM 2 dev
    [ -d "$CONFLICT_DIR/2-dev" ] && ok "기존 작업 폴더가 그대로 남음" || bad "기존 작업 폴더가 지워짐"
    check "충돌 표시가 남은 채 --finish — 거부 (종료 3)" 3 "충돌 표시" "" -- $CM 2 dev --finish --no-pr
    # #504 — 먼저 git add · commit 해도 충돌 표시가 남으면 멈추고 push 하지 않음
    local d="$CONFLICT_DIR/2-dev"
    git -C "$d" add docs/c.md
    check "(#504) 표시가 남은 채 먼저 git add — 거부" 3 "충돌 표시" "push: " -- $CM 2 dev --finish --no-pr
    echo "line=resolved" > "$d/docs/c.md"
    check "(#504) add 뒤 파일만 고침(스테이징에 표시) — 거부" 3 "충돌 표시" "push: " -- $CM 2 dev --finish --no-pr
    printf 'a\n=======\nb\n' > "$d/docs/c.md"; git -C "$d" add docs/c.md
    check "(#504) 충돌한 파일에 ======= 만 남기고 git add — 거부" 3 "충돌 표시" "push: " -- $CM 2 dev --finish --no-pr
    [ -z "$(git ls-remote --heads origin conflict/2-dev)" ] && ok "(#504) 거부한 뒤 push 없음" || bad "(#504) push 됨"
    echo "line=resolved" > "$d/docs/c.md"; git -C "$d" add docs/c.md
    check "해결 후 --finish — 머지 커밋 · push · 작업 폴더 정리" 0 "push: conflict/2-dev" "" -- $CM 2 dev --finish --no-pr
    [ -n "$(git ls-remote --heads origin conflict/2-dev)" ] && ok "임시 브랜치가 push 됨" || bad "push 안 됨"
    [ "$(git log --merges --format=%s origin/conflict/2-dev -1 2>/dev/null | grep -c .)" = 1 ] && ok "머지 커밋이 하나" || bad "머지 커밋 이상"
    grep -qx "line=resolved" <<< "$(git show origin/conflict/2-dev:docs/c.md)" && ok "해결 내용이 머지 커밋에 있음" || bad "해결 내용 없음"
    # #945 — --finish 가 push 까지 끝낸 뒤 폴더 정리에서 멈췄다 다시 실행: 이미 끝난 것을 알아보고 남은 정리만 한다
    check "(#945) 끝난 뒤 --finish 다시 — 이미 끝남 · 다음 pr.sh --temp 안내 · 충돌 있던 파일 · PR 본문에 적을 것 (종료 0)" 0 "PR 본문에 적을 것" "충돌 표시" -- $CM 2 dev --finish --no-pr
    grep -qF "pr.sh issue/2-a 2 dev --temp conflict/2-dev --merge" <<< "$OUT" && ok "(#945) 다음 명령 안내" || bad "(#945) 다음 명령 없음" "$OUT"
    grep -qF "  - docs/c.md" <<< "$OUT" && grep -qF "이미 끝남" <<< "$OUT" && ok "(#945) 충돌이 있던 파일 목록" || bad "(#945) 충돌 파일 목록 없음" "$OUT"
    # 빈 폴더 + worktree 기록이 남은 실제 상태 — 만든 뒤 안의 내용 · .git 만 지운다 (prune 경로 증명)
    git worktree add -q "$CONFLICT_DIR/2-dev" conflict/2-dev && find "$CONFLICT_DIR/2-dev" -mindepth 1 -delete
    grep -qE '^worktree .*/cw/2-dev$' <<< "$(git worktree list --porcelain)" && ok "(#945) 시험 준비 — 빈 폴더 + worktree 기록 남음" || bad "(#945) 시험 준비 실패 (기록)"
    # rmdir 실패(그 폴더를 셸이 쓰는 중)를 흉내 — 이미 끝남으로 가지 않고 멈춤
    rmdir() { return 1; }; export -f rmdir
    check "(#945) 빈 폴더를 못 지우면 — 「못 지움」 안내로 멈춤 (종료 1) · 브랜치 가 아님 문구 아님" 1 "빈 폴더를 지우지 못했습니다" "가 아닙니다" -- $CM 2 dev --finish --no-pr
    unset -f rmdir
    check "(#945) 빈 해결 폴더 + worktree 기록이 남은 채 다시 — 빈 폴더만 치우고 이미 끝남" 0 "이미 끝남" "" -- $CM 2 dev --finish --no-pr
    [ ! -e "$CONFLICT_DIR/2-dev" ] && ok "(#945) 빈 폴더가 지워짐" || bad "(#945) 빈 폴더가 남음"
    grep -qE '^worktree .*/cw/2-dev$' <<< "$(git worktree list --porcelain)" && bad "(#945) worktree 기록이 남음" || ok "(#945) worktree 기록도 정리됨"
    mkdir -p "$CONFLICT_DIR/2-dev"; echo keep > "$CONFLICT_DIR/2-dev/x.txt"
    check "(#945) 해결 폴더에 파일이 있으면 이미 끝남으로 보지 않음 — 멈춤 (종료 1)" 1 "가 아닙니다" "이미 끝남" -- $CM 2 dev --finish --no-pr
    [ -f "$CONFLICT_DIR/2-dev/x.txt" ] && ok "(#945) 파일이 있는 폴더는 지우지 않음" || bad "(#945) 폴더를 지움"
    rm -rf "$CONFLICT_DIR/2-dev"
    git branch conflict/2-qa issue/2-a
    check "(#945) push 안 된 임시 브랜치 — 이미 끝남 아님 · 멈춤 (종료 1)" 1 "작업 폴더가 없습니다" "이미 끝남" -- $CM 2 qa --finish --no-pr
    git branch -q -D conflict/2-qa
    # 머지 커밋 없이 push 만 한 임시 브랜치 → 이미 끝남 아님
    git branch conflict/2-qa issue/2-a && git push -q origin conflict/2-qa 2>/dev/null
    [ -n "$(git ls-remote --heads origin conflict/2-qa)" ] && ok "(#945) 시험 준비 — 머지 커밋 없는 임시 브랜치가 push 됨" || bad "(#945) 시험 준비 실패 (push)"
    check "(#945) 머지 커밋 없이 push 만 한 임시 브랜치 — 이미 끝남 아님 · 멈춤 (종료 1)" 1 "작업 폴더가 없습니다" "이미 끝남" -- $CM 2 qa --finish --no-pr
    git push -q origin --delete conflict/2-qa 2>/dev/null; git branch -q -D conflict/2-qa
    # 충돌 표시가 든 머지 커밋을 push 한 임시 브랜치 → 이미 끝남 아님
    git checkout -q -b conflict/2-qa issue/2-a && git -c rerere.enabled=false merge -q --no-edit origin/qa >/dev/null 2>&1; git add -A && git commit -qm "표시 든 머지" && git push -q origin conflict/2-qa 2>/dev/null; git checkout -q issue/2-a
    [ -n "$(git ls-remote --heads origin conflict/2-qa)" ] && grep -q '^<<<<<<< ' <<< "$(git show conflict/2-qa:docs/c.md)" && [ -n "$(git rev-list --merges issue/2-a..conflict/2-qa)" ] && ok "(#945) 시험 준비 — 표시가 든 머지 커밋이 push 됨" || bad "(#945) 시험 준비 실패 (표시 커밋)"
    check "(#945) 충돌 표시가 든 머지 커밋을 push 한 임시 브랜치 — 이미 끝남 아님 · 멈춤 (종료 1)" 1 "작업 폴더가 없습니다" "이미 끝남" -- $CM 2 qa --finish --no-pr
    git push -q origin --delete conflict/2-qa 2>/dev/null; git branch -q -D conflict/2-qa
    # 충돌 없이 origin/qa 를 머지한 커밋이 있지만 push 하지 않은 임시 브랜치 → 이미 끝남 아님
    git checkout -q -b issue/18-n prod && echo n18 > docs/n18.md && git add docs/n18.md && git commit -qm "#18 n18" && git push -q origin issue/18-n 2>/dev/null
    git checkout -q -b conflict/18-qa issue/18-n && git merge -q --no-edit origin/qa >/dev/null 2>&1; git checkout -q issue/2-a
    [ -n "$(git rev-list --merges issue/18-n..conflict/18-qa)" ] && [ -z "$(git ls-remote --heads origin conflict/18-qa)" ] && ok "(#945) 시험 준비 — 충돌 없는 머지 커밋 · push 안 됨" || bad "(#945) 시험 준비 실패 (push 안 된 머지 커밋)"
    check "(#945) 충돌 없는 머지 커밋이 있어도 push 하지 않았으면 — 이미 끝남 아님 · 멈춤 (종료 1)" 1 "작업 폴더가 없습니다" "이미 끝남" -- $CM 18 qa --finish --no-pr
    git branch -q -D conflict/18-qa
    # (위 --finish 통과 = 충돌하지 않은 docs/s.md 의 밑줄 제목 ======= 은 정상)
    git checkout -q -b issue/7-h prod && echo "line=mine7" > docs/c.md && git commit -qam "#7 mine" && git push -q origin issue/7-h 2>/dev/null
    $CM 7 dev >/dev/null 2>&1
    git -C "$CONFLICT_DIR/7-dev" commit -qam "표시 남긴 머지" >/dev/null 2>&1
    check "(#504) 표시가 남은 채 손으로 커밋 뒤 --finish — 거부" 3 "이미 커밋에" "push: " -- $CM 7 dev --finish --no-pr
    [ -z "$(git ls-remote --heads origin conflict/7-dev)" ] && ok "(#504) 손 커밋 — push 없음" || bad "(#504) 손 커밋 push 됨"
    $CM 7 dev --abort >/dev/null 2>&1; git checkout -q issue/2-a
    # #436 — 머지 커밋 안의 새 내용 (⑤-4): 지금 conflict/2-dev 는 충돌 파일만 풀어 통과
    check "(#436) 충돌 파일만 푼 머지 커밋 → ⑤-4 통과 · 푼 파일 목록" 0 "새 내용 0건" "" -- bash scripts/check-mix.sh issue/2-a 2 --temp conflict/2-dev --target dev
    grep -qF "docs/c.md" <<< "$OUT" && ok "(#436) 충돌을 푼 파일이 목록에 나옴" || bad "(#436) 푼 파일 목록 없음" "$OUT"
    # #436 — 대상이 바뀌어 다시 풀기: 옛 브랜치가 있으면 멈추고 --remake 안내 → --remake 로 새로 만듦
    git checkout -q dev && echo more > docs/n.md && git add -A && git commit -qm "#1 더" && git push -q origin dev 2>/dev/null; git checkout -q issue/2-a
    local oldcb; oldcb="$(git ls-remote --heads origin conflict/2-dev | cut -f1)"
    check "(#436) 옛 임시 브랜치가 있으면 멈추고 --remake 안내" 1 "2 dev --remake" "" -- $CM 2 dev
    check "(#436) --remake 는 --finish 와 같이 못 씀" 1 "같이 쓰지 않습니다" "" -- $CM 2 dev --remake --finish
    git worktree add -q "$W/conflict/hold" conflict/2-dev 2>/dev/null
    check "(#436) 임시 브랜치가 작업 폴더에 체크아웃돼 있으면 --remake 는 아무것도 안 지움" 1 "아무것도 지우지 않음" "삭제:" -- $CM 2 dev --remake --no-pr
    [ "$(git ls-remote --heads origin conflict/2-dev | cut -f1)" = "$oldcb" ] && ok "(#436) 원격 옛 브랜치 그대로" || bad "(#436) 원격 브랜치가 바뀜"
    git worktree remove -f "$W/conflict/hold"
    check "(#436) --remake — 옛 브랜치를 지우고 새 dev 로 다시 (rerere 재사용 · 종료 3)" 3 "옛 원격 브랜치 삭제: conflict/2-dev ($oldcb)" "" -- $CM 2 dev --remake --no-pr
    [ -z "$(git ls-remote --heads origin conflict/2-dev)" ] && [ -f "$CONFLICT_DIR/2-dev/docs/n.md" ] && ok "(#436) 새 임시 브랜치에 새 dev 내용" || bad "(#436) 다시 만든 결과 이상"
    # #436 — 충돌이 없던 파일을 머지 커밋에 섞으면 ⑤-4 「확인」(🟡 · 통과)
    echo sneaky > "$CONFLICT_DIR/2-dev/docs/a.md"; git -C "$CONFLICT_DIR/2-dev" add docs/a.md
    $CM 2 dev --finish --no-pr >/dev/null 2>&1
    check "(#436) 충돌 없던 파일을 머지 커밋에서 바꿈 → 🟡 확인 · 통과" 0 "🟡 확인 ⑤-4 머지 커밋에 충돌이 없던 파일이 바뀜 1건" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/2-a 2 --temp conflict/2-dev --target dev
    grep -qE "^ +docs/a\.md$" <<< "$OUT" && grep -qF "새 내용 1(🟡 확인: docs/a.md)" <<< "$OUT" && ok "(#436) 바뀐 파일 목록 · 마지막 줄에 🟡 확인" || bad "(#436) 🟡 목록 · 마지막 줄 없음" "$OUT"
    # rerere — qa 의 같은 충돌은 기억한 대로 풀림(확인만)
    check "conflict-merge qa — rerere 로 풀린 파일로 나옴 (종료 3)" 3 "rerere 로 풀린 파일" "" -- $CM 2 qa
    grep -qx "line=resolved" "$CONFLICT_DIR/2-qa/docs/c.md" && ok "rerere 가 기억한 해결로 파일이 풀려 있음" || bad "rerere 해결 아님" "$(cat "$CONFLICT_DIR/2-qa/docs/c.md")"
    check "--abort — 머지만 취소 · 브랜치는 지우지 않음" 0 "머지 취소" "" -- $CM 2 qa --abort
    [ ! -d "$CONFLICT_DIR/2-qa" ] && git rev-parse --verify --quiet refs/heads/conflict/2-qa >/dev/null && ok "작업 폴더만 정리 · 브랜치는 남음" || bad "abort 결과 이상"
    check "충돌 없는 이슈 — 사전 확인 없음 · conflict-merge 도 바로 마무리" 0 "충돌 없음" "" -- bash -c "git checkout -q -b issue/3-b prod && echo x > docs/d.md && git add -A && git commit -qm '#3 d' && git push -q origin issue/3-b 2>/dev/null; $CM 3 dev --no-pr"
    # #259 — 충돌이 아닌 머지 실패(git 사용자 정보 없음)는 「충돌」이 아니라 종료 2 · git 오류 원문
    # #342 — 시스템 · 전역 git 설정(PC 마다 다른 사용자 정보)을 막아 PC 설정과 무관하게 사용자 정보가 없게 한다
    : > "$W/no-gitconfig"
    git checkout -q -b issue/5-e prod && echo x > docs/e.md && git add -A && git commit -qm '#5 e' && git push -q origin issue/5-e 2>/dev/null
    check "충돌 아닌 머지 실패(사용자 정보 없음) — 충돌 아님 · 종료 2 · 직접 풀 파일 목록 없음" 2 "충돌 아님" "직접 풀 파일" -- env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$W/no-gitconfig" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.useConfigOnly GIT_CONFIG_VALUE_0=true $CM 5 dev --no-pr
    $CM 5 dev --abort >/dev/null 2>&1   # 머지 실패 작업 폴더 정리 (다음 사례의 준비)
    check "pr.sh 사전 확인 — 충돌 없으면 한 줄만 · 멈추지 않음" 0 "충돌 사전 확인: 없음" "" -- bash scripts/pr.sh issue/3-b 3 dev --dry-run
    grep -qiE 'closes|fixes|resolves' <<< "$OUT" && bad "PR 본문에 닫는 키워드" "$OUT" || ok "PR 본문에 닫는 키워드 없음 (#<번호>만)"
    # #260 A안 — 기본 해결 폴더 = 이슈 작업 폴더 안 .conflict/<대상> (CONFLICT_DIR 없이)
    unset CONFLICT_DIR
    IW6="$W/conflict/iw6"
    git worktree add -q "$IW6" -b issue/6-f prod || exit 1
    ( cd "$IW6" && echo "line=mine6" > docs/c.md && git commit -qam "#6 mine" && git push -q origin issue/6-f 2>/dev/null ) || exit 1
    check "A안 — 이슈 작업 폴더가 없으면 멈춤 · 아무것도 만들지 않음" 2 "작업 폴더" "" -- $CM 3 dev
    check "A안 — dev 충돌 시작: 해결 폴더가 이슈 작업 폴더 안 .conflict/dev (종료 3)" 3 "iw6/.conflict/dev" "" -- $CM 6 dev
    git -C "$IW6" add -A >/dev/null 2>&1
    grep -q '^\.conflict' <<< "$(git -C "$IW6" diff --cached --name-only)" && bad ".conflict/ 가 바깥 git add -A 에 스테이징됨" || ok "바깥 git add -A 에 .conflict/ 가 섞이지 않음 (info/exclude)"
    [ "$(git -C "$IW6" branch --show-current)" = issue/6-f ] && ok "이슈 브랜치 폴더는 그대로 issue/6-f" || bad "이슈 브랜치 폴더 변함"
    # 3.14 정리: 해결 폴더가 남은 작업 폴더는 지우지 않음 (gh_issue_cleanup 의 판단 부분)
    echo "line=resolved6" > "$IW6/.conflict/dev/docs/c.md"
    check "A안 — --finish: 머지 커밋 · push · 해결 폴더 정리" 0 "작업 폴더 정리" "" -- $CM 6 dev --finish --no-pr
    git worktree remove -f "$IW6" 2>/dev/null
    # 3.14 정리 — 해결 폴더(.conflict/)가 남은 작업 폴더는 지우지 않고 건너뜀 (#260 · 5절 6번)
    IW8="$W/conflict/iw8"; git worktree add -q "$IW8" -b issue/8-g prod && git worktree add -q --no-track -b conflict/8-dev "$IW8/.conflict/dev" prod || exit 1
    out="$(bash -c ". scripts/gh-lib.sh; gh_repo() { echo t/s; }; gh_() { return 0; }; gh_issue_cleanup 8" 2>&1)"; rc=$?
    [ "$rc" = 1 ] && grep -qF "해결 폴더(worktree)가 남아 있음" <<< "$out" && [ -d "$IW8/.conflict/dev" ] && [ -d "$IW8" ] && ok "정리 — 해결 폴더가 남은 작업 폴더는 건너뜀 · 아무것도 지우지 않음" || bad "정리가 해결 폴더를 건너뛰지 않음 (종료 $rc)" "$out"
    git worktree remove -f "$IW8/.conflict/dev" && git branch -q -D conflict/8-dev
    out="$(bash -c ". scripts/gh-lib.sh; gh_repo() { echo t/s; }; gh_() { return 0; }; gh_issue_cleanup 8" 2>&1)"; rc=$?
    [ "$rc" = 0 ] && [ ! -d "$IW8" ] && ok "해결 폴더를 치운 뒤에는 정리가 작업 폴더를 지움" || bad "해결 폴더 없는 정리 이상 (종료 $rc)" "$out"
    check "대상이 prod 면 거부 (이슈 브랜치에서 prod 머지)" 1 "대상은 dev · qa" "" -- $CM 3 prod
    check "이슈 브랜치가 없으면 멈춤" 1 "이슈 브랜치가 없습니다" "" -- $CM 99 dev
    # #435 — 되돌림(prod 대비 바뀐 내용 없음)은 rerere 가 기억한 해결을 적용하지 않음
    export CONFLICT_DIR="$W/conflict/cw"
    git checkout -q -b issue/13-r prod && echo "line=r13" > docs/c.md && git commit -qam "#13 r" && git push -q origin issue/13-r:dev-r13 2>/dev/null
    git checkout -q -b dev13 dev && git merge -q --no-edit -X theirs issue/13-r && echo "line=other13" > docs/c.md && git commit -qam "#1 뒤에 고침" && git push -qf origin dev13:dev 2>/dev/null
    git checkout -q issue/13-r && git revert -n HEAD && git commit -qm "#13 되돌림: r" && git push -q origin issue/13-r 2>/dev/null
    # 같은 충돌의 해결을 rerere 에 미리 기록 (옛 해결)
    git checkout -q -b seed13 issue/13-r && git -c rerere.enabled=true merge -q --no-edit origin/dev >/dev/null 2>&1; echo "line=old" > docs/c.md && git -c rerere.enabled=true commit -qam "seed" && git checkout -q issue/2-a || bad "(#435) 준비 실패"
    check "(#435) 되돌림 충돌 — rerere 끔 · 직접 풀 파일 (종료 3)" 3 "되돌림(prod 대비 바뀐 내용 없음) — rerere 끄고 머지" "" -- $CM 13 dev
    grep -qF "docs/c.md" <<< "$(sed -n '/직접 풀 파일:/,/rerere 로 풀린/p' <<< "$OUT")" && grep -q '^<<<<<<< ' "$CONFLICT_DIR/13-dev/docs/c.md" && ok "(#435) 옛 해결이 적용되지 않음 · 충돌 표시 그대로" || bad "(#435) rerere 가 적용됨" "$OUT"
    echo "line=other13" > "$CONFLICT_DIR/13-dev/docs/c.md"
    check "(#435) 되돌림 --finish — rerere 목록 없이 push" 0 "push: conflict/13-dev" "" -- $CM 13 dev --finish --no-pr
    unset CONFLICT_DIR
    # #286 — PR 뒤 GitHub 판정 확인 (가짜 gh · 사전 확인은 깨끗한 브랜치)
    git checkout -q -b issue/12-z prod && echo "z" > docs/z.md && git add -A && git commit -qm "#12 z" && git push -q origin issue/12-z 2>/dev/null
    mkdir -p "$W/conflict/stub"; cat > "$W/conflict/stub/gh" <<'GHEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목-12" ;;
  "pr list") case "$*" in *--head*) [ -z "${STUB_PR:-}" ] || echo "$STUB_PR" ;; esac ;;
  "pr create") echo "https://github.com/t/s/pull/77" ;;
  "pr edit") while [ $# -gt 0 ]; do [ "$1" != --body-file ] || [ -z "${STUB_BODY:-}" ] || cp "$2" "$STUB_BODY"; shift; done ;;
  "pr view") case "$*" in *"--json body"*) [ -z "${STUB_BODYFAIL:-}" ] || exit 1; [ -z "${STUB_BODY:-}" ] || cat "$STUB_BODY" ;; *mergeable*) printf '%s
' "${STUB_MG:-MERGEABLE}" ;; *) echo "https://github.com/t/s/pull/77" ;; esac ;;
  *) exit 0 ;;
esac
GHEOF
    chmod +x "$W/conflict/stub/gh"
    PRX=(env "PATH=$W/conflict/stub:$PATH" PR_JUDGE_TRIES=2 PR_JUDGE_SLEEP=0)
    check "GitHub 판정 충돌 없음 — 출력은 지금과 같음(판정 문구 없음 · 종료 0)" 0 "충돌 사전 확인: 없음" "GitHub 판정" -- "${PRX[@]}" bash scripts/pr.sh issue/12-z 12 dev
    check "사전 확인은 깨끗한데 GitHub 가 CONFLICTING — 알리고 멈춤 · 다음 할 일" 1 "GitHub 판정: PR #77 이 dev 와 충돌(CONFLICTING)" "" -- "${PRX[@]}" STUB_MG=CONFLICTING bash scripts/pr.sh issue/12-z 12 dev
    # 보고 틀 (#382) — 성공 · 도중 멈춤 모두 HEAD 전체 SHA · PR · 검사 결과
    check "pr.sh 보고 틀 — 실제 HEAD 전체 SHA" 0 "- HEAD: $(git rev-parse origin/issue/12-z) (origin/issue/12-z)" "" -- "${PRX[@]}" bash scripts/pr.sh issue/12-z 12 dev
    grep -qE -- "^- \[dev\] PR: #77 · 열림 · 머지 전$" <<< "$OUT" && grep -qF -- "- [dev] 충돌: 없음" <<< "$OUT" && grep -qF "사람이 할 일: 원래 세션의 지시 대기" <<< "$OUT" && grep -qF "스스로 정한 것 (없으면" <<< "$OUT" && grep -qF "지우거나 합친 것 — 전 · 후 문장" <<< "$OUT" && ok "pr.sh 보고 틀 — PR 번호 · 검사 결과 · 두 칸 (#558)" || bad "보고 틀에 PR · 검사 결과 없음" "$OUT"
    grep -qE '^걸린 시간: [0-9]+분 [0-9]+초$' <<< "$OUT" && [ "$(tail -1 <<< "$OUT")" = "----" ] && [ "$(grep -n '^걸린 시간' <<< "$OUT" | cut -d: -f1)" -lt "$(grep -n '^---- 원래 세션에 보낼 보고' <<< "$OUT" | cut -d: -f1)" ] && ok "pr.sh — (정상 #1291) 끝날 때 걸린 시간 한 줄 · 보고 틀 앞 · 마지막 줄은 그대로" || bad "(#1291) 걸린 시간 줄 또는 보고 틀 이상" "$(tail -14 <<< "$OUT")"
    check "pr.sh 보고 틀 — 도중에 멈추면 멈춘 단계 · 이유" 1 "멈춘 단계: GitHub 판정 — PR #77 GitHub 판정 충돌" "" -- "${PRX[@]}" STUB_MG=CONFLICTING bash scripts/pr.sh issue/12-z 12 dev
    grep -qE '^걸린 시간: [0-9]+분 [0-9]+초$' <<< "$OUT" && ok "pr.sh — (예외 #1291) 도중에 멈춰도(종료 1) 걸린 시간 한 줄" || bad "(#1291) 멈춘 실행에 걸린 시간 줄 없음" "$(tail -14 <<< "$OUT")"
    check "GitHub 판정을 못 받으면 「판정 못 함」 · 사전 확인 결과로 계속(종료 0)" 0 "GitHub 판정: 못 함(UNKNOWN)" "" -- "${PRX[@]}" STUB_MG=UNKNOWN bash scripts/pr.sh issue/12-z 12 dev
    # #403 — 열린 PR 이 있으면 본문의 검사 · 시험 줄만 이번 결과로
    SB="$W/conflict/stub/body.md"
    oldbody() { printf '%s\n' "연결 이슈: #12" "" "## 검사 결과" "- 혼입 검사: 옛것" "- 보안 검사: 옛것" "- 빌드 확인: 옛것" "- 스크립트 시험: brief 옛것" "- 확인: 손으로 적은 판단" "" "## 메모" "- 보안 검사: 절 밖 메모" > "$SB"; }
    PRE=("${PRX[@]}" STUB_PR=77 "STUB_BODY=$SB")
    oldbody
    check "(#403) 열린 PR 재실행 — 본문을 바꿨다고 출력" 0 "검사 · 시험 줄을 이번 결과로 바꿔 씀" "PR #77 생성" -- "${PRE[@]}" "TOOL_TEST_LINES=스크립트 시험: brief 통과 3 · 실패 0 · 새 실패 0 (기준 prod abcdef1)" bash scripts/pr.sh issue/12-z 12 dev
    grep -q '^- 혼입 검사: 통과' "$SB" && grep -q '^- 보안 검사: 통과' "$SB" && grep -qF -- '- 스크립트 시험: brief 통과 3' "$SB" && [ "$(grep -c '옛것' "$SB")" = 1 ] && grep -qF -- '- 빌드 확인: 옛것' "$SB" && grep -qF -- '- 확인: 손으로 적은 판단' "$SB" && grep -qF -- '- 보안 검사: 절 밖 메모' "$SB" && ok "(#403) 검사 · 시험 줄만 새 결과 · 이번에 안 낸 줄과 나머지 본문은 그대로" || bad "(#403) 본문 갱신 이상" "$(cat "$SB")"
    oldbody; git push -q origin issue/12-z:refs/pull/77/merge 2>/dev/null
    check "(#403) qa 재실행 — 빌드 확인까지" 0 "빌드 확인: qa 머지 결과" "" -- "${PRE[@]}" bash scripts/pr.sh issue/12-z 12 qa
    ! grep -qF -- '- 빌드 확인: 옛것' "$SB" && [ "$(grep -c '^- 빌드 확인:' "$SB")" = 1 ] && ! grep -qF '확인 전' "$SB" && grep -qF -- '- 확인: 손으로 적은 판단' "$SB" && ok "(#403) qa — 빌드 줄 갱신 · 손으로 적은 줄 유지" || bad "(#403) qa 본문 갱신 이상" "$(cat "$SB")"
    oldbody
    # #559 — 「이슈 세션 보고」 절: 준 칸만 바꾸고 안 준 칸은 유지 · 닫는 키워드 거부 · 인용 줄은 검사 줄로 바뀌지 않음
    oldbody
    check "(#559) 열린 PR 재실행 --decided — 절을 씀" 0 "「이슈 세션 보고」 절을 바꿔 씀" "" -- "${PRE[@]}" bash scripts/pr.sh issue/12-z 12 dev --decided "- 보안 검사: 정한 것 예시"
    printf '지운 것 첫 줄\n둘째 줄\n' > "$W/conflict/removed.txt"
    check "(#559) 다시 실행 --removed-file — 파일로 받음" 0 "「이슈 세션 보고」 절을 바꿔 씀" "" -- "${PRE[@]}" bash scripts/pr.sh issue/12-z 12 dev --removed-file "$W/conflict/removed.txt"
    grep -qxF '> - 보안 검사: 정한 것 예시' "$SB" && grep -qxF '> 둘째 줄' "$SB" && [ "$(grep -c '^## 이슈 세션 보고' "$SB")" = 1 ] && grep -qF -- '- 확인: 손으로 적은 판단' "$SB" && ok "(#559) 앞 칸 유지 · 절 하나 · 나머지 본문 그대로" || bad "(#559) 본문 절 갱신 이상" "$(cat "$SB")"
    check "(#559) 닫는 키워드 + #번호가 든 글은 거부" 2 "닫는 키워드" "PR #" -- "${PRE[@]}" bash scripts/pr.sh issue/12-z 12 dev --decided "Fixes #12 처리"
    oldbody
    check "(#403) 본문을 못 읽으면 멈춤 (덮어쓰지 않음)" 2 "본문의 검사 · 시험 줄을 바꾸지 못했습니다" "머지 완료" -- "${PRE[@]}" STUB_BODYFAIL=1 bash scripts/pr.sh issue/12-z 12 dev --merge
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/conflict/pass"
  ) || { bad "충돌 해결 임시 브랜치"; return; }
  PASS="$(cat "$W/conflict/pass")"
}

# ============================================================ toolver (#1356)
# 도구 판 맞춤 — scripts/ 를 고치지 않은 이슈는 작업 폴더의 옛 pr.sh · conflict-merge.sh 를 돌려도 origin/prod 판으로 돈다
t_toolver() {
  echo "[conflict] 도구 판 맞춤 (#1356) — 옛 판을 든 작업 폴더 · scripts/ 를 고친 이슈 · prod 판을 못 읽을 때 (실제 git)"
  mkrepo toolver || { bad "시험 레포 준비 실패"; return; }
  local work="$W/toolver/work"
  (
    cd "$work" || exit 1
    export CONFLICT_DIR="$W/toolver/cw"
    local main="$W/toolver/main" tmpd="$W/toolver/tmp" stub="$W/toolver/stub" psha M
    M="$(cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" && pwd)"; M="$(cygpath -m "$M" 2>/dev/null || printf '%s' "$M")"   # 안내에 적히는 원래 레포 폴더
    mkdir -p "$tmpd" "$stub"
    git checkout -q prod && echo "line=base" > docs/c.md && git add -A && git commit -qm "base" && git push -q origin prod 2>/dev/null || exit 1
    cp scripts/pr.sh "$W/toolver/pr.new"; cp scripts/conflict-merge.sh "$W/toolver/cm.new"
    # 옛 판 ① — 판 맞춤 코드가 없는 판(이미 갈라져 나간 작업 폴더) · 본문이 돌면 OLD-NOALIGN 을 낸다
    sed -i -e '/^# ---- 도구 판 맞춤/,/^# ---- \/도구 판 맞춤 ----/d' -e 's/^set -uo pipefail$/&\necho OLD-NOALIGN/' scripts/pr.sh scripts/conflict-merge.sh
    git commit -qam "옛 도구 ①" && git push -q origin prod 2>/dev/null
    git checkout -q -b issue/21-app prod && echo "line=mine21" > docs/c.md && git commit -qam "#21 app" && git push -q origin issue/21-app 2>/dev/null; git checkout -q prod
    # 옛 판 ② — 판 맞춤 코드는 있고 그 뒤 본문이 옛것 · 본문이 돌면 OLD-BODY 를 낸다
    cp "$W/toolver/pr.new" scripts/pr.sh; cp "$W/toolver/cm.new" scripts/conflict-merge.sh
    sed -i 's/^# ---- \/도구 판 맞춤 ----$/&\necho OLD-BODY/' scripts/pr.sh scripts/conflict-merge.sh
    git commit -qam "옛 도구 ②" && git push -q origin prod 2>/dev/null
    git checkout -q -b issue/22-app prod && echo "line=mine22" > docs/c.md && git commit -qam "#22 app" && git push -q origin issue/22-app 2>/dev/null
    git checkout -q -b issue/26-app prod && echo d26 > docs/d26.md && git add -A && git commit -qm "#26 app" && git push -q origin issue/26-app 2>/dev/null; git checkout -q prod
    # 지금의 prod 판
    cp "$W/toolver/pr.new" scripts/pr.sh; cp "$W/toolver/cm.new" scripts/conflict-merge.sh
    git commit -qam "새 도구" && git push -q origin prod 2>/dev/null
    git checkout -q qa && git merge -q prod && echo "line=theirs" > docs/c.md && git commit -qam "#1 theirs" && git push -q origin qa 2>/dev/null
    git checkout -q -b dev qa && git push -q origin dev 2>/dev/null
    git worktree add -q --detach "$main" origin/prod || exit 1
    psha="$(git rev-parse origin/prod)"
    grep -q '^echo OLD-BODY$' <<< "$(git show issue/22-app:scripts/pr.sh)" && grep -q '^echo OLD-NOALIGN$' <<< "$(git show issue/21-app:scripts/conflict-merge.sh)" && ! grep -q 'OLD-' <<< "$(git show origin/prod:scripts/pr.sh)" \
      && ok "(#1356) 시험 준비 — 옛 판 ① · ② 를 든 이슈 브랜치와 새 prod 판" || bad "(#1356) 시험 준비 실패 — 옛 판 표시가 없음(판 맞춤 절이 없는 코드)"
    # ---- pr.sh ----
    git checkout -q issue/26-app
    check "(정상 #1356) 옛 pr.sh 를 돌려도 prod 판으로 — 다시 실행 한 줄 · 옛 본문은 돌지 않음" 0 "도구 판: origin/prod ${psha:0:9} 판으로 다시 실행" "OLD-BODY" -- env "TMPDIR=$tmpd" bash scripts/pr.sh issue/26-app 26 dev --dry-run
    grep -qF "충돌 사전 확인: 없음" <<< "$OUT" && grep -qF "[--dry-run] PR: issue/26-app → dev" <<< "$OUT" && ok "(#1356) 다시 실행한 판이 같은 인자 · 같은 브랜치로 끝까지 돎" || bad "(#1356) 다시 실행 결과 이상" "$OUT"
    [ -z "$(ls -A "$tmpd")" ] && ok "(#1356) 다시 실행 뒤 임시 폴더가 남지 않음" || bad "(#1356) 임시 폴더가 남음" "$(ls -A "$tmpd")"
    check "(예외 #1356) 표시(AX_TOOL_PROD)만 밖에서 들어와 있어도 옛 판으로 넘어가지 않음" 0 "도구 판: origin/prod ${psha:0:9} 판으로 다시 실행" "OLD-BODY" -- env "AX_TOOL_PROD=$psha" bash scripts/pr.sh issue/26-app 26 dev --dry-run
    # 종료 코드 · 보고 틀 — 가짜 gh 가 CONFLICTING 을 돌려주면 다시 실행한 판의 종료 1 · 보고 틀 하나가 그대로
    cat > "$stub/gh" <<'GHEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목" ;;
  "pr list") ;;
  "pr create") echo "https://github.com/t/s/pull/77" ;;
  "pr view") case "$*" in *mergeable*) echo "${STUB_MG:-MERGEABLE}" ;; *"--json body"*) ;; *) echo "https://github.com/t/s/pull/77" ;; esac ;;
  *) exit 0 ;;
esac
GHEOF
    chmod +x "$stub/gh"
    check "(정상 #1356) 다시 실행한 판의 종료 코드가 그대로 (GitHub 판정 충돌 → 1)" 1 "GitHub 판정: PR #77 이 dev 와 충돌" "OLD-BODY" -- env "PATH=$stub:$PATH" PR_JUDGE_TRIES=1 PR_JUDGE_SLEEP=0 STUB_MG=CONFLICTING "TMPDIR=$tmpd" bash scripts/pr.sh issue/26-app 26 dev
    [ "$(grep -c '^---- 원래 세션에 보낼 보고' <<< "$OUT")" = 1 ] && grep -qF "멈춘 단계: GitHub 판정" <<< "$OUT" && [ "$(tail -1 <<< "$OUT")" = "----" ] && ok "(#1356) 보고 틀은 한 번 · 다시 실행한 판의 것" || bad "(#1356) 보고 틀이 없거나 두 번" "$OUT"
    [ -z "$(ls -A "$tmpd")" ] && ok "(#1356) 멈춘 실행 뒤에도 임시 폴더가 남지 않음" || bad "(#1356) 임시 폴더가 남음" "$(ls -A "$tmpd")"
    # 이미 갈라져 나간 작업 폴더(판 맞춤 코드 없음)는 지시 문구대로 원래 레포 폴더의 것을 부른다 — prod 판 그대로 · 다시 실행 없음
    git checkout -q issue/21-app
    check "(경계 #1356) 판 맞춤 코드가 없는 작업 폴더 — 원래 레포 폴더의 pr.sh 로 부르면 prod 판 동작" 1 "충돌 파일: docs/c.md" "OLD-NOALIGN" -- bash "$main/scripts/pr.sh" issue/21-app 21 dev --dry-run
    grep -qF "도구 판:" <<< "$OUT" && bad "(#1356) 이미 prod 판인데 다시 실행함" "$OUT" || ok "(#1356) 실행한 판이 prod 판이면 조용히 그대로"
    # 다시 실행된 쪽의 확인 — 폴더에 적힌 커밋이 지금의 origin/prod 가 아니면 멈춤
    mkdir -p "$W/toolver/copy" && cp -r "$main/scripts" "$W/toolver/copy/" && echo 0000000000000000000000000000000000000000 > "$W/toolver/copy/scripts/.prod-version"
    check "(예외 #1356) 다시 실행된 판의 커밋이 지금의 origin/prod 와 다르면 멈춤 (종료 2)" 2 "도구 판을 확인하지 못했습니다" "PR:" -- env "AX_TOOL_PROD=$psha" bash "$W/toolver/copy/scripts/pr.sh" issue/21-app 21 dev --dry-run
    echo "$psha" > "$W/toolver/copy/scripts/.prod-version"
    check "(예외 #1356) 폴더의 커밋은 맞아도 표시가 없으면 멈춤 (종료 2)" 2 "도구 판을 확인하지 못했습니다" "PR:" -- env -u AX_TOOL_PROD bash "$W/toolver/copy/scripts/pr.sh" issue/21-app 21 dev --dry-run
    # scripts/ 를 고친 이슈 — 자기 판이 돌고 한 줄로 보인다
    git checkout -q -b issue/23-tool origin/prod && sed -i 's/^# ---- \/도구 판 맞춤 ----$/&\necho MY-TOOL/' scripts/pr.sh && git commit -qam "#23 tool" && git push -q origin issue/23-tool 2>/dev/null
    check "(예외 #1356) scripts/ 를 고친 이슈 — 자기 판이 돌고 어느 판인지 한 줄" 0 "도구 판: 실행한 폴더의 것 그대로" "판으로 다시 실행" -- bash scripts/pr.sh issue/23-tool 23 dev --dry-run
    grep -qx "MY-TOOL" <<< "$OUT" && grep -qF "scripts/ 를 고침" <<< "$OUT" && ok "(#1356) 고친 판의 본문이 돎" || bad "(#1356) 고친 판이 돌지 않음" "$OUT"
    # scripts/ 를 고친 앞 이슈 위에 쌓은 이슈 — 자기 커밋이 scripts/ 를 안 고쳤으면 앞 이슈가 prod 에 들기 전에도 · 든 뒤에도 prod 판 (앞 이슈의 도구 변경은 승인 전)
    git checkout -q -b issue/25-on issue/23-tool && echo d25 > docs/d25.md && git add -A && git commit -qm "#25 on" && git push -q origin issue/25-on 2>/dev/null
    OUT="$(bash scripts/pr.sh issue/25-on 25 dev --dry-run 2>&1)"
    grep -qF "도구 판: origin/prod ${psha:0:9} 판으로 다시 실행" <<< "$OUT" && ! grep -qx "MY-TOOL" <<< "$OUT" && ok "(경계 #1356) 앞 이슈만 scripts/ 를 고쳤고 아직 prod 에 없어도 — 쌓은 이슈는 prod 판" || bad "(#1356) 앞 이슈만 고친 쌓은 이슈가 prod 판으로 돌지 않음" "$OUT"
    # prod 를 받은 뒤 prod 가 더 나아간 이슈 — prod 를 받은 머지 커밋은 「고침」으로 세지 않는다
    git checkout -q -b issue/27-app issue/26-app~1 && echo d27 > docs/d27.md && git add -A && git commit -qm "#27 app" && git merge -q --no-ff --no-commit origin/prod && echo '# m27' >> scripts/conflict-merge.sh && git add -A && git commit -qm "Merge remote-tracking branch 'origin/prod' into issue/27-app" && git push -q origin issue/27-app 2>/dev/null
    git checkout -q prod && git merge -q --no-ff --no-edit origin/issue/23-tool && sed -i 's/^echo MY-TOOL$/echo NEWER-PROD/' scripts/pr.sh && git commit -qam "prod 가 더 나아감" && git push -q origin prod 2>/dev/null; git checkout -q issue/25-on
    psha="$(git rev-parse origin/prod)"
    check "(경계 #1356) 앞 이슈가 prod 에 든 뒤에도 쌓은 이슈는 prod 판으로" 0 "도구 판: origin/prod ${psha:0:9} 판으로 다시 실행" "MY-TOOL" -- bash scripts/pr.sh issue/25-on 25 dev --dry-run
    grep -qx "NEWER-PROD" <<< "$OUT" && ok "(#1356) 지금의 prod 판 본문이 돎" || bad "(#1356) prod 판 본문이 아님" "$OUT"
    git checkout -q issue/27-app
    [ -n "$(git log --format=%h -1 origin/prod..origin/issue/27-app -- :/scripts)" ] && ok "(#1356) 시험 준비 — prod 를 받은 머지 커밋이 scripts/ 로 걸리는 브랜치" || bad "(#1356) 시험 준비 실패 — 머지 커밋이 걸리지 않음"
    check "(경계 #1356) prod 를 받은 뒤 prod 가 더 나아간 이슈 — 머지 커밋 탓에 「고침」이 되지 않고 prod 판으로" 0 "도구 판: origin/prod ${psha:0:9} 판으로 다시 실행" "실행한 폴더의 것 그대로" -- bash scripts/pr.sh issue/27-app 27 dev --dry-run
    grep -qx "NEWER-PROD" <<< "$OUT" && ok "(#1356) prod 를 받은 이슈 — 지금의 prod 판 본문이 돎" || bad "(#1356) prod 를 받은 이슈가 prod 판이 아님" "$OUT"
    git -C "$main" checkout -q --detach origin/prod
    # ---- conflict-merge.sh ----
    git checkout -q issue/22-app
    check "(정상 #1356) 옛 conflict-merge.sh 를 돌려도 prod 판으로 — 종료 코드 3 이 그대로" 3 "도구 판: origin/prod ${psha:0:9} 판으로 다시 실행" "OLD-BODY" -- env "TMPDIR=$tmpd" bash scripts/conflict-merge.sh 22 qa
    grep -qF "직접 풀 파일:" <<< "$OUT" && [ -d "$CONFLICT_DIR/22-qa" ] && [ -z "$(ls -A "$tmpd")" ] && ok "(#1356) 해결 폴더가 만들어지고 임시 폴더는 남지 않음" || bad "(#1356) conflict-merge 다시 실행 결과 이상" "$OUT"
    grep -qF "bash \"$M/scripts\"/conflict-merge.sh 22 qa --finish" <<< "$OUT" && ! grep -qF "$tmpd" <<< "$OUT" && ok "(#1356) 다음 명령은 원래 레포 폴더의 것 · 임시 폴더 경로가 안내에 없음" || bad "(#1356) 안내의 명령 자리 이상" "$OUT"
    echo "line=resolved22" > "$CONFLICT_DIR/22-qa/docs/c.md"
    check "(정상 #1356) --finish 도 prod 판으로 끝남 — push · 정리" 0 "push: conflict/22-qa" "OLD-BODY" -- bash scripts/conflict-merge.sh 22 qa --finish --no-pr
    # 옛 판으로 시작한 해결 폴더를 prod 판이 이어받는다
    git checkout -q issue/21-app
    check "(경계 #1356) 판 맞춤 코드가 없는 옛 판으로 시작 — 옛 판이 돎 (종료 3)" 3 "OLD-NOALIGN" "도구 판:" -- bash scripts/conflict-merge.sh 21 dev
    echo "line=resolved21" > "$CONFLICT_DIR/21-dev/docs/c.md"
    check "(경계 #1356) 옛 판으로 시작한 것을 prod 판(원래 레포 폴더)이 --finish 로 이어받음" 0 "push: conflict/21-dev" "OLD-NOALIGN" -- bash "$main/scripts/conflict-merge.sh" 21 dev --finish --no-pr
    grep -qx "line=resolved21" <<< "$(git show origin/conflict/21-dev:docs/c.md)" && ok "(#1356) 이어받은 머지 커밋에 해결 내용" || bad "(#1356) 이어받은 결과 이상"
    # pr.sh 의 안내도 같은 자리 · conflict-merge 가 안에서 부르는 pr.sh 도 prod 판
    git checkout -q issue/22-app
    OUT="$(TMPDIR="$tmpd" bash scripts/pr.sh issue/22-app 22 dev --dry-run 2>&1)"
    grep -qF "bash \"$M/scripts\"/conflict-merge.sh 22 dev" <<< "$OUT" && ! grep -qF "bash scripts/conflict-merge.sh" <<< "$OUT" && ! grep -qF "$tmpd" <<< "$OUT" && ok "(정상 #1356) pr.sh 의 충돌 안내 — 고치지 않은 이슈는 원래 레포 폴더의 conflict-merge.sh · 임시 폴더 경로 없음" || bad "(#1356) pr.sh 충돌 안내의 명령 자리 이상" "$OUT"
    git checkout -q issue/26-app
    check "(정상 #1356) conflict-merge 가 안에서 부르는 pr.sh 도 prod 판 — 임시 브랜치 PR 까지" 0 "PR #77 생성: conflict/26-dev → dev" "OLD-BODY" -- env "PATH=$stub:$PATH" PR_JUDGE_TRIES=1 PR_JUDGE_SLEEP=0 "TMPDIR=$tmpd" bash scripts/conflict-merge.sh 26 dev
    [ "$(grep -c '^도구 판: origin/prod' <<< "$OUT")" = 1 ] && [ -z "$(ls -A "$tmpd")" ] && ok "(#1356) 다시 실행은 한 번뿐 · 임시 폴더 없음" || bad "(#1356) 다시 실행이 한 번이 아님" "$OUT"
    git push -q origin --delete conflict/26-dev 2>/dev/null; git branch -q -D conflict/26-dev 2>/dev/null; git fetch -q --prune origin
    # prod 판을 읽지 못하면 옛 판으로 넘어가지 않고 멈춘다 — tar 대역이 실패
    printf '#!/bin/sh\nexit 1\n' > "$stub/tar"; chmod +x "$stub/tar"
    git checkout -q issue/26-app
    check "(예외 #1356) conflict-merge — prod 판을 못 읽으면 멈춤 (종료 2) · 옛 판으로 진행하지 않음" 2 "origin/prod 의 scripts/ 를 내려받지 못했습니다" "OLD-BODY" -- env "PATH=$stub:$PATH" "TMPDIR=$tmpd" bash scripts/conflict-merge.sh 26 dev --no-pr
    [ -z "$(git ls-remote --heads origin conflict/26-dev)" ] && ! git rev-parse --verify --quiet refs/heads/conflict/26-dev >/dev/null && [ -z "$(ls -A "$tmpd")" ] && ok "(#1356) 멈춘 뒤 임시 브랜치 · 임시 폴더 없음" || bad "(#1356) 멈췄는데 무언가 남음"
    check "(예외 #1356) pr.sh — prod 판을 못 읽으면 멈춤 (종료 2) · 옛 판으로 진행하지 않음" 2 "origin/prod 의 scripts/ 를 내려받지 못했습니다" "OLD-BODY" -- env "PATH=$stub:$PATH" bash scripts/pr.sh issue/26-app 26 dev --dry-run
    rm -f "$stub/tar"
    # 커밋했지만 push 전 — 로컬 이슈 브랜치의 커밋도 본다 (push 전이라고 「고치지 않음」이 되지 않음)
    echo '# 26' >> scripts/pr.sh && git commit -qam "#26 tool (push 전)"
    check "(예외 #1356) scripts/ 를 고친 커밋이 push 전이어도 — 자기 판 그대로" 0 "도구 판: 실행한 폴더의 것 그대로" "판으로 다시 실행" -- bash scripts/pr.sh issue/26-app 26 dev --dry-run
    grep -qx "OLD-BODY" <<< "$OUT" && ok "(#1356) push 전 커밋 — 실행한 판의 본문이 돎" || bad "(#1356) push 전 커밋인데 prod 판으로 감" "$OUT"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/toolver/pass"
  ) || { bad "도구 판 맞춤"; return; }
  PASS="$(cat "$W/toolver/pass")"
}

# ============================================================ predict (#1356)
# GitHub 예상 충돌 — 자동 머지는 깨끗한데 공통 조상이 여럿이고 그 하나만 기준으로 합치면 충돌이면, 이슈 브랜치 PR 을 만들지 않고 임시 브랜치로 보낸다
t_predict() {
  echo "[conflict] GitHub 예상 충돌 (#1356) — 공통 조상이 여럿일 때 처음 PR 없이 임시 브랜치로 · 처음 PR 처리 안내 (실제 git · 가짜 gh)"
  mkrepo predict || { bad "시험 레포 준비 실패"; return; }
  local work="$W/predict/work"
  (
    cd "$work" || exit 1
    export CONFLICT_DIR="$W/predict/cw"
    local stub="$W/predict/stub" M; mkdir -p "$stub"
    M="$(cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" && pwd)"; M="$(cygpath -m "$M" 2>/dev/null || printf '%s' "$M")"   # 안내에 적히는 원래 레포 폴더
    git checkout -q prod && echo v0 > docs/f.md && echo g0 > docs/g.md && git add -A && git commit -qm "base" && git push -q origin prod 2>/dev/null || exit 1
    git checkout -q qa && git merge -q prod && git push -q origin qa 2>/dev/null; git checkout -q -b dev qa && git push -q origin dev 2>/dev/null
    # #31 · #32 가 먼저 dev 에 들어가고, prod 가 f.md 를 v1 으로 바꾼 뒤 dev 로 동기화 → dev 와 이슈 브랜치의 공통 조상이 둘(이슈의 첫 커밋 · prod 의 v1)
    git checkout -q -b issue/31-x prod && echo k > docs/k31.md && git add -A && git commit -qm "#31 k" && git push -q origin issue/31-x 2>/dev/null
    git checkout -q -b issue/32-y prod && echo k > docs/k32.md && git add -A && git commit -qm "#32 k" && git push -q origin issue/32-y 2>/dev/null
    git checkout -q dev && git merge -q --no-ff --no-edit issue/31-x && git merge -q --no-ff --no-edit issue/32-y
    git checkout -q prod && echo v1 > docs/f.md && git commit -qam "prod v1" && git push -q origin prod 2>/dev/null
    git checkout -q dev && git merge -q --no-ff --no-edit prod && git push -q origin dev 2>/dev/null && git push -q origin dev:qa 2>/dev/null
    # #31 은 prod 를 받은 뒤 같은 줄을 v2 로 — dev 와 자동 머지는 깨끗(v2)하지만 첫 커밋만 기준으로 하면 v1 대 v2 충돌
    git checkout -q issue/31-x && git merge -q --no-ff --no-edit origin/prod && echo v2 > docs/f.md && git commit -qam "#31 v2" && git push -q origin issue/31-x 2>/dev/null
    # #32 는 prod 를 받은 뒤 다른 파일만 — 공통 조상은 둘이지만 어느 것으로 합쳐도 깨끗
    git checkout -q issue/32-y && git merge -q --no-ff --no-edit origin/prod && echo g1 > docs/g.md && git commit -qam "#32 g" && git push -q origin issue/32-y 2>/dev/null
    git fetch -q origin
    [ "$(git merge-base --all origin/dev origin/issue/31-x | grep -c .)" = 2 ] && git merge-tree --write-tree origin/dev origin/issue/31-x >/dev/null 2>&1 && [ "$(git merge-base --all origin/dev origin/issue/32-y | grep -c .)" = 2 ] \
      && ok "(#1356) 시험 준비 — 공통 조상 둘 · 자동 머지는 깨끗" || bad "(#1356) 시험 준비 실패 — 공통 조상 · 자동 머지 상태가 다름"
    check "(정상 #1356) GitHub 예상 충돌 — 이슈 브랜치 PR 을 만들지 않고 임시 브랜치로 안내 (종료 1)" 1 "GitHub 가 충돌로 볼 것으로 예상 — 공통 조상이 여럿(2개)" "[--dry-run] PR:" -- bash scripts/pr.sh issue/31-x 31 dev --dry-run
    grep -qF "① bash \"$M/scripts\"/conflict-merge.sh 31 dev" <<< "$OUT" && grep -qF "② 이어서 머지: bash \"$M/scripts\"/pr.sh issue/31-x 31 dev --temp conflict/31-dev --merge" <<< "$OUT" && grep -qF "임시 PR 이 머지되면 함께 머지됨" <<< "$OUT" && grep -qF "혼입 검사: 통과" <<< "$OUT" && grep -qF "보안 검사:" <<< "$OUT" && ok "(#1356) 다음 명령 · 처음 PR 처리 안내 · 혼입 · 보안 검사는 그 앞에 그대로 돎" || bad "(#1356) 예상 충돌 안내가 모자람" "$OUT"
    check "(예외 #1356) 공통 조상이 여럿이어도 어느 것으로 합쳐도 깨끗하면 — 지금처럼 진행" 0 "충돌 사전 확인: 없음 (origin/dev)" "GitHub 가 충돌로 볼 것으로 예상" -- bash scripts/pr.sh issue/32-y 32 dev --dry-run
    check "(경계 #1356) 공통 조상이 상한을 넘으면 예상을 건너뛰고 지금 흐름으로" 0 "GitHub 예상 충돌 확인: 건너뜀 — 공통 조상 2개" "GitHub 가 충돌로 볼 것으로 예상" -- env PR_PREDICT_MAX_BASES=1 bash scripts/pr.sh issue/31-x 31 dev --dry-run
    # qa — 보고 두 칸을 임시 PR 에 붙이는 명령까지 · qa+prod 가 부른 실행이면 prod PR 을 따로 올리는 명령까지
    check "(정상 #1356) qa 예상 충돌 — 임시 PR 에 보고 두 칸을 붙이는 명령까지 적음" 1 "② 보고 두 칸을 임시 PR 에도 붙임(안 붙이면 카드에 「⚠ 비어 있음」): bash \"$M/scripts\"/pr.sh issue/31-x 31 qa --temp conflict/31-qa --decided \"없음\" --removed \"없음\"" "③ qa+prod" -- bash scripts/pr.sh issue/31-x 31 qa --dry-run
    check "(정상 #1356) qa+prod 가 예상 충돌로 멈출 때 — prod PR 을 따로 올리는 명령까지 적음" 1 "③ qa+prod 로 올리던 것이면 prod PR 은 따로 올림: bash \"$M/scripts\"/pr.sh issue/31-x 31 prod --decided" "" -- env "PR_REPORT_OUT=$W/predict/rep.txt" PR_NO_NEXT=1 bash scripts/pr.sh issue/31-x 31 qa --dry-run
    # 핫픽스 브랜치(issue/ 가 아님)에는 예상 충돌을 적용하지 않는다 — conflict-merge.sh 는 issue/ 브랜치만 찾는다
    git push -q origin origin/issue/31-x:refs/heads/hotfix/31-x 2>/dev/null; git fetch -q origin
    check "(예외 #1356) 핫픽스 브랜치에는 예상 충돌을 적용하지 않음 — 지금 흐름 그대로" 0 "충돌 사전 확인: 없음" "GitHub 가 충돌로 볼 것으로 예상" -- bash scripts/pr.sh hotfix/31-x 31 dev --dry-run
    # 예상 충돌 뒤의 길 — conflict-merge 는 충돌이 없어 바로 마무리하고, 임시 브랜치는 혼입 검사 4.2 를 그대로 받는다
    check "(정상 #1356) 예상 충돌 뒤 conflict-merge — 풀 것 없이 바로 마무리 · push" 0 "origin/dev 머지: 충돌 없음 — 바로 마무리합니다" "" -- bash scripts/conflict-merge.sh 31 dev --no-pr
    check "(정상 #1356) 그 임시 브랜치의 혼입 검사(4.2) 는 그대로 통과" 0 "혼입 검사: 통과" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/31-x 31 --temp conflict/31-dev --target dev
    check "(정상 #1356) 임시 브랜치 PR 은 사전 확인을 건너뛰고 올라감(예상 충돌에 다시 걸리지 않음)" 0 "[--dry-run] PR: conflict/31-dev → dev" "GitHub 가 충돌로 볼 것으로 예상" -- bash scripts/pr.sh issue/31-x 31 dev --temp conflict/31-dev --dry-run
    # 예상이 놓쳐 처음 PR 이 남는 경우 — 처음 PR 을 어떻게 두는지 출력에 나온다 (가짜 gh 가 CONFLICTING)
    cat > "$stub/gh" <<'GHEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목" ;;
  "pr list") ;;
  "pr create") echo "https://github.com/t/s/pull/77" ;;
  "pr view") case "$*" in *mergeable*) echo "${STUB_MG:-MERGEABLE}" ;; *"--json body"*) ;; *) echo "https://github.com/t/s/pull/77" ;; esac ;;
  *) exit 0 ;;
esac
GHEOF
    chmod +x "$stub/gh"
    check "(정상 #1356) qa — GitHub 만 충돌로 보면 처음 PR(초안)은 닫지 않음 · 이슈 세션이 할 일" 1 "처음 PR #77(초안)은 닫지 않고 그대로 둠 — 임시 PR 이 머지되면 함께 머지됨" "" -- env "PATH=$stub:$PATH" STUB_MG=CONFLICTING bash scripts/pr.sh issue/32-y 32 qa
    grep -qF "다음(이슈 세션): ① bash \"$M/scripts\"/conflict-merge.sh 32 qa" <<< "$OUT" && grep -qF "qa --temp conflict/32-qa --decided" <<< "$OUT" && ok "(#1356) qa — 다음 명령이 출력에 나옴" || bad "(#1356) qa 다음 명령 없음" "$OUT"
    check "(정상 #1356) dev — GitHub 만 충돌로 보면 처음 PR 은 닫지 않음 · 이어서 할 명령" 1 "처음 PR #77 은 닫지 않고 그대로 둠 — 임시 PR 이 머지되면 함께 머지됨" "" -- env "PATH=$stub:$PATH" PR_JUDGE_TRIES=1 PR_JUDGE_SLEEP=0 STUB_MG=CONFLICTING bash scripts/pr.sh issue/32-y 32 dev
    grep -qF "bash \"$M/scripts\"/pr.sh issue/32-y 32 dev --temp conflict/32-dev --merge" <<< "$OUT" && ok "(#1356) dev — 임시 PR 머지 명령까지 나옴" || bad "(#1356) dev 이어서 할 명령 없음" "$OUT"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/predict/pass"
  ) || { bad "GitHub 예상 충돌"; return; }
  PASS="$(cat "$W/predict/pass")"
}

t_carry() {
  echo "[conflict] 충돌 임시 PR 에 처음 PR 의 보고 두 칸을 옮김 (#1364) — 가짜 gh"
  mkrepo carry || { bad "시험 레포 준비 실패"; return; }
  local work="$W/carry/work" stub="$W/carry/stub"
  mkdir -p "$stub"
  cat > "$stub/gh" <<'GHEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목-12" ;;
  "pr list") case "$*" in *"--head issue/"*"--json body"*)   # PR 하나 — 상태 STUB_STATE · HEAD 는 STUB_HEAD 파일
      [ "${STUB_STATE:-OPEN}" = OPEN ] || [[ "$*" == *"--state all"* ]] || exit 0
      [[ "$*" != *headRefOid* ]] || [[ "$*" == *"\"$(cat "$STUB_HEAD")\""* ]] || exit 0
      cat "$STUB_ORIG" 2>/dev/null ;; esac ;;
  "pr create") while [ $# -gt 0 ]; do [ "$1" != --body-file ] || cp "$2" "$STUB_BODY"; [ "$1" != --body ] || printf '%s\n' "$2" > "$STUB_BODY"; shift; done; echo "https://github.com/t/s/pull/77" ;;
  "pr view") case "$*" in *mergeable*) echo MERGEABLE ;; *) echo "https://github.com/t/s/pull/77" ;; esac ;;
  *) exit 0 ;;
esac
GHEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" CONFLICT_DIR="$W/carry/cw" PR_JUDGE_TRIES=1 PR_JUDGE_SLEEP=0 STUB_BODY="$W/carry/body.md" STUB_ORIG="$W/carry/orig.md" STUB_HEAD="$W/carry/head"
    git checkout -q prod && echo "line=base" > docs/c.md && git add -A && git commit -qm "base" && git push -q origin prod 2>/dev/null || exit 1
    git checkout -q qa && git merge -q prod && echo "line=theirs" > docs/c.md && git commit -qam "#1 theirs" && git push -q origin qa 2>/dev/null || exit 1
    local n
    for n in 12 13 14 15; do git checkout -q -b "issue/$n-z" prod && echo "line=mine$n" > docs/c.md && git commit -qam "#$n z" && git push -q origin "issue/$n-z" 2>/dev/null || exit 1; done
    git checkout -q prod
    git push -q origin prod:refs/pull/77/merge 2>/dev/null
    run() { bash scripts/conflict-merge.sh "$1" qa >/dev/null 2>&1; echo "line=both$1" > "$CONFLICT_DIR/$1-qa/docs/c.md"; bash scripts/conflict-merge.sh "$1" qa --finish; }
    printf '%s\n' '연결 이슈: #12' '<!-- 이슈 세션 보고 -->' '## 이슈 세션 보고' '### 스스로 정한 것' '> 처음 PR 의 정한 것' '### 지우거나 합친 것' '> 처음 PR 의 지운 것' '<!-- /이슈 세션 보고 -->' > "$STUB_ORIG"
    git rev-parse origin/issue/12-z > "$STUB_HEAD"
    check "옮김 — (정상) 처음 PR 의 두 칸이 임시 PR 본문에" 0 "conflict/12-qa" "" -- run 12
    grep -qxF '> 처음 PR 의 정한 것' "$STUB_BODY" && grep -qxF '> 처음 PR 의 지운 것' "$STUB_BODY" && ok "옮김 — 두 칸 그대로" || bad "임시 PR 본문에 두 칸이 없음" "$(cat "$STUB_BODY" 2>&1)$OUT"
    rm -f "$STUB_BODY"; : > "$STUB_ORIG"
    check "옮김 — (경계) 처음 PR 이 없으면 지금처럼 비움" 0 "conflict/13-qa" "" -- run 13
    [ -s "$STUB_BODY" ] && ! grep -qF '이슈 세션 보고' "$STUB_BODY" && ok "옮김 — 보고 절 없음" || bad "없어야 할 보고 절" "$(cat "$STUB_BODY" 2>&1)"
    # 지난 회차의 글은 옮기지 않음 — PR 의 HEAD 가 지금 이슈 브랜치와 다름
    printf '%s\n' '<!-- 이슈 세션 보고 -->' '## 이슈 세션 보고' '### 스스로 정한 것' '> 지난 회차 글' '<!-- /이슈 세션 보고 -->' > "$STUB_ORIG"
    git rev-parse origin/prod > "$STUB_HEAD"
    local c n2 st
    for c in "14 MERGED 머지된 옛 PR 이면 옮기지 않음" "15 OPEN HEAD 가 다르면 비움"; do
      read -r n2 st c <<< "$c"; rm -f "$STUB_BODY"
      STUB_STATE="$st" check "옮김 — (예외) $c" 0 "conflict/$n2-qa" "" -- run "$n2"
      [ -s "$STUB_BODY" ] && ! grep -qF '지난 회차 글' "$STUB_BODY" && ok "옮김 — $c (본문)" || bad "지난 회차 글이 옮겨짐: $c" "$(cat "$STUB_BODY" 2>&1)"
    done
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/carry/pass"
  ) || { bad "보고 두 칸 옮김"; return; }
  PASS="$(cat "$W/carry/pass")"
}

bundle_conflict() { before=$FAIL; t_conflict; before=$FAIL; t_toolver; before=$FAIL; t_predict; before=$FAIL; t_carry; }
