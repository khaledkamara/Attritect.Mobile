import 'fake-indexeddb/auto';
import { TestBed } from '@angular/core/testing';
import { Router, provideRouter } from '@angular/router';
import { RouterTestingHarness } from '@angular/router/testing';
import { CrudApi, CrudListRequest, PageSchema, provideCrudUi } from '@attritect/pro-ui-angular';
import { LISTS, Shelf, forgetLists } from '../shelf';
import { KeptList, OfflineLists, listFrom, neededOf, provideOfflineLists } from './offline';
import { MobilePageView } from './page-view';
import { mobileCrudRoutes } from './routes';

const schema = {
  schemaVersion: 1, culture: 'en', direction: 'ltr', calendar: 'gregorian', page: 'visits', title: 'Visits', itemTitle: 'Visit', key: 'id',
  permissions: { view: true, create: true, update: true, delete: true }, softDelete: true, offline: { maxRows: 150 },
  columns: [{ name: 'guest', title: 'Guest', type: 'string', sortable: true }, { name: 'cost', title: 'Cost', type: 'number', sortable: true }],
  search: [
    { name: 'guest', label: 'Guest', op: 'contains', input: 'text', type: 'string' }, { name: 'roomId', label: 'Room', op: 'eq', input: 'number', type: 'integer' },
    { name: 'at', label: 'At', op: 'between', input: 'date', type: 'dateTime' }, { name: 'kind', label: 'Kind', op: 'in', input: 'select', type: 'enum' },
  ],
  fields: [{ name: 'notes', label: 'Notes', input: 'text', type: 'string', required: false, unique: false }],
  rowActions: [{ id: 'edit', enabledBy: 'canEdit' }, { id: 'delete' }, { id: 'file', label: 'Open', navigate: '/visits/{code}' }], defaultSort: [{ name: 'guest', dir: 'asc' }], children: [],
} as unknown as PageSchema;
const row = (id: number, more = {}) => ({ id, guest: `G${String(id).padStart(3, '0')}`, cost: id, roomId: id % 2, at: '2026-12-28T10:00:00', kind: 1, code: `c${id}`, canEdit: true, notes: 'private', ...more });

/** The server, with a plug to pull. */
class Server extends CrudApi {
  isOn = true; status = 0; rows = Array.from({ length: 230 }, (_, i) => row(i + 1)); asked: string[] = [];
  protected override async send<T>(method: string, relative: string) {
    this.asked.push(`${method} ${relative}`);
    const no = (status: number, message: string) => ({ value: null, status, errors: {}, message, ok: false });
    if (!this.isOn) return no(this.status, 'Network error');
    if (relative === 'visits/schema') return this.status === 403 ? no(403, 'No') : { value: schema as T, status: 200, errors: {}, message: null, ok: true };
    const q = new URLSearchParams(relative.split('?')[1]), size = Math.min(100, Number(q.get('size'))), start = (Number(q.get('page')) - 1) * size;
    return { value: { items: this.rows.slice(start, start + size), total: this.rows.length } as T, status: 200, errors: {}, message: null, ok: true };
  }
}
const wait = (ms = 25) => new Promise(resolve => setTimeout(resolve, ms));
const ask = (filters: Record<string, string> = {}, more: Partial<CrudListRequest> = {}): CrudListRequest => ({ page: 1, size: 20, sortField: 'guest', descending: false, filters, ...more });

describe('a kept list', () => {
  const kept: KeptList = { at: '', schema, total: 4, rows: [row(1, { guest: 'أحمد علي', kind: 1 }), row(2, { guest: 'مُنى', at: '2026-12-29T23:30:00', kind: 2, cost: 100 }), row(3, { guest: 'احمد حسن', kind: 3, cost: 20 }), row(4, { guest: 'سارة', cost: null, at: null })] };
  const ids = (request: CrudListRequest) => listFrom(kept, request).items.map(r => r['id']);

  it('is searched as the server searches it', () => {
    expect(ids(ask({ guest: 'أحمد' })).sort()).toEqual([1, 3]);
    expect(ids(ask({ roomId: '0' })).sort()).toEqual([2, 4]);
    expect(ids(ask({ kind: '2,3' })).sort()).toEqual([2, 3]);
    expect(ids(ask({ 'at.from': '2026-12-29', 'at.to': '2026-12-29' }))).toEqual([2]);
    expect(ids(ask({ guest: ' ', kind: '1' }))).toHaveLength(2);
  });

  it('is sorted and cut into pages', () => {
    expect(ids(ask({}, { sortField: 'cost' }))).toEqual([4, 1, 3, 2]);
    expect(listFrom(kept, ask({}, { sortField: 'cost', descending: true, page: 2, size: 3 }))).toMatchObject({ items: [{ id: 4 }], total: 4 });
  });

  it('holds no field that only the form has', () => expect(neededOf(schema)).toEqual(['id', 'guest', 'cost', 'roomId', 'at', 'kind', 'canEdit', 'code']));
});

describe('MobilePageView without a connection', () => {
  let person: number | null;
  let server: Server;
  beforeEach(async () => {
    HTMLDialogElement.prototype.showModal = function () { this.setAttribute('open', ''); };
    HTMLDialogElement.prototype.close = function () { this.removeAttribute('open'); };
    person = 7;
    await forgetLists();
    TestBed.configureTestingModule({ providers: [provideRouter([{ path: '**', children: [] }]), provideCrudUi({ showHistory: true }), { provide: CrudApi, useClass: Server }, provideOfflineLists(() => () => person)] });
    server = TestBed.inject(CrudApi) as Server;
  });

  async function open() {
    const fixture = TestBed.createComponent(MobilePageView);
    const el = fixture.nativeElement as HTMLElement;
    const settle = async () => { await wait(); fixture.detectChanges(); await wait(5); fixture.detectChanges(); };
    const button = (text: string) => [...el.querySelectorAll<HTMLElement>('button, a')].find(b => b.textContent!.trim() === text)!;
    fixture.componentRef.setInput('pageId', 'visits');
    fixture.detectChanges();
    await settle(); await settle();
    return { el, settle, button, close: () => fixture.destroy(), cards: () => [...el.querySelectorAll('.card b')].map(b => b.textContent) };
  }
  const shelved = () => new Shelf(LISTS).read<KeptList>('7/visits');

  it('shows the list as it was, to read only, and says so', async () => {
    (await open()).close();
    expect((await shelved())!.rows).toHaveLength(150);
    expect(JSON.stringify((await shelved())!.rows)).not.toContain('private');
    server.isOn = false;
    const { el, button, settle, cards } = await open();
    expect(cards()[0]).toBe('G001');
    expect(el.querySelector('.off')!.textContent).toContain('150 / 230');
    expect(button('Add')).toBeUndefined();
    expect(button('More')).toBeUndefined();
    el.querySelector<HTMLElement>('.card')!.click(); await settle();
    expect([...el.querySelectorAll('dialog .acts > *')].map(b => b.textContent!.trim())).toEqual(['Open']);
  });

  it('goes back to the server when the connection is back', async () => {
    (await open()).close();
    server.isOn = false; server.status = 504;                              // as a service worker says it
    const { el, button, settle, cards } = await open();
    expect(el.querySelector('.off')).not.toBeNull();
    server.isOn = true; server.status = 0; server.rows = [row(500, { guest: 'New' })];
    globalThis.dispatchEvent(new Event('online')); await settle(); await settle();
    expect(cards()).toEqual(['New']);
    expect(el.querySelector('.off')).toBeNull();
    expect(button('Add')).toBeDefined();
    expect((await shelved())!.rows).toHaveLength(1);
  });

  it('keeps nothing for the next person, for no one, or after a refusal', async () => {
    (await open()).close();
    person = 8; server.isOn = false;
    const other = await open();
    expect(other.cards()).toEqual([]);
    expect(other.el.querySelector('.alert')!.textContent).toBe('No connection.');
    other.close();
    person = 7; server.isOn = true; server.status = 403;
    (await open()).close();
    expect(await shelved()).toBeUndefined();
    person = null; server.status = 0;
    (await open()).close();
    expect(await new Shelf(LISTS).read('null/visits')).toBeUndefined();
  });

  it('does not bring the whole list again each time it is opened', async () => {
    (await open()).close();
    const before = server.asked.filter(a => a.includes('size=100')).length;
    (await open()).close();
    expect(before).toBe(2);
    expect(server.asked.filter(a => a.includes('size=100'))).toHaveLength(before);
  });

  it('someone who signed out while the list was coming has nothing kept', async () => {
    const lists = new OfflineLists(() => person);
    const bringing = lists.bring(server, schema);
    person = null;
    await bringing;
    expect(await shelved()).toBeUndefined();
  });
});

it('a search writes itself in the address without opening the page anew', async () => {
  vi.stubGlobal('matchMedia', () => ({ matches: true }));
  TestBed.configureTestingModule({ providers: [provideRouter([{ path: 'admin', children: mobileCrudRoutes }]), provideCrudUi({ basePath: '/admin' }), { provide: CrudApi, useClass: Server }] });
  const server = TestBed.inject(CrudApi) as Server, harness = await RouterTestingHarness.create('/admin/visits?f.guest=a');
  const box = () => harness.routeNativeElement!.querySelector<HTMLInputElement>('.tools input')!;
  const settle = async (ms: number) => { await wait(ms); harness.detectChanges(); await wait(); harness.detectChanges(); };
  await settle(30); await settle(30);
  const first = box();
  expect(first.value).toBe('a');
  first.value = 'ab'; first.dispatchEvent(new Event('input'));
  await settle(420); await settle(30);
  expect(TestBed.inject(Router).url).toBe('/admin/visits?f.guest=ab');
  expect(box()).toBe(first);
  expect(server.asked.filter(a => a.includes('schema'))).toHaveLength(1);
  vi.unstubAllGlobals();
});
