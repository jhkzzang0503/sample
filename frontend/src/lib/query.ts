import { QueryClient } from '@tanstack/react-query';

/**
 * 화면 불러오기의 공통 규칙 (#1250). 요청이 나가는 때를 손으로 짜던 때와 같게 둔다 — 화면을 열 때 · key 가 바뀔 때 · 「다시 시도」뿐.
 * 스스로 다시 보내는 것(실패 뒤 · 창으로 돌아올 때 · 망이 다시 이어질 때)은 모두 끈다: 글 상세의 조회 수와 로그인 만료 시간이 달라지지 않게.
 *
 * 회원이 바뀔 때의 규칙 — 회원마다 달라지는 값(좋아요 · 저장 · 내 글 표시)이 든 자료는 key 에 회원 아이디를 넣는다.
 * 비우기(lib/auth.tsx)는 화면이 보고 있지 않은 것만 지운다: 보고 있는 것을 지우면 받는 중인 요청이 버려져 화면이 멈춘다.
 * 보고 있던 것은 그 화면이 내려갈 때 지운다 — 앞 회원의 자료가 5분 동안 메모리에 남지 않게.
 */
export function createQueryClient(): QueryClient {
  return new QueryClient({
    defaultOptions: {
      queries: {
        retry: false,
        refetchOnWindowFocus: false,
        refetchOnReconnect: false,
        // 끊긴 동안 요청을 멈춰 두지 않고 바로 보낸다 — 「서버에 연결할 수 없습니다」와 「다시 시도」가 나오게
        networkMode: 'always',
        // 화면을 떠나도 받아 둔 자료를 5분 기억한다 — 글을 보고 뒤로 오면 목록이 바로 뜨고, 뒤에서 한 번 다시 받아 바뀐 것만 갈아 끼운다(자료는 받자마자 낡은 것으로 본다)
        gcTime: 5 * 60_000,
        staleTime: 0,
      },
    },
  });
}

/**
 * 글을 쓰기 · 고치기 · 지우기 하거나 질문의 「해결」을 바꾼 뒤 부른다 — 받아 둔 글 목록 · 내 활동이 옛 내용을 새것인 듯 먼저 보이지 않게 한다.
 * 화면이 보고 있지 않은 것은 버리고, 보고 있는 것(응답이 오기 전에 이미 목록으로 가 있을 때)은 한 번 다시 받는다.
 * 공감 · 댓글 · 저장으로 바뀌는 숫자는 버리지 않는다: 돌아가면 받아 둔 것이 먼저 보이고 뒤에서 다시 받아 바뀐다.
 */
export function forgetPostLists(client: QueryClient) {
  for (const key of ['posts', 'answer-stats', 'my-activity']) {
    client.removeQueries({ queryKey: [key], type: 'inactive' });
    void client.invalidateQueries({ queryKey: [key], type: 'active' });
  }
}
