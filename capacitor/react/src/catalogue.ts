import { Shelf } from './shelf';

/** A list kept on the phone, with the time it was saved. */
export interface KeptList<T> {
  savedAt: number;
  rows: T[];
}

const CATALOGUE = 'attritect.catalogue';
const shelf = new Shelf(CATALOGUE);

/**
 * Keeps a list (for example the product catalogue) on the phone, so it can be read without a connection.
 * Save it after each successful load. Read it when the connection fails, and show `savedAt` to the person.
 */
export const Catalogue = {
  save<T>(key: string, rows: T[]): Promise<void> {
    const kept: KeptList<T> = { savedAt: Date.now(), rows };
    return shelf.put(key, kept);
  },

  read<T>(key: string): Promise<KeptList<T> | undefined> {
    return shelf.read<KeptList<T>>(key);
  },

  /** Removes everything kept, for example when the person signs out. */
  forget(): Promise<void> {
    return shelf.clear();
  },
};
