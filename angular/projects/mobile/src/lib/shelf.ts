/** Keeps JSON on the device by name. IndexedDB, because the Cache API isn't there in an iOS app. */
export class Shelf {
  private opened: Promise<IDBDatabase> | null = null;

  constructor(private readonly name: string) {}

  async read<T>(key: string): Promise<T | undefined> {
    return (await this.run('readonly', (s) => s.get(key))) as T | undefined;
  }

  async put(key: string, value: unknown): Promise<void> {
    await this.run('readwrite', (s) => s.put(value, key));
  }

  async clear(): Promise<void> {
    await this.run('readwrite', (s) => s.clear());
  }

  private async run(mode: IDBTransactionMode, work: (store: IDBObjectStore) => IDBRequest): Promise<unknown> {
    const db = await (this.opened ??= this.open());
    return new Promise((done, fail) => {
      const change = db.transaction('items', mode);
      const request = work(change.objectStore('items'));
      change.oncomplete = () => done(request.result);
      change.onerror = change.onabort = () => fail(change.error);
    });
  }

  private open(): Promise<IDBDatabase> {
    return new Promise<IDBDatabase>((done, fail) => {
      const request = indexedDB.open(this.name, 1);
      request.onupgradeneeded = () => request.result.createObjectStore('items');
      request.onsuccess = () => {
        const db = request.result;
        // Another tab may need it, and iOS closes it while the app sleeps: open it again next time.
        db.onversionchange = () => { db.close(); this.opened = null; };
        db.onclose = () => { this.opened = null; };
        done(db);
      };
      request.onerror = () => fail(request.error);
    }).catch((e) => { this.opened = null; throw e; });
  }
}

/** The shelf of the lists that `[Offline]` keeps. */
export const LISTS = 'attritect.lists';

/** Removes every kept list from the device: call it when someone signs out. */
export const forgetLists = (): Promise<void> => new Shelf(LISTS).clear();
