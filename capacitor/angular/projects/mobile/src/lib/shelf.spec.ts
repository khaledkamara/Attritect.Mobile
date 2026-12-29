import 'fake-indexeddb/auto';
import { Shelf } from './shelf';

describe('Shelf', () => {
  it('keeps values by name, and clears only its own', async () => {
    const [mine, texts] = [new Shelf('mine'), new Shelf('texts')];
    await mine.put('/me', { id: 1 });
    await texts.put('/surah/1', ['a']);
    await mine.put('/me', { id: 2 });
    expect(await mine.read('/me')).toEqual({ id: 2 });
    expect(await mine.read('/other')).toBeUndefined();
    await mine.clear();
    expect(await mine.read('/me')).toBeUndefined();
    expect(await new Shelf('texts').read('/surah/1')).toEqual(['a']);
  });
});
