import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { ThemeManager } from '../common/ThemeManager';
import {
  APP_STORAGE_ACTIVE_LINK,
  APP_STORAGE_ACTIVE_PWD,
  APP_STORAGE_ACTIVE_TAB,
  APP_STORAGE_PENDING_AUTH_JSON,
  APP_STORAGE_PENDING_LINK,
  APP_STORAGE_PENDING_TAB,
  HarmonyFeatureService
} from '../common/HarmonyFeatureService';
import { StorageService } from '../data/StorageService';
import { AppQuickLoginHelper } from '../protocol/AppQuickLoginHelper';

const DOMAIN = 0x2026;
const TAG = 'YunXEntryAbility';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;
  private windowSizeCb: ((size: window.Size) => void) | null = null;
  private avoidAreaCb: ((data: window.AvoidAreaOptions) => void) | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'onCreate want=%{public}s reason=%{public}d', want.abilityName ?? '', launchParam.launchReason);
    ThemeManager.attachContext(this.context);
    HarmonyFeatureService.getInstance().attachContext(this.context);
    this.handleIncomingWant(want, launchParam);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'onNewWant uri=%{public}s', want.uri ?? '');
    this.handleIncomingWant(want, launchParam);
  }

  onContinue(wantParam: Record<string, Object>): AbilityConstant.OnContinueResult {
    const settings = StorageService.getInstance().getSettings();
    if (!settings.harmonyContinuationEnabled) {
      return AbilityConstant.OnContinueResult.REJECT;
    }
    const activeTab = AppStorage.get<number>(APP_STORAGE_ACTIVE_TAB) ?? 0;
    const activeLink = AppStorage.get<string>(APP_STORAGE_ACTIVE_LINK) ?? '';
    const activePwd = AppStorage.get<string>(APP_STORAGE_ACTIVE_PWD) ?? '';
    wantParam['yunx_continue_tab'] = activeTab;
    wantParam['yunx_continue_link'] = activeLink;
    wantParam['yunx_continue_pwd'] = activePwd;
    hilog.info(DOMAIN, TAG, 'onContinue tab=%{public}d hasLink=%{public}s', activeTab, activeLink.length > 0 ? 'yes' : 'no');
    return AbilityConstant.OnContinueResult.AGREE;
  }

  private handleIncomingWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const params = want.parameters;
    // 1. HarmonyOS cross-device continuation restore
    if (launchParam.launchReason === AbilityConstant.LaunchReason.CONTINUATION && params) {
      const cTab = Number(params['yunx_continue_tab'] ?? 0);
      const cLink = String(params['yunx_continue_link'] ?? '').trim();
      AppStorage.setOrCreate<number>(APP_STORAGE_PENDING_TAB, cTab);
      if (cLink.length > 0) {
        AppStorage.setOrCreate<string>(APP_STORAGE_PENDING_LINK, cLink);
      }
      return;
    }
    // 2. Desktop long-press shortcut actions
    if (params && params['yunx_action'] !== undefined) {
      const action = String(params['yunx_action']);
      if (action === 'open_downloads') {
        AppStorage.setOrCreate<number>(APP_STORAGE_PENDING_TAB, 2);
        return;
      }
      if (action === 'open_drives') {
        AppStorage.setOrCreate<number>(APP_STORAGE_PENDING_TAB, 1);
        return;
      }
      if (action === 'clipboard_resolve') {
        AppStorage.setOrCreate<number>(APP_STORAGE_PENDING_TAB, 0);
        AppStorage.setOrCreate<string>(APP_STORAGE_PENDING_LINK, '__CLIPBOARD__');
        return;
      }
    }
    // 3. DeepLink yunx://resolve?url=... or yunx://auth/callback?platform=...&token=...
    const uri = (want.uri ?? '').trim();
    if (uri.length > 0) {
      const authCb = AppQuickLoginHelper.parseAuthCallbackUri(uri);
      if (authCb !== null) {
        const payload: Record<string, string> = {
          'platform': authCb.platform,
          'credential': authCb.credential
        };
        AppStorage.setOrCreate<string>(APP_STORAGE_PENDING_AUTH_JSON, JSON.stringify(payload));
        AppStorage.setOrCreate<number>(APP_STORAGE_PENDING_TAB, 1);
        return;
      }
      if (uri.toLowerCase().startsWith('yunx://resolve')) {
        const qIdx = uri.indexOf('url=');
        if (qIdx >= 0) {
          const rawUrl = decodeURIComponent(uri.slice(qIdx + 4).split('&')[0]);
          if (rawUrl.trim().length > 0) {
            AppStorage.setOrCreate<number>(APP_STORAGE_PENDING_TAB, 0);
            AppStorage.setOrCreate<string>(APP_STORAGE_PENDING_LINK, rawUrl.trim());
          }
        }
      } else if (uri.toLowerCase().startsWith('http://') || uri.toLowerCase().startsWith('https://')) {
        AppStorage.setOrCreate<number>(APP_STORAGE_PENDING_TAB, 0);
        AppStorage.setOrCreate<string>(APP_STORAGE_PENDING_LINK, uri);
      }
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, 'onWindowStageCreate');
    StorageService.getInstance().init(this.context)
      .then(() => {
        const settings = StorageService.getInstance().getSettings();
        ThemeManager.apply(settings.themeMode, settings.themeSeedHex, settings.reduceMotion);
      })
      .catch((err: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'Storage init failed: %{public}s', JSON.stringify(err));
      });

    windowStage.getMainWindow((err: BusinessError, win: window.Window) => {
      if (err && err.code !== 0) {
        hilog.error(DOMAIN, TAG, 'getMainWindow failed: %{public}d', err.code);
        return;
      }
      this.mainWindow = win;
      try {
        win.setWindowLayoutFullScreen(false).catch(() => {});
        const props = win.getWindowProperties();
        BreakpointSystem.updateWindowSizePx(props.windowRect.width, props.windowRect.height);
        this.refreshAvoidAreas(win);
        this.windowSizeCb = (size: window.Size) => {
          BreakpointSystem.updateWindowSizePx(size.width, size.height);
        };
        win.on('windowSizeChange', this.windowSizeCb);
        this.avoidAreaCb = () => {
          this.refreshAvoidAreas(win);
        };
        win.on('avoidAreaChange', this.avoidAreaCb);
      } catch (e) {
        hilog.warn(DOMAIN, TAG, 'Window metrics setup error: %{public}s', JSON.stringify(e));
      }
    });

    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err && err.code !== 0) {
        hilog.error(DOMAIN, TAG, 'Failed to load pages/Index: %{public}s', JSON.stringify(err));
      }
    });
  }

  private refreshAvoidAreas(win: window.Window): void {
    try {
      const sysArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      BreakpointSystem.updateAvoidAreaPx(sysArea.topRect.height, navArea.bottomRect.height);
    } catch {
      // ignore avoid area errors
    }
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
      this.mainWindow = null;
    }
  }
}
