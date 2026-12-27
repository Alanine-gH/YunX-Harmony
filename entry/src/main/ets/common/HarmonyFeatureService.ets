import { common, wantAgent, Want, WantAgent } from '@kit.AbilityKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import { preferences } from '@kit.ArkData';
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

  /** 桌面服务卡片注册时记录 formId，用于主进程实时刷新卡片内容 */
  async registerFormId(formId: string): Promise<void> {
    try {
      const ctx = this.uiContext;
      if (ctx === null) {
        return;
      }
      const pref = await preferences.getPreferences(ctx, 'yunx_harmony_prefs');
      const raw = (await pref.get('widget_form_ids', '')) as string;
      const ids = raw.length > 0 ? raw.split(',').filter((v: string) => v.length > 0) : [];
      if (ids.indexOf(formId) < 0) {
        ids.push(formId);
        await pref.put('widget_form_ids', ids.join(','));
        await pref.flush();
      }
    } catch {
      // ignore
    }
  }

  /** 下载进度变化时实时刷新已添加的桌面服务卡片 */
  async refreshServiceCards(activeCount: number, speedBytesPerSec: number): Promise<void> {
    try {
      const ctx = this.uiContext;
      if (ctx === null) {
        return;
      }
      const pref = await preferences.getPreferences(ctx, 'yunx_harmony_prefs');
      const raw = (await pref.get('widget_form_ids', '')) as string;
      if (raw.length === 0) {
        return;
      }
      const ids = raw.split(',').filter((v: string) => v.length > 0);
      const data: Record<string, Object> = {
        'title': activeCount > 0 ? `云析 · 下载中 ${activeCount} 项` : '云析 · 极速解析',
        'subtitle': activeCount > 0 ? `实时速率 ${FormatUtils.formatSpeed(speedBytesPerSec)}` : '10 大网盘 · 7 大视频平台',
        'badge': activeCount > 0 ? '运行中' : 'API 26'
      };
      const binding = formBindingData.createFormBindingData(data);
      for (let i = 0; i < ids.length; i++) {
        try {
          await formProvider.updateForm(ids[i], binding);
        } catch {
          // 卡片可能已被移除，忽略
        }
      }
    } catch {
      // ignore
    }
  }

  /**
   * 系统分享面板：把文本（解析链接 / 网盘分享）交给系统分享，唤起其他应用的分享选择器。
   * 这是鸿蒙 NEXT 上「分享到微信/短信/其他网盘」的正规通道。
   */
  async shareText(text: string, title: string = '云析 · 分享链接', description: string = '来自云析鸿蒙版'): Promise<boolean> {
    const ctx = this.uiContext;
    if (ctx === null) {
      return false;
    }
    const payload = text.trim();
    if (payload.length === 0) {
      return false;
    }
    const params: Record<string, Object> = {
      'content': payload,
      'key_subject': title,
      'key_description': description
    };
    const entities: string[] = ['ohos.want.entity.data:text/plain'];
    const shareWant: Want = {
      action: 'ohos.want.action.sendData',
      entities: entities,
      uri: 'text/plain',
      parameters: params
    };
    try {
      await ctx.startAbility(shareWant);
      return true;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'shareText failed: %{public}s', JSON.stringify(err));
      return false;
    }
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
