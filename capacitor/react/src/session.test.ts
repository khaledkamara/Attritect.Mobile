import { beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('@aparajita/capacitor-secure-storage', () => ({
  SecureStorage: { getItem: vi.fn(async () => 'tok'), setItem: vi.fn(async () => undefined), removeItem: vi.fn(async () => undefined) },
}));

import { configureMobile } from './options';
import { mobileFetch, SESSION_HEADER } from './session';

describe('mobileFetch', () => {
  beforeEach(() => {
    configureMobile({ server: 'https://app.example.com', homes: ['/'] });
    vi.stubGlobal('fetch', vi.fn(async () => new Response('{}', { headers: { [SESSION_HEADER]: 'new-session' } })));
  });

  it('sends API calls to the server with the session', async () => {
    await mobileFetch('/api/products');
    const [url, init] = (fetch as unknown as ReturnType<typeof vi.fn>).mock.calls[0] as [string, RequestInit];
    expect(url).toBe('https://app.example.com/api/products');
    const headers = new Headers(init.headers);
    expect(headers.get('X-Attritect-App')).toBe('1');
    expect(headers.get('Authorization')).toBe('Bearer tok');
  });

  it('leaves other addresses alone', async () => {
    await mobileFetch('https://other.example.com/x');
    expect((fetch as unknown as ReturnType<typeof vi.fn>).mock.calls[0][0]).toBe('https://other.example.com/x');
  });
});
