import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { vibrator } from '@kit.SensorServiceKit';
import { userAuth } from '@kit.UserAuthenticationKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { FormatUtils } from './FormatUtils';
import { StorageService } from '../data/StorageService';

const DOMAIN = 0x2026;
const TAG = 'YunXHarmonyFeature';
const DOWNLOAD_NOTIF_ID = 26001;

export const APP_STORAGE_PENDING_LINK = 'yunx_pending_link';
export const APP_STORAGE_PENDING_TAB = 'yunx_pending_tab';
export const APP_STORAGE_PENDING_AUTH_JSON = 'yunx_pending_auth_json';
export const APP_STORAGE_ACTIVE_TAB = 'yunx_active_tab';
export const APP_STORAGE_ACTIVE_LINK = 'yunx_active_link';
export const APP_STORAGE_ACTIVE_PWD = 'yunx_active_pwd';

export class HarmonyFeatureService {
  private static instance: HarmonyFeatureService | null = null;
  private uiContext: common.UIAbilityContext | null = null;
  private bgRunning: boolean = false;
  private lastNotifAt: number = 0;

  static getInstance(): HarmonyFeatureService {
    if (HarmonyFeatureService.instance === null) {
      HarmonyFeatureService.instance = new HarmonyFeatureService();
    }
    return HarmonyFeatureService.instance;
  }

  attachContext(ctx: common.UIAbilityContext): void {
    this.uiContext = ctx;
  }

  getContext(): common.UIAbilityContext | null {
    return this.uiContext;
  }

  triggerHaptic(kind: 'light' | 'success' | 'warning' = 'light'): void {
    const settings = StorageService.getInstance().getSettings();
    if (!settings.hapticsEnabled || settings.reduceMotion) {
      return;
    }
    try {
      const duration = kind === 'success' ? 28 : (kind === 'warning' ? 45 : 14);
      vibrator.startVibration(
        { type: 'time', duration: duration },
        { id: 0, usage: 'touch' }
      ).catch(() => {});
    } catch {
      // ignore on devices without vibrator
    }
  }

  async startDownloadBackgroundTask(): Promise<void> {
    const settings = StorageService.getInstance().getSettings();
    if (!settings.keepDownloadWhenLocked || this.bgRunning || this.uiContext === null) {
      return;
    }
    try {
      const wantInfo: wantAgent.WantAgentInfo = {
        wants: [
          {
            bundleName: this.uiContext.abilityInfo.bundleName,
            abilityName: this.uiContext.abilityInfo.name,
            parameters: { 'yunx_action': 'open_downloads' }
          }
        ],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 2601,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agent: WantAgent = await wantAgent.getWantAgent(wantInfo);
      await backgroundTaskManager.startBackgroundRunning(
        this.uiContext,
        backgroundTaskManager.BackgroundMode.DATA_TRANSFER,
        agent
      );
      this.bgRunning = true;
      hilog.info(DOMAIN, TAG, 'DATA_TRANSFER continuous task started');
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'startBackgroundRunning skipped: %{public}s', (e as Error).message ?? '');
    }
  }

  async stopDownloadBackgroundTask(): Promise<void> {
    if (!this.bgRunning || this.uiContext === null) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(this.uiContext);
    } catch {
      // ignore
    } finally {
      this.bgRunning = false;
    }
  }

  async ensureNotificationPermission(): Promise<boolean> {
    if (this.uiContext === null) {
      return false;
    }
    try {
      const enabled = await notificationManager.isNotificationEnabled();
      if (enabled) {
        return true;
      }
      await notificationManager.requestEnableNotification(this.uiContext);
      return await notificationManager.isNotificationEnabled();
    } catch {
      return false;
    }
  }

  async publishDownloadProgress(fileName: string, downloaded: number, total: number, speedBps: number, activeCount: number): Promise<void> {
    const settings = StorageService.getInstance().getSettings();
    if (!settings.harmonyLiveNotification) {
      return;
    }
    const now = Date.now();
    if (now - this.lastNotifAt < 1200) {
      return;
    }
    this.lastNotifAt = now;
    try {
      const pct = total > 0 ? Math.min(100, Math.round((downloaded / total) * 100)) : 0;
      const speedPart = settings.notificationShowSpeed ? ` · ${FormatUtils.formatSpeed(speedBps)}` : '';
      const countPart = activeCount > 1 ? ` (共 ${activeCount} 个任务)` : '';
      const tmplData: Record<string, Object> = {
        'title': `正在下载${countPart}`,
        'fileName': fileName,
        'progressValue': pct,
        'progressMaxValue': 100,
        'isProgressIndeterminate': total <= 0
      };
      const req: notificationManager.NotificationRequest = {
        id: DOWNLOAD_NOTIF_ID,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: `云析下载中 (${pct}%)${countPart}`,
            text: `${fileName}${speedPart}`,
            additionalText: total > 0 ? `${FormatUtils.formatBytes(downloaded)} / ${FormatUtils.formatBytes(total)}` : FormatUtils.formatBytes(downloaded)
          }
        },
        template: {
          name: 'downloadTemplate',
          data: tmplData
        }
      };
      await notificationManager.publish(req);
    } catch {
      // ignore notification failures when permission not granted
    }
  }

  async publishDownloadCompleted(fileName: string): Promise<void> {
    const settings = StorageService.getInstance().getSettings();
    if (!settings.harmonyLiveNotification) {
      return;
    }
    try {
      const req: notificationManager.NotificationRequest = {
        id: DOWNLOAD_NOTIF_ID,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: '云析 · 下载完成',
            text: fileName,
            additionalText: '点击进入下载管理查看或导出'
          }
        }
      };
      await notificationManager.publish(req);
    } catch {
      // ignore
    }
  }

  async authenticateBiometric(title: string = '验证身份以保护云盘凭据'): Promise<boolean> {
    const settings = StorageService.getInstance().getSettings();
    if (!settings.biometricLockEnabled) {
      return true;
    }
    return new Promise<boolean>((resolve: (ok: boolean) => void) => {
      try {
        const rand = cryptoFramework.createRandom();
        const challenge = rand.generateRandomSync(16).data;
        const authParam: userAuth.AuthParam = {
          challenge: challenge,
          authType: [userAuth.UserAuthType.FACE, userAuth.UserAuthType.FINGERPRINT, userAuth.UserAuthType.PIN],
          authTrustLevel: userAuth.AuthTrustLevel.ATL1
        };
        const widgetParam: userAuth.WidgetParam = {
          title: title
        };
        const instance = userAuth.getUserAuthInstance(authParam, widgetParam);
        instance.on('result', {
          onResult(res: userAuth.UserAuthResult): void {
            resolve(res.result === userAuth.UserAuthResultCode.SUCCESS);
          }
        });
        instance.start();
      } catch {
        // Fallback to allow if device lacks enrolled biometrics
        resolve(true);
      }
    });
  }
}
