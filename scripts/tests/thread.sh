# 시험 묶음 thread — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh thread 로
# shellcheck shell=bash
# 묶음순서: 90
# 설명: thread.sh — plan-check(겹침 · 공유 파일 · 3개 초과 · 모듈 빌드 · 머지 순서표 · 마이그레이션 번호 · --others) · start · verify · commit · status · clean · 충돌 모드 (실제 git · 임시 레포) (#218)
t_thread() {
  local tw="$W/thread"; mkdir -p "$tw"
  (
  W="$tw"; REAL="$HERE"
  export WORKTREE_DIR="$W/ax-wt" NO_FETCH=1
  yes() { if eval "$1"; then ok "$2"; else bad "$2"; fi; }
T="$REAL/thread.sh"
A=backend/src/main/java/x/A.java; B=backend/src/main/java/x/B.java; AT=backend/src/test/java/x/ATest.java; TD=backend/src/test/java/x/
D2=backend/src/main/java/x/Dto.java; FE=frontend/src/App.tsx; API=frontend/src/api.ts; E1=e2e/a.spec; E2=e2e/b.spec

git init -q --bare "$W/origin.git"; git init -q -b prod "$W/repo"; cd "$W/repo" || exit 2
git remote add origin "$W/origin.git"; mkdir -p scripts backend/src/main/java/x backend/src/test/java/x frontend/src e2e
cp "$REAL/check-mix.sh" "$REAL/gh-lib.sh" scripts/ 2>/dev/null   # check-mix 가 gh-lib 을 부름(#343)
for f in $A $B backend/src/main/java/x/Dto.java $AT $FE $API backend/build.gradle frontend/package.json $E1 $E2 README.md; do printf 'line1\nbase\nline3\n' > "$f"; done
MG=backend/src/main/resources/db/migration; mkdir -p $MG; echo "create1;" > $MG/V1__init.sql; echo "create2;" > $MG/V2__more.sql
git add -A 2>/dev/null; git commit -qm "초기"; git push -q origin prod
# 열린 원격 브랜치들 (--others 시험 · 충돌 시험용)
git switch -q -c issue/8-other prod; sed -i 's/base/other8/' $A; git commit -qam "#8 A"; git push -q origin issue/8-other
git switch -q -c issue/6-done prod; sed -i 's/base/done6/' $B; git commit -qam "#6 B"; git push -q origin issue/6-done; git switch -q prod; git merge -q --ff-only issue/6-done; git push -q origin prod
git switch -q -c qa prod; for f in $A $D2 $FE $API frontend/package.json; do sed -i 's/base/qa-side/' $f; done; git commit -qam "qa 쪽 변경"; git push -q origin qa; git switch -q prod
git switch -q -c issue/9-conf prod; for f in $A $D2 $FE $API frontend/package.json; do sed -i 's/base/issue9-side/' $f; done; git commit -qam "#9 충돌 시험"; git push -q origin issue/9-conf; git switch -q prod
git switch -q -c issue/10-mig prod; echo "create3;" > $MG/V3__other.sql; git add -A; git commit -qm "#10 마이그레이션"; git push -q origin issue/10-mig; git switch -q prod
git fetch -q origin
git worktree add -q --no-track -b issue/7-feature "$W/ax-wt/7" origin/prod; git -C "$W/ax-wt/7" push -q -u origin issue/7-feature
IW="$W/ax-wt/7"; CF="원래 세션 확인(2026-12-10): 로컬 커밋까지"

plan() { printf '%s\n' '| 스레드 | 담당 파일 | 읽기만 | 빌드 | 완료 조건 |' '|---|---|---|---|---|' "$@" > "$W/$PN"; }

echo "== plan-check (일반 모드)"
PN=ok.md; plan "| t1 | $A, $TD | backend/src/main/java/x/Dto.java | backend | ATest 통과 |" "| t2 | $FE, $API | - | frontend | 타입 검사 |" "| t3 | $E1, $E2 | - | - | 스펙 작성 |"
check "통과: 모듈별 빌드 · 겹침 없음" 0 "스레드 계획 검사: 통과" "" -- bash "$T" plan-check "$W/ok.md"
PN=ov.md; plan "| t1 | $A, $TD | - | - | a |" "| t2 | backend/src/main/java/x/, $FE | - | - | b |"
check "담당 겹침 → 순차" 1 "담당 겹침" "" -- bash "$T" plan-check "$W/ov.md"
PN=sh.md; plan "| t1 | $A, backend/build.gradle | - | - | a |" "| t2 | $B, $FE | - | - | b |"
check "공유 파일 담당 → 순차" 1 "공유 파일" "" -- bash "$T" plan-check "$W/sh.md"
PN=mb.md; plan "| t1 | $A | - | backend | a |" "| t2 | $B, $FE, $API | - | backend | b |"
check "같은 모듈 빌드 겹침 → 순차" 1 "같은 모듈 빌드 겹침" "" -- bash "$T" plan-check "$W/mb.md"
PN=mo.md; plan "| t1 | $A | - | backend | a |" "| t2 | $B, $FE, $API | - | - | b |"
check "빌드하는 모듈에 다른 스레드가 담당 경로 → 순차" 1 "컴파일에 섞임" "" -- bash "$T" plan-check "$W/mo.md"
PN=bv.md; plan "| t1 | $A, $AT | - | gradle | a |" "| t2 | $FE, $API | - | - | b |"
check "빌드 칸에 모르는 모듈" 1 "빌드 칸은" "" -- bash "$T" plan-check "$W/bv.md"
PN=rd.md; plan "| t1 | $A, $AT | $B | - | a |" "| t2 | $B, $FE | - | - | b |"
check "다른 스레드 담당 파일을 읽음 → 순차" 1 "서로 기다리는" "" -- bash "$T" plan-check "$W/rd.md"
PN=f4.md; plan "| t1 | $A | - | - | a |" "| t2 | $B | - | - | b |" "| t3 | $FE | - | - | c |" "| t4 | $API | - | - | d |"
check "스레드 4개 → 순차" 1 "최대 3개" "" -- bash "$T" plan-check "$W/f4.md"
PN=sm.md; plan "| t1 | $A | - | - | a |" "| t2 | $FE | - | - | b |"
check "담당 파일 합계 2개 → 병렬 불필요" 1 "병렬 불필요" "" -- bash "$T" plan-check "$W/sm.md"
PN=wc.md; plan "| t1 | backend/**, $AT | - | - | a |" "| t2 | $FE, $API | - | - | b |"
check "와일드카드 불가" 1 "와일드카드" "" -- bash "$T" plan-check "$W/wc.md"
PN=nd.md; plan "| t1 | $A, $AT | - | - |  |" "| t2 | $B, $FE | - | - | b |"
check "완료 조건 없음" 1 "완료 조건" "" -- bash "$T" plan-check "$W/nd.md"
{ echo "# 작업지시서"; echo "## 5. 이 문서 갱신"; echo "## 6. 병렬 후보 (원래 세션 초안 · 이슈 세션 확인)"; echo "- 병렬 후보: 있음"; cat "$W/ok.md"; } > "$W/handoff-fake.md"
check "작업지시서 6장 표를 그대로 읽음" 0 "스레드 계획 검사: 통과" "" -- bash "$T" plan-check "$W/handoff-fake.md"


echo "== 머지 순서표 · 마이그레이션 번호 (prod V1 · V2 · 열린 이슈 #10 이 V3)"
ordr() { printf '%s\n' '| 순서 | 이슈 | 이유 | 마이그레이션 |' '|---|---|---|---|' "$@" > "$W/$PN"; }
PN=o-ok.md; ordr "| 1 | #11 | 스키마(기반) 먼저 | V4__post_updated_at.sql |" "| 2 | #12 | 공지 테이블 | V5__notice.sql |"
check "순서표 통과 · 다음 빈 번호 안내" 0 "다음 번호 V4" "" -- bash "$T" plan-check "$W/o-ok.md"
PN=o-open.md; ordr "| 1 | #11 | 먼저 | V3__post_updated_at.sql |"
check "열린 이슈 브랜치와 같은 번호 → 중복 (종료 1)" 1 "마이그레이션 번호 중복: V3" "" -- bash "$T" plan-check "$W/o-open.md"
PN=o-prod.md; ordr "| 1 | #11 | 먼저 | V2__x.sql |"
check "prod 에 이미 있는 번호 → 중복 (종료 1)" 1 "origin/prod" "" -- bash "$T" plan-check "$W/o-prod.md"
PN=o-own.md; ordr "| 1 | #10 | 자기 브랜치 | V3__other.sql |"
check "자기 이슈 브랜치의 같은 마이그레이션은 중복 아님" 0 "겹치지 않음" "" -- bash "$T" plan-check "$W/o-own.md"
PN=o-tdup.md; ordr "| 1 | #11 | 먼저 | V4__a.sql |" "| 2 | #12 | 다음 | V4__b.sql |"
check "표 안에서 번호 중복 → 실패" 1 "표 안 번호 중복: V4" "" -- bash "$T" plan-check "$W/o-tdup.md"
PN=o-why.md; ordr "| 1 | #11 |  | V4__a.sql |"
check "순서의 이유가 비면 실패" 1 "이유가 비어" "" -- bash "$T" plan-check "$W/o-why.md"
{ cat "$W/ov.md"; echo; cat "$W/o-ok.md"; } > "$W/o-badthr.md"
check "순서표가 통과여도 스레드 표 실패면 종료 1" 1 "담당 겹침" "" -- bash "$T" plan-check "$W/o-badthr.md"
PN=o-bs.md; plan "| t1 | $A, $TD | - | backend | ATest 통과 |" "| t2 | $FE, $API | - | frontend | 타입 검사 |" "| t3 | $E1, $E2 | - | - | 스펙 작성 |"
{ cat "$W/o-bs.md"; echo; cat "$W/o-open.md"; } > "$W/o-bs2.md"
check "순서표 실패면 start 도 거부 (스냅샷 안 만듦)" 1 "머지 순서표 검사 실패" "" -- bash "$T" start 7 "$W/o-bs2.md" --from sess-abcd --confirmed "$CF" --dry-run
yes "[ ! -e \"\$W/ax-wt/thread-7\" ]" "거부된 start 는 스냅샷을 만들지 않음"

echo "== start (일반 모드)"
PN=run.md; plan "| t1 | $A, $TD | backend/src/main/java/x/Dto.java | backend | ATest 통과 |" "| t2 | $FE, $API | - | frontend | 타입 검사 |" "| t3 | $E1, $E2 | - | - | 스펙 작성 |"
printf '# 작업지시서 — 이슈 #7\n\n## 1. 기준\n## 2. 경로\n## 3. 현재 상태\n## 4. 다음 할 일\n## 5. 이 문서 갱신\n\n## 6. 병렬 후보\n' > "$W/ax-wt/handoff-7.md"
BR0="$(git branch -a | md5sum)"; WT0="$(git worktree list | wc -l | tr -d ' ')"
check "--confirmed 없으면 거부" 2 "--confirmed" "" -- bash "$T" start 7 "$W/run.md" --from sess-abcd
check "검사 실패 계획표면 만들지 않음" 1 "순차" "" -- bash "$T" start 7 "$W/ov.md" --from sess-abcd --confirmed "$CF"
echo dirty >> "$IW/$A"
check "이슈 작업 폴더에 미커밋 변경 → 거부" 1 "깨끗하지 않습니다" "" -- bash "$T" start 7 "$W/run.md" --from sess-abcd --confirmed "$CF"
git -C "$IW" checkout -q -- .
check "--dry-run 은 아무것도 만들지 않음" 0 "아무것도 만들지 않음" "" -- bash "$T" start 7 "$W/run.md" --from sess-abcd --confirmed "$CF" --dry-run
yes "[ ! -e '$W/ax-wt/thread-7' ]" "dry-run 스냅샷 없음"
check "정상 시작 · 지시서 3개 · 첫 지시 3개" 0 "스레드 t3 에 줄 첫 지시" "" -- bash "$T" start 7 "$W/run.md" --from sess-abcd --confirmed "$CF"
START_OUT="$OUT"
yes "grep -q 'git: 읽기 전용' '$W/ax-wt/handoff-7-t1.md' && grep -q '재귀 금지' '$W/ax-wt/handoff-7-t1.md'" "지시서에 git 읽기 전용 · 재귀 금지"
yes "[ \"\$(git branch -a | md5sum)\" = '$BR0' ] && [ \"\$(git worktree list | wc -l | tr -d ' ')\" = '$WT0' ]" "브랜치 · worktree 를 만들지 않음"
check "이미 스냅샷이 있으면 다시 시작 거부" 1 "이미 스레드 스냅샷" "" -- bash "$T" start 7 "$W/run.md" --from sess-abcd --confirmed "$CF"

echo "== verify · 상태 기록 (일반 모드)"
echo a1 >> "$IW/$A"; echo n > "$IW/${TD}NewTest.java"; echo f1 >> "$IW/$FE"; echo e1 >> "$IW/$E1"
check "담당 안 변경(새 파일 포함) 통과 · 스레드별 개수" 0 "스레드 검사: 통과" "" -- bash "$T" verify 7
yes "[ \"\$(grep -c 'thread-state:begin' '$W/ax-wt/handoff-7.md')\" = 1 ] && grep -q '## 7. 스레드 상태' '$W/ax-wt/handoff-7.md' && grep -q '## 5. 이 문서 갱신' '$W/ax-wt/handoff-7.md'" "작업지시서 7장 상태 블록 기록 · 1~6장 그대로"
bash "$T" verify 7 >/dev/null 2>&1; yes "[ \"\$(grep -c 'thread-state:begin' '$W/ax-wt/handoff-7.md')\" = 1 ]" "다시 verify 해도 블록이 중복되지 않음"
echo x >> "$IW/$B"
check "담당 밖 파일 → 실패 + 목록" 1 "담당 밖" "" -- bash "$T" verify 7
git -C "$IW" checkout -q -- $B
echo x >> "$IW/backend/build.gradle"
check "공유 파일 변경 → 실패" 1 "backend/build.gradle" "" -- bash "$T" verify 7
git -C "$IW" checkout -q -- backend/build.gradle
git -C "$IW" add $E1
check "스테이징(git add) → 실패" 1 "스테이징됨" "" -- bash "$T" verify 7
git -C "$IW" reset -q
rm "${IW:?}/${E2:?}"
check "삭제 → 실패" 1 "삭제" "" -- bash "$T" verify 7
git -C "$IW" checkout -q -- $E2
echo u > "$IW/loose.txt"
check "담당 밖 새 파일 → 실패" 1 "loose.txt" "" -- bash "$T" verify 7
rm "${IW:?}/loose.txt"
git -C "$IW" stash -q -u
check "stash 로 변경을 치움 → 실패(stash 증가)" 1 "stash 개수가 바뀜" "" -- bash "$T" verify 7
git -C "$IW" stash pop -q
git -C "$IW" switch -q -c oops; check "브랜치 전환 → 실패" 1 "브랜치가 바뀜" "" -- bash "$T" verify 7; git -C "$IW" switch -q issue/7-feature; git -C "$IW" branch -q -D oops

echo "== commit (일반 모드 · 이슈 세션만)"
echo y >> "$IW/$B"
check "verify 실패 중에는 커밋 거부" 1 "커밋하지 않습니다" "" -- bash "$T" commit 7 t1 -m "A 구현"
git -C "$IW" checkout -q -- $B
check "-m 없으면 거부" 2 "-m" "" -- bash "$T" commit 7 t1
check "t1 커밋 — 담당 파일만" 0 "커밋:" "" -- bash "$T" commit 7 t1 -m "A 구현"
yes "[ \"\$(git -C '$IW' log -1 --format=%s)\" = '#7 A 구현' ] && grep -q 'NewTest' <<< \"\$(git -C '$IW' show --name-only --format= HEAD)\" && ! grep -q 'App.tsx' <<< \"\$(git -C '$IW' show --name-only --format= HEAD)\"" "메시지 「#7 …」 · t1 파일만(t2 파일 안 들어감)"
yes "grep -q 'App.tsx' <<< \"\$(git -C '$IW' status --porcelain)\"" "t2 변경은 그대로 남음"
check "clean 은 --yes 없이 거부" 1 "--yes" "" -- bash "$T" clean 7
check "커밋 안 된 변경이 있으면 clean 거부" 1 "커밋하지 않은 변경" "" -- bash "$T" clean 7 --yes
bash "$T" commit 7 t2 -m "화면" >/dev/null 2>&1; bash "$T" commit 7 t3 -m "스펙" >/dev/null 2>&1
yes "[ \"\$(git -C '$IW' log --format=%s origin/prod..HEAD | grep -c '^#7 ')\" = 3 ]" "스레드별 커밋 3개 · 모두 #7"
git -C "$IW" push -q origin issue/7-feature
check "혼입 검사(check-mix.sh) 통과 — 머지 커밋 없는 선형 이력" 0 "혼입 검사: 통과" "" -- bash scripts/check-mix.sh issue/7-feature 7
check "clean --yes 성공 · 스냅샷 · 스레드 지시서 정리" 0 "정리 완료" "" -- bash "$T" clean 7 --yes
yes "[ ! -e '$W/ax-wt/thread-7' ] && [ ! -e '$W/ax-wt/handoff-7-t1.md' ] && grep -q '## 7. 스레드 상태' '$W/ax-wt/handoff-7.md'" "정리 뒤 스냅샷 없음 · 작업지시서 7장 기록은 남음"

echo "== 충돌 모드"
CD="$W/ax-wt/9/.conflict/qa"; git worktree add -q --no-track -b conflict/9-qa "$CD" origin/issue/9-conf
git -C "$CD" merge -q origin/qa >/dev/null 2>&1
PN=cf.md; plan "| t1 | $A, $D2 | - | - | 양쪽 변경을 모두 살림 |" "| t2 | $FE, $API | - | - | 응답 필드는 qa 쪽 이름으로 확정 |"
check "충돌 plan-check 통과 (공유 파일 충돌은 스레드에 안 줌)" 0 "공유 파일 충돌은 스레드에 주지 않음" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/cf.md"
PN=c1.md; plan "| t1 | $A | - | - | a |" "| t2 | $FE, $API | - | - | b |"
check "빠진 충돌 파일 → 실패" 1 "배정되지 않음" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/c1.md"
PN=c2.md; plan "| t1 | $A, $D2 | - | - | a |" "| t2 | $D2, $FE, $API | - | - | b |"
check "한 파일이 두 스레드에 → 실패" 1 "담당 겹침" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/c2.md"
PN=c3.md; plan "| t1 | $A, $D2, frontend/package.json | - | - | a |" "| t2 | $FE, $API | - | - | b |"
check "공유 파일 충돌을 스레드에 배정 → 실패" 1 "공유 파일은 스레드 금지" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/c3.md"
PN=c4.md; plan "| t1 | $A, $D2 | - | backend | a |" "| t2 | $FE, $API | - | - | b |"
check "충돌 모드에서 스레드 빌드 → 실패" 1 "충돌 모드는 빌드" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/c4.md"
PN=c5.md; plan "| t1 | $A, $D2 | - | - | a |" "| t2 | $FE, $API, $E1 | - | - | b |"
check "충돌 파일이 아닌 경로 담당 → 실패" 1 "충돌 파일이 아닌 경로" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/c5.md"
check "이슈 작업 폴더 · 원래 레포 폴더 자체에서 충돌 모드 시작 → 거부 (회귀 #100 · #260)" 1 "해결 worktree" "" -- bash "$T" start 9 "$W/cf.md" --from sess-abcd --confirmed "$CF" --conflict --dir "$W/repo"
git worktree add -q --no-track -b other/9-x "$W/ax-wt/9/.conflict/x" origin/prod
check "해결 폴더 브랜치가 conflict/<번호>-<dev|qa> 아님 → 거부 (#260)" 1 "conflict/9-<dev|qa> 가 아닙니다" "" -- bash "$T" start 9 "$W/cf.md" --from sess-abcd --confirmed "$CF" --conflict --dir "$W/ax-wt/9/.conflict/x"
git worktree remove -f "$W/ax-wt/9/.conflict/x"; git branch -q -D other/9-x
check "머지 중이 아닌 폴더 → 거부" 1 "" "" -- bash "$T" start 9 "$W/cf.md" --from sess-abcd --confirmed "$CF" --conflict --dir "$W/ax-wt/7"
check "충돌 모드 시작" 0 "모드 conflict" "" -- bash "$T" start 9 "$W/cf.md" --from sess-abcd --confirmed "$CF" --conflict --dir "$CD"
check "해결 전 verify → 충돌 표시 남음으로 실패" 1 "충돌 표시" "" -- bash "$T" verify 9
res() { printf 'resolved %s\n' "$2" > "$CD/$1"; }
res $A a; res $D2 b; res $FE c
check "일부만 해결 → 남은 파일 표시" 1 "api.ts" "" -- bash "$T" verify 9
res $API d
check "모두 해결 → 통과 (package.json 은 그 세션 몫으로 UU 유지)" 0 "스레드 검사: 통과" "" -- bash "$T" verify 9
echo note > "$CD/README.md"
check "충돌 파일이 아닌 곳을 고침 → 실패" 1 "README.md" "" -- bash "$T" verify 9
git -C "$CD" checkout -q -- README.md
check "충돌 모드에서 commit 거부" 1 "스레드별 커밋이 없습니다" "" -- bash "$T" commit 9 t1 -m x
git -C "$CD" add $A
check "스레드가 git add → 실패(상태 바뀜 감지)" 1 "" "" -- bash "$T" verify 9
git -C "$CD" add -A; git -C "$CD" commit -q --no-edit
check "머지 커밋 뒤 clean" 0 "정리 완료" "" -- bash "$T" clean 9 --yes

  echo "$PASS $FAIL" > "$tw/count"
  ) || { bad "thread 묶음 실행 중단"; return; }
  read -r PASS FAIL < "$tw/count"
}

bundle_thread() { t_thread; }
