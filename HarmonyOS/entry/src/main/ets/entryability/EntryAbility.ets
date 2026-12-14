import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { ScheduleStore } from '../store/ScheduleStore';
import { CredentialStore } from '../store/CredentialStore';

const DOMAIN = 0x0000;
const TAG = 'DriftEntryAbility';

export const APP_STORAGE_TOP_SAFE_HEIGHT = 'topSafeHeight';
export const APP_STORAGE_BOTTOM_SAFE_HEIGHT = 'bottomSafeHeight';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onCreate');
    AppStorage.setOrCreate<number>(APP_STORAGE_TOP_SAFE_HEIGHT, 0);
    AppStorage.setOrCreate<number>(APP_STORAGE_BOTTOM_SAFE_HEIGHT, 0);
    ScheduleStore.getInstance().init(this.context);
    CredentialStore.getInstance().init(this.context);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onWindowStageCreate');

    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      const error = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'Failed to set colorMode. Code: %{public}d, Msg: %{public}s',
        error.code, error.message);
    }

    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load content. Code: %{public}d, Msg: %{public}s',
          err.code, err.message);
        return;
      }
      hilog.info(DOMAIN, TAG, 'Succeeded in loading content.');
      this.setupImmersiveWindow(windowStage);
    });
  }

  private setupImmersiveWindow(windowStage: window.WindowStage): void {
    windowStage.getMainWindow((err: BusinessError, win: window.Window) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to get main window. Code: %{public}d, Msg: %{public}s',
          err.code, err.message);
        return;
      }
      this.mainWindow = win;

      win.setWindowLayoutFullScreen(true).then(() => {
        hilog.info(DOMAIN, TAG, 'Succeeded in enabling full-screen immersive layout.');
        this.updateSafeAreaHeights(win);
      }).catch((fullScreenErr: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'Failed to set full-screen layout. Code: %{public}d, Msg: %{public}s',
          fullScreenErr.code, fullScreenErr.message);
      });

      try {
        win.on('avoidAreaChange', (data: window.AvoidAreaOptions) => {
          this.handleAvoidAreaChange(win, data);
        });
      } catch (listenErr) {
        const error = listenErr as BusinessError;
        hilog.error(DOMAIN, TAG, 'Failed to listen avoidAreaChange. Code: %{public}d, Msg: %{public}s',
          error.code, error.message);
      }
    });
  }

  private updateSafeAreaHeights(win: window.Window): void {
    try {
      const uiContext = win.getUIContext();
      const systemArea: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);

      const topVp: number = uiContext.px2vp(systemArea.topRect.height);
      const bottomVp: number = uiContext.px2vp(navArea.bottomRect.height);

      AppStorage.setOrCreate<number>(APP_STORAGE_TOP_SAFE_HEIGHT, topVp);
      AppStorage.setOrCreate<number>(APP_STORAGE_BOTTOM_SAFE_HEIGHT, bottomVp);
      hilog.info(DOMAIN, TAG, 'Updated safe heights: top=%{public}f vp, bottom=%{public}f vp', topVp, bottomVp);
    } catch (err) {
      const error = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'Failed to get avoid area. Code: %{public}d, Msg: %{public}s',
        error.code, error.message);
    }
  }

  private handleAvoidAreaChange(win: window.Window, data: window.AvoidAreaOptions): void {
    try {
      const uiContext = win.getUIContext();
      if (data.type === window.AvoidAreaType.TYPE_SYSTEM) {
        const topVp: number = uiContext.px2vp(data.area.topRect.height);
        AppStorage.setOrCreate<number>(APP_STORAGE_TOP_SAFE_HEIGHT, topVp);
      } else if (data.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
        const bottomVp: number = uiContext.px2vp(data.area.bottomRect.height);
        AppStorage.setOrCreate<number>(APP_STORAGE_BOTTOM_SAFE_HEIGHT, bottomVp);
      }
    } catch (err) {
      const error = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'Failed to handle avoidAreaChange. Code: %{public}d, Msg: %{public}s',
        error.code, error.message);
    }
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onWindowStageDestroy');
    if (this.mainWindow !== null) {
      try {
        this.mainWindow.off('avoidAreaChange');
      } catch (err) {
        const error = err as BusinessError;
        hilog.error(DOMAIN, TAG, 'Failed to unregister avoidAreaChange. Code: %{public}d', error.code);
      }
      this.mainWindow = null;
    }
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onBackground');
  }
}