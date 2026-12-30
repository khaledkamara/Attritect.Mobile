import { KeptFiles } from './kept-files';

describe('KeptFiles', () => {
  const url = 'https://files.example.com/a.mp3';
  let shelves: Map<string, Map<string, Response>>;
  let asked: string[];

  beforeEach(() => {
    shelves = new Map();
    asked = [];
    vi.stubGlobal('caches', {
      open: async (name: string) => {
        const shelf = shelves.get(name) ?? shelves.set(name, new Map()).get(name)!;
        return { match: async (u: string) => shelf.get(u)?.clone(), put: async (u: string, r: Response) => void shelf.set(u, r), keys: async () => [...shelf.keys()] };
      },
      delete: async (name: string) => shelves.delete(name),
    });
    vi.stubGlobal('fetch', async (u: string) => (asked.push(u), new Response(u.includes('gone') ? null : 'sound', { status: u.includes('gone') ? 404 : 200 })));
  });
  afterEach(() => vi.unstubAllGlobals());

  it('brings a file once', async () => {
    const files = new KeptFiles('sounds');
    expect(await files.has(url)).toBe(false);
    expect(await (await files.get(url)).text()).toBe('sound');
    expect(await (await files.get(url)).text()).toBe('sound');
    expect(asked).toEqual([url]);
    expect([await files.has(url), await files.count()]).toEqual([true, 1]);
  });

  it('does not keep what was not found', async () => {
    const files = new KeptFiles('sounds');
    await expect(files.get(url + 'gone')).rejects.toThrow('404');
    expect(await files.count()).toBe(0);
  });

  it('forgets one shelf', async () => {
    const [a, b] = [new KeptFiles('a'), new KeptFiles('b')];
    await a.get(url);
    await b.get(url);
    await a.forget();
    expect([await a.count(), await b.count()]).toEqual([0, 1]);
  });

  it('still brings files where nothing can be kept', async () => {
    vi.stubGlobal('caches', undefined);
    expect(await (await new KeptFiles('a').get(url)).text()).toBe('sound');
  });
});
