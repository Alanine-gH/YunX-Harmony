import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { ThemeManager } from '../common/ThemeManager';
import { StorageService } from '../data/StorageService';

const DOMAIN = 0x2026;
const TAG = 'YunXEntryAbility';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;
  private windowSizeCb: ((size: window.Size) => void) | null = null;
  private avoidAreaCb: ((data: window.AvoidAreaOptions) => void) | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'onCreate want=%{public}s reason=%{public}d', want.abilityName ?? '', launchParam.launchReason);
    ThemeManager.attachContext(this.context);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, 'onWindowStageCreate');
    StorageService.getInstance().init(this.context)
      .then(() => {
        const settings = StorageService.getInstance().getSettings();
        ThemeManager.apply(settings.themeMode);
      })
      .catch((err: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'Storage init failed: %{public}s', JSON.stringify(err));
      });

    windowStage.getMainWindow((err: BusinessError, win: window.Window) => {
      if (err && err.code !== 0) {
        hilog.error(DOMAIN, TAG, 'getMainWindow failed: %{public}s', JSON.stringify(err));
        return;
      }
      this.attachWindow(win);
    });

    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err && err.code !== 0) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, 'Index loaded');
    });
  }

  private attachWindow(win: window.Window): void {
    this.mainWindow = win;
    try {
      const props = win.getWindowProperties();
      BreakpointSystem.updateWindowSizePx(props.windowRect.width, props.windowRect.height);
      const sysArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      BreakpointSystem.updateAvoidAreaPx(sysArea.topRect.height, navArea.bottomRect.height);
    } catch {
      // ignore initial window read errors
    }
    this.windowSizeCb = (size: window.Size) => {
      BreakpointSystem.updateWindowSizePx(size.width, size.height);
    };
    this.avoidAreaCb = (opt: window.AvoidAreaOptions) => {
      if (opt.type === window.AvoidAreaType.TYPE_SYSTEM || opt.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
        try {
          const sysArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
          const navArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
          BreakpointSystem.updateAvoidAreaPx(sysArea.topRect.height, navArea.bottomRect.height);
        } catch {
          // ignore
        }
      }
    };
    win.on('windowSizeChange', this.windowSizeCb);
    win.on('avoidAreaChange', this.avoidAreaCb);
  }

  onWindowStageDestroy(): void {
    if (this.mainWindow !== null) {
      try {
        if (this.windowSizeCb !== null) {
          this.mainWindow.off('windowSizeChange', this.windowSizeCb);
        }
        if (this.avoidAreaCb !== null) {
          this.mainWindow.off('avoidAreaChange', this.avoidAreaCb);
        }
      } catch {
        // ignore
      }
    }
    this.windowSizeCb = null;
    this.avoidAreaCb = null;
    this.mainWindow = null;
  }
}
