// 알림 (#1287) — 읽음 요청이 느려도 바로 글로 간다
import { describe, expect, it } from 'vitest';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import { http, HttpResponse } from 'msw';
import { server } from '@/test/setup';
import { AlertsProvider } from '@/lib/alerts';
import AlertsPage from './AlertsPage';

const ALERT = { id: 5, kind: 'COMMENT', actor: '이', quote: '안녕', postId: 3, read: false, createdAt: '2026-12-01T00:00:00Z' };

describe('알림', () => {
  it('읽음 응답을 기다리지 않고 글로 가고, 실패해도 알림 수를 다시 받는다', async () => {
    let release = () => {};
    const held = new Promise<void>((r) => (release = r));
    let counts = 0;
    server.use(
      http.get('*/api/alerts/count', () => {
        counts++;
        return HttpResponse.json({ unread: 1 });
      }),
      http.get('*/api/alerts', () => HttpResponse.json({ unread: 1, items: [ALERT] })),
      http.post('*/api/alerts/:id/read', async () => {
        await held;
        return new HttpResponse(null, { status: 500 });
      }),
    );
    render(
      <MemoryRouter initialEntries={['/alerts']}>
        <AlertsProvider>
          <Routes>
            <Route path="/alerts" element={<AlertsPage />} />
            <Route path="/posts/:id" element={<p>글 화면</p>} />
          </Routes>
        </AlertsProvider>
      </MemoryRouter>,
    );
    fireEvent.click(await screen.findByRole('button', { name: /안녕/ }));
    expect(screen.getByText('글 화면')).toBeTruthy(); // 응답은 아직 오지 않았다
    const before = counts;
    release();
    await waitFor(() => expect(counts).toBeGreaterThan(before));
  });
});
