import { Clipboard } from '@capacitor/clipboard';
import { Directory, Filesystem } from '@capacitor/filesystem';
import { Share } from '@capacitor/share';

/** Opens the phone's own sheet, where the person chooses: save it, or send it with another app. */
export async function handOverFile(file: Blob, name: string): Promise<void> {
  const { uri } = await Filesystem.writeFile({ path: name, data: await base64(file), directory: Directory.Cache });
  await share({ files: [uri], title: name });
}

export const shareLink = (url: string, title: string): Promise<void> => share({ url, title });

export const copyText = (text: string): Promise<void> => Clipboard.write({ string: text });

async function share(what: Parameters<typeof Share.share>[0]): Promise<void> {
  try {
    await Share.share(what);
  } catch (e) {
    if (!/cancel/i.test(String((e as Error)?.message))) throw e; // closing the sheet isn't a failure
  }
}

const base64 = (blob: Blob) =>
  new Promise<string>((done, fail) => {
    const reader = new FileReader();
    reader.onload = () => done((reader.result as string).split(',')[1] ?? '');
    reader.onerror = () => fail(reader.error);
    reader.readAsDataURL(blob);
  });
