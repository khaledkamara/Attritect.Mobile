/**
 * Files from the internet kept in the app's own storage, by their address: the first use brings one, and after that it
 * opens without a connection. It works on the web too, and brings no phone code with it. The other side must allow
 * reading from another site (CORS).
 */
export class KeptFiles {
  /** @param name One shelf of files. Each name is emptied on its own. */
  constructor(private readonly name: string) {}

  /** The file, from here or from the internet. Fails when it is in neither. */
  async get(url: string): Promise<Blob> {
    const shelf = await this.open();
    const kept = await shelf?.match(url);
    if (kept) return kept.blob();
    const answer = await fetch(url);
    if (!answer.ok) throw new Error(`${answer.status} ${url}`);
    // Full storage must not stop the person: the file is still in hand.
    await shelf?.put(url, answer.clone()).catch(() => undefined);
    return answer.blob();
  }

  async has(url: string): Promise<boolean> {
    return !!(await (await this.open())?.match(url));
  }

  /** How many are here. */
  async count(): Promise<number> {
    return (await (await this.open())?.keys())?.length ?? 0;
  }

  async forget(): Promise<void> {
    if (typeof caches !== 'undefined') await caches.delete(this.name);
  }

  /** None in a private window, or on an address without https. */
  private async open(): Promise<Cache | null> {
    return typeof caches === 'undefined' ? null : caches.open(this.name).catch(() => null);
  }
}
