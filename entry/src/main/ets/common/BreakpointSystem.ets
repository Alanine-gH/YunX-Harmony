import { display } from '@kit.ArkUI';

export type BreakpointType = 'sm' | 'md' | 'lg';

export const APP_STORAGE_BREAKPOINT = 'yunx_breakpoint';
export const APP_STORAGE_WINDOW_WIDTH_VP = 'yunx_window_width_vp';
export const APP_STORAGE_WINDOW_HEIGHT_VP = 'yunx_window_height_vp';
export const APP_STORAGE_TOP_AVOID_VP = 'yunx_top_avoid_vp';
export const APP_STORAGE_BOTTOM_AVOID_VP = 'yunx_bottom_avoid_vp';

export class BreakpointSystem {
  static computeBreakpoint(widthVp: number): BreakpointType {
    if (widthVp >= 840) {
      return 'lg';
    }
    if (widthVp >= 600) {
      return 'md';
    }
    return 'sm';
  }

  static getContentMaxWidth(bp: BreakpointType): Length {
    if (bp === 'lg') {
      return 1120;
    }
    if (bp === 'md') {
      return 760;
    }
    return '100%';
  }

  static getDriveGridColumns(bp: BreakpointType): number {
    if (bp === 'lg') {
      return 3;
    }
    if (bp === 'md') {
      return 2;
    }
    return 1;
  }

  static isWideLayout(bp: BreakpointType): boolean {
    return bp === 'md' || bp === 'lg';
  }

  static updateWindowSizePx(widthPx: number, heightPx: number): void {
    let density = 3.0;
    try {
      const d = display.getDefaultDisplaySync();
      if (d && d.densityPixels > 0) {
        density = d.densityPixels;
      }
    } catch {
      // fallback density
    }
    const widthVp = Math.round(widthPx / density);
    const heightVp = Math.round(heightPx / density);
    const bp = BreakpointSystem.computeBreakpoint(widthVp);
    AppStorage.setOrCreate<BreakpointType>(APP_STORAGE_BREAKPOINT, bp);
    AppStorage.setOrCreate<number>(APP_STORAGE_WINDOW_WIDTH_VP, widthVp);
    AppStorage.setOrCreate<number>(APP_STORAGE_WINDOW_HEIGHT_VP, heightVp);
  }

  static updateAvoidAreaPx(topPx: number, bottomPx: number): void {
    let density = 3.0;
    try {
      const d = display.getDefaultDisplaySync();
      if (d && d.densityPixels > 0) {
        density = d.densityPixels;
      }
    } catch {
      // fallback density
    }
    AppStorage.setOrCreate<number>(APP_STORAGE_TOP_AVOID_VP, Math.max(0, Math.round(topPx / density)));
    AppStorage.setOrCreate<number>(APP_STORAGE_BOTTOM_AVOID_VP, Math.max(0, Math.round(bottomPx / density)));
  }
}
