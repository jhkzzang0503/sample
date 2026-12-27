import { QueryClient } from '@tanstack/react-query';

/**
 * 화면 불러오기의 공통 규칙 (#1250). 요청이 나가는 때를 손으로 짜던 때와 같게 둔다 — 화면을 열 때 · key 가 바뀔 때 · 「다시 시도」뿐.
 * 스스로 다시 보내는 것(실패 뒤 · 창으로 돌아올 때 · 망이 다시 이어질 때)은 모두 끈다: 글 상세의 조회 수와 로그인 만료 시간이 달라지지 않게.
 *
 * 회원이 바뀔 때의 규칙 — 회원마다 달라지는 값(좋아요 · 저장 · 내 글 표시)이 든 자료는 key 에 회원 아이디를 넣는다.
 * 비우기(lib/auth.tsx)는 화면이 보고 있지 않은 것만 지운다: 보고 있는 것을 지우면 받는 중인 요청이 버려져 화면이 멈춘다.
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
        // 화면을 떠나면 받아 둔 자료를 버린다 — 돌아왔을 때 옛 목록이 먼저 보이지 않게
        gcTime: 0,
      },
    },
  });
}
