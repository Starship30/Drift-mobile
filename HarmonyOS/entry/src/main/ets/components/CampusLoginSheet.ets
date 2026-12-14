import {
  SchoolSyncClient,
  SchoolSyncOutcome,
  SmsRequestOutcome
} from '../service/SchoolSyncClient';
import { ScheduleData } from '../model/ScheduleModels';
import { LiquidGlassModifier, LiquidGlassVariant } from './LiquidGlassModifier';

@Component
export struct CampusLoginSheet {
  @Prop liquidGlassEnabled: boolean = true;
  @Prop bottomSafeHeight: number = 24;

  @State loginMode: number = 0; // 0 = 学号密码, 1 = 手机短信
  @State usernameInput: string = '';
  @State passwordInput: string = '';
  @State mobileInput: string = '';
  @State smsCodeInput: string = '';
  @State smsNonce: string = '';
  @State smsCooldown: number = 0;

  @State isSubmitting: boolean = false;
  @State progressText: string = '';
  @State errorText: string = '';

  onLoginSuccess: (schedule: ScheduleData) => void = () => {};
  onClose: () => void = () => {};

  private schoolClient: SchoolSyncClient = SchoolSyncClient.getInstance();
  private cooldownTimerId: number = -1;

  aboutToDisappear(): void {
    if (this.cooldownTimerId !== -1) {
      clearInterval(this.cooldownTimerId);
      this.cooldownTimerId = -1;
    }
  }

  private startCooldown(): void {
    this.smsCooldown = 60;
    if (this.cooldownTimerId !== -1) {
      clearInterval(this.cooldownTimerId);
    }
    this.cooldownTimerId = setInterval(() => {
      if (this.smsCooldown <= 1) {
        this.smsCooldown = 0;
        clearInterval(this.cooldownTimerId);
        this.cooldownTimerId = -1;
      } else {
        this.smsCooldown -= 1;
      }
    }, 1000);
  }

  private async handleSendSms(): Promise<void> {
    if (this.smsCooldown > 0 || this.isSubmitting) {
      return;
    }
    this.errorText = '';
    this.progressText = '正在发送短信验证码...';
    const res: SmsRequestOutcome = await this.schoolClient.requestSmsCode(this.mobileInput);
    if (res.success) {
      this.smsNonce = res.nonce;
      this.progressText = res.message;
      this.startCooldown();
    } else {
      this.progressText = '';
      this.errorText = res.message;
    }
  }

  private async handleSubmitLogin(): Promise<void> {
    if (this.isSubmitting) {
      return;
    }
    this.errorText = '';
    this.isSubmitting = true;

    let outcome: SchoolSyncOutcome;
    if (this.loginMode === 0) {
      outcome = await this.schoolClient.loginWithPasswordAndSync(
        this.usernameInput,
        this.passwordInput,
        (stage: string) => {
          this.progressText = stage;
        }
      );
    } else {
      outcome = await this.schoolClient.loginWithSmsAndSync(
        this.mobileInput,
        this.smsCodeInput,
        this.smsNonce,
        (stage: string) => {
          this.progressText = stage;
        }
      );
    }

    this.isSubmitting = false;
    if (outcome.success && outcome.schedule !== undefined) {
      this.progressText = outcome.message;
      this.onLoginSuccess(outcome.schedule);
    } else {
      this.progressText = '';
      this.errorText = outcome.message;
    }
  }

  build() {
    Column({ space: 14 }) {
      // 标题栏
      Row() {
        Column({ space: 2 }) {
          Text('登录校园统一认证')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.drift_text_primary'))
          Text('韩山师范学院 · 支持校内直连与公网 WebVPN 自动切换')
            .fontSize(11.5)
            .fontColor($r('app.color.drift_text_secondary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')

      // 登录方式切换：学号密码 | 手机短信
      Row({ space: 4 }) {
        Button('学号密码', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(34)
          .borderRadius(10)
          .fontSize(13)
          .fontWeight(this.loginMode === 0 ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.loginMode === 0 ? $r('app.color.drift_text_primary') : $r('app.color.drift_text_secondary'))
          .backgroundColor(this.loginMode === 0 ? $r('app.color.drift_surface_elevated') : Color.Transparent)
          .onClick(() => {
            this.loginMode = 0;
            this.errorText = '';
          })

        Button('短信验证码', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(34)
          .borderRadius(10)
          .fontSize(13)
          .fontWeight(this.loginMode === 1 ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.loginMode === 1 ? $r('app.color.drift_text_primary') : $r('app.color.drift_text_secondary'))
          .backgroundColor(this.loginMode === 1 ? $r('app.color.drift_surface_elevated') : Color.Transparent)
          .onClick(() => {
            this.loginMode = 1;
            this.errorText = '';
          })
      }
      .width('100%')
      .padding(3)
      .borderRadius(12)
      .backgroundColor($r('app.color.drift_card_bg'))

      // 输入表单卡片
      Column({ space: 10 }) {
        if (this.loginMode === 0) {
          TextInput({ text: this.usernameInput, placeholder: '请输入学号 / 教务账号' })
            .height(44)
            .borderRadius(12)
            .fontSize(14.5)
            .fontColor($r('app.color.drift_text_primary'))
            .placeholderColor($r('app.color.drift_text_tertiary'))
            .backgroundColor($r('app.color.drift_page_bg'))
            .onChange((val: string) => {
              this.usernameInput = val;
            })

          TextInput({ text: this.passwordInput, placeholder: '请输入统一认证密码（仅内存换票，不落盘）' })
            .type(InputType.Password)
            .height(44)
            .borderRadius(12)
            .fontSize(14.5)
            .fontColor($r('app.color.drift_text_primary'))
            .placeholderColor($r('app.color.drift_text_tertiary'))
            .backgroundColor($r('app.color.drift_page_bg'))
            .onChange((val: string) => {
              this.passwordInput = val;
            })
        } else {
          TextInput({ text: this.mobileInput, placeholder: '请输入 11 位绑定手机号' })
            .type(InputType.Number)
            .maxLength(11)
            .height(44)
            .borderRadius(12)
            .fontSize(14.5)
            .fontColor($r('app.color.drift_text_primary'))
            .placeholderColor($r('app.color.drift_text_tertiary'))
            .backgroundColor($r('app.color.drift_page_bg'))
            .onChange((val: string) => {
              this.mobileInput = val;
            })

          Row({ space: 8 }) {
            TextInput({ text: this.smsCodeInput, placeholder: '输入短信验证码' })
              .type(InputType.Number)
              .maxLength(6)
              .layoutWeight(1)
              .height(44)
              .borderRadius(12)
              .fontSize(14.5)
              .fontColor($r('app.color.drift_text_primary'))
              .placeholderColor($r('app.color.drift_text_tertiary'))
              .backgroundColor($r('app.color.drift_page_bg'))
              .onChange((val: string) => {
                this.smsCodeInput = val;
              })

            Button(this.smsCooldown > 0 ? `${this.smsCooldown}s` : '获取验证码', { type: ButtonType.Capsule })
              .height(42)
              .padding({ left: 14, right: 14 })
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.drift_accent'))
              .backgroundColor($r('app.color.drift_accent_soft'))
              .enabled(this.smsCooldown === 0 && !this.isSubmitting)
              .onClick(() => {
                this.handleSendSms();
              })
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding(14)
      .attributeModifier(
        new LiquidGlassModifier(this.liquidGlassEnabled, LiquidGlassVariant.SHEET, 18)
      )

      // 进度与错误反馈
      if (this.progressText.length > 0) {
        Text(this.progressText)
          .fontSize(12.5)
          .fontColor($r('app.color.drift_accent'))
          .width('100%')
          .padding({ left: 4, right: 4 })
      }
      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(12.5)
          .fontColor($r('app.color.drift_danger'))
          .width('100%')
          .padding({ left: 4, right: 4 })
      }

      // 登录并同步按钮
      Row({ space: 10 }) {
        Button('取消', { type: ButtonType.Capsule })
          .width(92)
          .height(44)
          .fontSize(14.5)
          .fontColor($r('app.color.drift_text_secondary'))
          .attributeModifier(
            new LiquidGlassModifier(this.liquidGlassEnabled, LiquidGlassVariant.CAPSULE, 999)
          )
          .onClick(() => {
            this.onClose();
          })

        Button(this.isSubmitting ? '登录同步中...' : '登录并同步课表', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor($r('app.color.drift_accent'))
          .enabled(!this.isSubmitting)
          .onClick(() => {
            this.handleSubmitLogin();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({
      left: 20,
      right: 20,
      top: 12,
      bottom: Math.max(this.bottomSafeHeight, 16) + 12
    })
  }
}
