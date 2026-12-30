import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';

/**
 * 系统文件选择器备份服务（HarmonyOS NEXT API 26 原生能力）。
 *
 * 账号与设置备份默认走剪贴板（便捷但易丢失），这里提供「存到系统文件」的正式路径：
 * 走 DocumentViewPicker，用户自选目录，兼容跨设备迁移与云盘同步。
 */
export class FileBackupService {
  private static instance: FileBackupService | null = null;

  static getInstance(): FileBackupService {
    if (FileBackupService.instance === null) {
      FileBackupService.instance = new FileBackupService();
    }
    return FileBackupService.instance;
  }

  /** 弹出系统「保存文件」面板，把文本写入用户选择的位置 */
  async exportText(ctx: common.UIAbilityContext, fileName: string, content: string): Promise<string> {
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [fileName];
    const viewPicker = new picker.DocumentViewPicker();
    try {
      const uris = await viewPicker.save(options);
      if (!uris || uris.length === 0) {
        return '';
      }
      const target = uris[0];
      const file: fs.File = await fs.open(target, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        await fs.write(file.fd, content);
      } finally {
        await fs.close(file);
      }
      return target;
    } catch (err) {
      const e = err as BusinessError;
      if (e.code === 13900042) {
        return '';
      }
      throw new Error(`保存到系统文件失败：${e.message ?? '未知错误'}`);
    }
  }

  /** 弹出系统「选择文件」面板，读取用户选中的文本文件 */
  async importText(ctx: common.UIAbilityContext): Promise<string> {
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['.txt', '.enc', '.json', '.yunx'];
    const viewPicker = new picker.DocumentViewPicker();
    const uris = await viewPicker.select(options);
    if (!uris || uris.length === 0) {
      return '';
    }
    const source = uris[0];
    const stat = fs.statSync(source);
    const buffer = new ArrayBuffer(stat.size);
    const file = fs.openSync(source, fs.OpenMode.READ_ONLY);
    try {
      fs.readSync(file.fd, buffer);
    } finally {
      fs.closeSync(file);
    }
    const decoder = new util.TextDecoder('utf-8', { fatal: false, ignoreBOM: true });
    return decoder.decodeToString(new Uint8Array(buffer));
  }
}
