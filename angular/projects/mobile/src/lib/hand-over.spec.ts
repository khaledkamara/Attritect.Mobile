import { phone } from './fake-phone';
import { copyText, handOverFile, shareLink } from './hand-over';

describe('handing over', () => {
  beforeEach(() => {
    phone.calls = [];
    phone.failures = {};
  });

  it('writes the file, then opens the sheet with it', async () => {
    await handOverFile(new Blob(['hi']), 'data.xlsx');
    expect(phone.called('Filesystem.writeFile')[0]).toMatchObject({ path: 'data.xlsx', data: 'aGk=' });
    expect(phone.called('Share.share')).toEqual([{ files: ['file:///cache/data.xlsx'], title: 'data.xlsx' }]);
  });

  it('is quiet when the person closes the sheet, not when it fails', async () => {
    phone.failures['Share.share'] = 'Share canceled';
    await expect(shareLink('https://x.test', 'x')).resolves.toBeUndefined();
    phone.failures['Share.share'] = 'No app';
    await expect(shareLink('https://x.test', 'x')).rejects.toThrow('No app');
  });

  it('copies text', async () => {
    await copyText('AB12');
    expect(phone.called('Clipboard.write')).toEqual([{ string: 'AB12' }]);
  });
});
