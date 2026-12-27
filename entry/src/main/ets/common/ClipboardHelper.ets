import { pasteboard } from '@kit.BasicServicesKit';

export class ClipboardHelper {
  static async copyText(text: string): Promise<boolean> {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      const sysBoard = pasteboard.getSystemPasteboard();
      await sysBoard.setData(data);
      return true;
    } catch {
      return false;
    }
  }

  static async readText(): Promise<string> {
    try {
      const sysBoard = pasteboard.getSystemPasteboard();
      const hasData = await sysBoard.hasData();
      if (!hasData) {
        return '';
      }
      const data = await sysBoard.getData();
      return data.getPrimaryText() ?? '';
    } catch {
      return '';
    }
  }
}
