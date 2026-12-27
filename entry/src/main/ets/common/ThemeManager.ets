import { common, ConfigurationConstant } from '@kit.AbilityKit';

export type ThemeMode = 'system' | 'light' | 'dark';

export const APP_STORAGE_THEME_MODE = 'yunx_theme_mode';
export const APP_STORAGE_ACCENT_HEX = 'yunx_accent_hex';
export const APP_STORAGE_REDUCE_MOTION = 'yunx_reduce_motion';

export interface ThemeColorPreset {
  name: string;
  hex: string;
  softHex: string;
}

export const THEME_COLOR_PRESETS: ThemeColorPreset[] = [
  { name: '云析蓝', hex: '#2563EB', softHex: '#1F2563EB' },
  { name: '鸿蒙青', hex: '#0891B2', softHex: '#1F0891B2' },
  { name: '翡翠绿', hex: '#059669', softHex: '#1F059669' },
  { name: '靛青紫', hex: '#4F46E5', softHex: '#1F4F46E5' },
  { name: '琥珀橙', hex: '#D97706', softHex: '#1FD97706' },
  { name: '珊瑚红', hex: '#DC2626', softHex: '#1FDC2626' }
];

export class ThemeManager {
  private static appContext: common.ApplicationContext | null = null;

  static attachContext(ctx: common.UIAbilityContext): void {
    ThemeManager.appContext = ctx.getApplicationContext();
  }

  static apply(mode: ThemeMode, accentHex: string = '#2563EB', reduceMotion: boolean = false): void {
    AppStorage.setOrCreate<ThemeMode>(APP_STORAGE_THEME_MODE, mode);
    AppStorage.setOrCreate<string>(APP_STORAGE_ACCENT_HEX, accentHex.length > 0 ? accentHex : '#2563EB');
    AppStorage.setOrCreate<boolean>(APP_STORAGE_REDUCE_MOTION, reduceMotion);
    const appCtx = ThemeManager.appContext;
    if (!appCtx) {
      return;
    }
    try {
      if (mode === 'light') {
        appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
      } else if (mode === 'dark') {
        appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      } else {
        appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
      }
    } catch {
      // ignore color mode failures
    }
  }
}
