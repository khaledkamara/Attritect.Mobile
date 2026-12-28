import { InjectionToken, Provider } from '@angular/core';
import { ColumnSchema, CrudApi, CrudListRequest, CrudListResult, CrudResult, CrudRow, LookupItem, PageSchema, SearchSchema } from '@attritect/pro-ui-angular';
import { LISTS, Shelf } from '../shelf';
import { plain } from './lookup';

/** What `[Offline]` says on the page class. The server's `AddMobilePages()` sends it with the schema. */
export interface OfflineSchema { maxRows: number }

/** A list as it was at one moment. `total` counts the rows on the server, which may be more than were kept. */
export interface KeptList { at: string; schema: PageSchema; rows: CrudRow[]; total: number }

const PERSON = new InjectionToken<() => string | number | null | undefined>('OFFLINE_PERSON');
export { PERSON as OFFLINE_PERSON };

/**
 * Lets `[Offline]` lists be kept on the device. `person` says who is signed in: each person finds their own lists only, and
 * nothing is kept while it gives nothing. Call `forgetLists()` when someone signs out.
 */
export const provideOfflineLists = (person: () => () => string | number | null | undefined): Provider => ({ provide: PERSON, useFactory: person });

const DAY = 24 * 60 * 60_000;
const OLDEST = 30 * DAY, FRESH = 10 * 60_000, PAGE = 100;

/** No answer from the server. A service worker says it as 504. */
const isUnreachable = (r: CrudResult<unknown>) => r.status === 0 || r.status === 504;
const isRefused = (r: CrudResult<unknown>) => [401, 403, 404].includes(r.status);
const good = <T>(value: T): CrudResult<T> => ({ value, status: 200, errors: {}, message: null, ok: true });
export const offlineOf = (schema: PageSchema | null | undefined): OfflineSchema | null => (schema as { offline?: OfflineSchema } | null | undefined)?.offline ?? null;

/** Only what the list shows, searches and links with: a form's other fields never stay on the device. */
export function neededOf(schema: PageSchema): string[] {
  const inLinks = schema.rowActions.flatMap(a => [...(a.navigate ?? '').matchAll(/\{(\w+)\}/g)].map(m => m[1]));
  return [...new Set([schema.key, ...schema.columns.map(c => c.name), ...schema.search.map(f => f.name), ...schema.rowActions.flatMap(a => a.enabledBy ?? []), ...inLinks, ...(schema.parent ? [schema.parent.field] : [])])];
}

/** The lists of the person who is signed in. A device that keeps nothing (a private window, no room) only opens them online. */
export class OfflineLists {
  private readonly shelf = new Shelf(LISTS);

  constructor(private readonly person: () => string | number | null | undefined) {}

  async read(page: string): Promise<KeptList | undefined> {
    const kept = await this.get<KeptList>(page);
    return kept && Date.now() - Date.parse(kept.at) < OLDEST ? kept : undefined;
  }

  async isFresh(page: string): Promise<boolean> {
    const kept = await this.read(page);
    return !!kept && Date.now() - Date.parse(kept.at) < FRESH;
  }

  keep(schema: PageSchema, rows: CrudRow[], total: number, who = this.person()): Promise<void> {
    const names = neededOf(schema);
    const kept = rows.slice(0, offlineOf(schema)!.maxRows).map(row => Object.fromEntries(names.filter(n => n in row).map(n => [n, row[n]])));
    return this.put(schema.page, { at: new Date().toISOString(), schema, rows: kept, total } satisfies KeptList, who);
  }

  /** Brings the whole list, a part at a time, up to what the class allows. A list that breaks off leaves the last one as it was. */
  async bring(api: CrudApi, schema: PageSchema): Promise<void> {
    const who = this.person(), most = offlineOf(schema)!.maxRows, rows = new Map<unknown, CrudRow>();
    if (who === null || who === undefined) return;
    const [first] = schema.defaultSort;
    let total = 0;
    for (let page = 1; ; page++) {
      const { value } = await api.list(schema.page, { page, size: PAGE, sortField: first?.name ?? null, descending: first?.dir === 'desc', filters: {} });
      if (!value) return;
      total = value.total;
      for (const row of value.items) rows.set(row[schema.key], row);
      if (!value.items.length || rows.size >= Math.min(most, total)) break;
    }
    await this.keep(schema, [...rows.values()], total, who);
  }

  drop(page: string): Promise<void> { return this.put(page, undefined); }
  keepLookup(page: string, items: LookupItem[]): Promise<void> { return this.put('lookup/' + page, items); }
  lookup(page: string): Promise<LookupItem[] | undefined> { return this.get('lookup/' + page); }

  private async get<T>(key: string): Promise<T | undefined> {
    const who = this.person();
    return who === null || who === undefined ? undefined : this.shelf.read<T>(`${who}/${key}`).catch(() => undefined);
  }

  /** What was asked for by one person is never kept for the next, nor after signing out. */
  private async put(key: string, value: unknown, who = this.person()): Promise<void> {
    if (who === null || who === undefined || who !== this.person()) return;
    await this.shelf.put(`${who}/${key}`, value).catch(() => { /* not kept */ });
  }
}

/**
 * The app's own API, whose lists come from the device when the server can't be reached. `showing` hears which kept list is on the
 * screen, or null when the server answered.
 */
export function offlineApi(api: CrudApi, lists: OfflineLists, showing: (kept: KeptList | null) => void, noConnection: () => string): CrudApi {
  let isKept = false;
  const over = {
    async getSchema(page: string): Promise<CrudResult<PageSchema>> {
      const result = await api.getSchema(page);
      const kept = isUnreachable(result) ? await lists.read(page) : null;
      if (isRefused(result)) await lists.drop(page);
      isKept = !!kept || !!offlineOf(result.value);
      showing(kept ?? null);
      return kept ? good(kept.schema) : isUnreachable(result) ? { ...result, message: noConnection() } : result;
    },
    async list(page: string, request: CrudListRequest): Promise<CrudResult<CrudListResult>> {
      const result = await api.list(page, request);
      const kept = isUnreachable(result) ? await lists.read(page) : null;
      if (isRefused(result)) await lists.drop(page);
      showing(kept ?? null);
      return kept ? good(listFrom(kept, request)) : isUnreachable(result) ? { ...result, message: noConnection() } : result;
    },
    async lookup(page: string, search: string | null, take: number): Promise<CrudResult<LookupItem[]>> {
      const result = await api.lookup(page, search, take);
      if (!isKept || search) return result;
      if (result.ok) void lists.keepLookup(page, result.value ?? []);
      const kept = isUnreachable(result) ? await lists.lookup(page) : undefined;
      return kept ? good(kept) : result;
    },
  };
  return new Proxy(api, {
    get(target, name) {
      if (Object.hasOwn(over, name)) return over[name as keyof typeof over];
      const value = Reflect.get(target, name, target) as unknown;
      return typeof value === 'function' ? value.bind(target) : value;
    },
  });
}

/** Searches, sorts and cuts a kept list as the server would. */
export function listFrom(kept: KeptList, request: CrudListRequest): CrudListResult {
  const { schema } = kept;
  const typeOf = (name: string) => [...schema.columns, ...schema.search].find(x => x.name === name)?.type ?? 'string';
  const asked = Object.entries(request.filters).filter(([, value]) => value.trim() !== '');
  const rows = kept.rows.filter(row => asked.every(([key, value]) => {
    const [name, end] = /^(.+)\.(from|to)$/.exec(key)?.slice(1) ?? [key];
    const field = schema.search.find(f => f.name === name);
    return fits(row[name], value.trim(), end === 'from' ? 'gte' : end === 'to' ? 'lte' : (field?.op ?? 'eq'), typeOf(name));
  }));
  const by = request.sortField;
  if (by) {
    const type = typeOf(by), way = request.descending ? -1 : 1;
    rows.sort((a, b) => way * order(a[by], b[by], type));
  }
  const start = (request.page - 1) * request.size;
  return { items: rows.slice(start, start + request.size), total: rows.length } as CrudListResult;
}

function fits(value: unknown, wanted: string, op: SearchSchema['op'], type: ColumnSchema['type']): boolean {
  const isEmpty = value === null || value === undefined;
  if (op === 'isNull') return isEmpty === (wanted === 'true');
  const text = plain(String(value ?? ''));
  if (op === 'notEq') return isEmpty || text !== plain(wanted);
  if (isEmpty) return false;
  switch (op) {
    case 'contains': return text.includes(plain(wanted));
    case 'startsWith': return text.startsWith(plain(wanted));
    case 'in': return wanted.split(/[,،]/).some(w => plain(w) === text);
    case 'gt': return order(value, wanted, type) > 0;
    case 'gte': return order(value, wanted, type) >= 0;
    case 'lt': return order(value, wanted, type) < 0;
    // A day as the upper end takes in the whole of it.
    case 'lte': return order(value, type === 'dateTime' && /^\d{4}-\d\d-\d\d$/.test(wanted) ? wanted + 'T23:59:59.999' : wanted, type) <= 0;
    default: return type === 'integer' || type === 'number' ? Number(value) === Number(wanted) : text === plain(wanted);
  }
}

/** Nothing comes before something. */
function order(a: unknown, b: unknown, type: string): number {
  const none = (x: unknown) => x === null || x === undefined;
  if (none(a) || none(b)) return Number(none(b)) - Number(none(a));
  if (type === 'string') return String(a).localeCompare(String(b), 'ar');
  if (type === 'date' || type === 'uuid') return String(a) < String(b) ? -1 : Number(String(a) > String(b));
  const number = (x: unknown) => (type === 'dateTime' ? Date.parse(String(x)) : Number(x));
  return number(a) - number(b);
}
