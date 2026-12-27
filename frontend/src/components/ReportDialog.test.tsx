// 신고 창의 409 가르기 (#1295) — 「이미 신고함」일 때만 닫고, 잠금 충돌 같은 그 밖의 409 는 창과 쓰던 내용을 남긴다
import { describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { ApiError } from '@/api';
import { ReportDialog } from './ReportDialog';

function open(error: ApiError) {
  const onDone = vi.fn();
  const onClose = vi.fn();
  const onSend = vi.fn().mockRejectedValue(error);
  render(<ReportDialog target="이수진님의 글" onSend={onSend} onClose={onClose} onDone={onDone} />);
  fireEvent.click(screen.getAllByRole('button', { pressed: false })[0]); // 사유 하나
  fireEvent.change(screen.getByLabelText('자세한 내용'), { target: { value: '쓰던 내용' } });
  fireEvent.click(screen.getByRole('button', { name: '신고' }));
  return { onDone, onClose, onSend };
}

describe('ReportDialog 의 409', () => {
  it('이미 신고한 것이면(서버 문구 「이미 신고했습니다」) 「이미 신고함」으로 닫는다', async () => {
    const { onDone, onSend } = open(new ApiError('이미 신고했습니다', 409));
    await waitFor(() => expect(onDone).toHaveBeenCalledWith('duplicate'));
    expect(onSend).toHaveBeenCalledTimes(1);
    expect(screen.queryByRole('alert')).toBeNull();
  });

  it('잠금 충돌 409 면 닫지 않고 서버 문구를 보이며 사유 · 쓰던 내용이 남는다', async () => {
    const { onDone, onClose } = open(new ApiError('다른 처리와 겹쳤어요. 다시 시도해 주세요', 409));
    const alert = await screen.findByRole('alert');
    expect(alert.textContent).toBe('다른 처리와 겹쳤어요. 다시 시도해 주세요');
    expect(onDone).not.toHaveBeenCalled();
    expect(onClose).not.toHaveBeenCalled();
    expect((screen.getByLabelText('자세한 내용') as HTMLTextAreaElement).value).toBe('쓰던 내용');
    expect(screen.getAllByRole('button', { pressed: true })).toHaveLength(1);
    // 다시 보낼 수 있다
    await waitFor(() => expect((screen.getByRole('button', { name: '신고' }) as HTMLButtonElement).disabled).toBe(false));
  });
});
