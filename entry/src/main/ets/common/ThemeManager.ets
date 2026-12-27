import { common, ConfigurationConstant } from '@kit.AbilityKit';

export type ThemeMode = 'system' | 'light' | 'dark';

export const APP_STORAGE_THEME_MODE = 'yunx_theme_mode';

export class ThemeManager {
  private static appContext: common.ApplicationContext | null = null;

  static attachContext(ctx: common.UIAbilityContext): void {
    ThemeManager.appContext = ctx.getApplicationContext();
  }

  static apply(mode: ThemeMode): void {
    AppStorage.setOrCreate<ThemeMode>(APP_STORAGE_THEME_MODE, mode);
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
