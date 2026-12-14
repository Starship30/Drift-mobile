import {
  createDefaultAppConfig,
  DriftAppConfig
} from '../model/ScheduleModels';

enum SettingsRoute {
  ROOT = 'root',
  ACCOUNT = 'account',
  PARTNER = 'partner',
  UTILITY = 'utility',
  DATA = 'data',
  APPEARANCE = 'appearance',
  NOTIFICATIONS = 'notifications',
  ABOUT = 'about'
}

const COLOR_THEME_KEYS: string[] = ['classic', 'apple', 'morandi', 'monochrome'];
const COLOR_THEME_LABELS: string[] = ['纯蓝', '柔彩', '莫兰迪', '素墨'];
const REMINDER_OPTIONS: number[] = [5, 10, 15, 20, 30];

@Component
export struct SettingsView {
  @Prop config: DriftAppConfig = createDefaultAppConfig();
  @Prop isLoggedIn: boolean = false;
  @Prop semesterStartDate: string = '2026-09-07';
  @Prop courseCount: number = 10;
  @Prop dormName: string = '清风苑 3 栋 · 512';
  @Prop isSyncing: boolean = false;
  @Prop syncStatusText: string = '';
  @Prop topSafeHeight: number = 0;
  @Prop bottomInsetHeight: number = 104;

  @State currentRoute: SettingsRoute = SettingsRoute.ROOT;
  @State pairCodeDraft: string = '';
  @State partnerCodeDraft: string = '';
  @State relayUrlDraft: string = '';
  @State widgetPreviewSize: number = 1; // 0 = 2x2, 1 = 2x4, 2 = 4x4
  @State feedbackBanner: string = '';

  onOpenCampusLogin: () => void = () => {};
  onFullSyncSchool: () => void = () => {};
  onLogoutCampus: () => void = () => {};
  onCreateShareCode: () => void = () => {};
  onPushPartnerSync: () => void = () => {};
  onBindPartnerCode: (code: string) => void = () => {};
  onRefreshUtility: () => void = () => {};
  onOpenDormPicker: () => void = () => {};
  onUpdateConfig: (updated: DriftAppConfig) => void = () => {};
  onUpdateSemesterStart: (newDate: string) => void = () => {};
  onResetMockSchedule: () => void = () => {};

  aboutToAppear(): void {
    this.pairCodeDraft = this.config.pairCode;
    this.partnerCodeDraft = this.config.partnerPairCode;
    this.relayUrlDraft = this.config.customRelayUrl;
  }

  private cloneConfig(): DriftAppConfig {
    const copy: DriftAppConfig = {
      pairCode: this.config.pairCode,
      deviceId: this.config.deviceId,
      lastSyncAt: this.config.lastSyncAt,
      autoSync: this.config.autoSync,
      showWeekend: this.config.showWeekend,
      liquidGlassEnabled: this.config.liquidGlassEnabled,
      customBackgroundUri: this.config.customBackgroundUri,
      backgroundOverlayOpacity: this.config.backgroundOverlayOpacity,
      backgroundBlurRadius: this.config.backgroundBlurRadius,
      widgetOverlayOpacity: this.config.widgetOverlayOpacity,
      widgetBlurRadius: this.config.widgetBlurRadius,
      courseColorTheme: this.config.courseColorTheme,
      classReminderEnabled: this.config.classReminderEnabled,
      reminderMinutesBefore: this.config.reminderMinutesBefore,
      examReminderEnabled: this.config.examReminderEnabled,
      utilityLowBalanceAlert: this.config.utilityLowBalanceAlert,
      elecAlertThreshold: this.config.elecAlertThreshold,
      waterAlertThreshold: this.config.waterAlertThreshold,
      partnerPairCode: this.config.partnerPairCode,
      partnerName: this.config.partnerName,
      customRelayUrl: this.config.customRelayUrl,
      studentAccount: this.config.studentAccount,
      studentName: this.config.studentName,
      schoolName: this.config.schoolName
    };
    return copy;
  }

  private getAccountTitle(): string {
    if (this.isLoggedIn && this.config.studentAccount.length > 0) {
      return this.config.studentName.length > 0
        ? `${this.config.studentName} (${this.config.studentAccount})`
        : this.config.studentAccount;
    }
    return '登录校园账号';
  }

  private getAccountSubtitle(): string {
    if (this.isLoggedIn) {
      return `${this.config.schoolName} · 教务凭证有效`;
    }
    return `${this.config.schoolName} · 未登录（点击登录同步真实课表）`;
  }

  private getColorThemeLabel(): string {
    const idx: number = COLOR_THEME_KEYS.indexOf(this.config.courseColorTheme);
    return idx >= 0 ? COLOR_THEME_LABELS[idx] : '纯蓝';
  }

  private cycleColorTheme(): void {
    const idx: number = COLOR_THEME_KEYS.indexOf(this.config.courseColorTheme);
    const nextIdx: number = (idx + 1) % COLOR_THEME_KEYS.length;
    const next: DriftAppConfig = this.cloneConfig();
    next.courseColorTheme = COLOR_THEME_KEYS[nextIdx];
    this.onUpdateConfig(next);
  }

  private cycleReminderMinutes(): void {
    const idx: number = REMINDER_OPTIONS.indexOf(this.config.reminderMinutesBefore);
    const nextIdx: number = (idx + 1) % REMINDER_OPTIONS.length;
    const next: DriftAppConfig = this.cloneConfig();
    next.reminderMinutesBefore = REMINDER_OPTIONS[nextIdx];
    this.onUpdateConfig(next);
  }

  private shiftSemesterStart(deltaDays: number): void {
    const parts: string[] = this.semesterStartDate.split('-');
    if (parts.length !== 3) {
      return;
    }
    const y: number = Number(parts[0]);
    const m: number = Number(parts[1]);
    const d: number = Number(parts[2]);
    if (Number.isNaN(y) || Number.isNaN(m) || Number.isNaN(d)) {
      return;
    }
    const next: Date = new Date(y, m - 1, d + deltaDays);
    const nextStr: string = `${next.getFullYear()}-${`${next.getMonth() + 1}`.padStart(2, '0')}-${`${next.getDate()}`.padStart(2, '0')}`;
    this.onUpdateSemesterStart(nextStr);
    this.feedbackBanner = `开学日期已调整为 ${nextStr}`;
  }

  private getRouteTitle(): string {
    if (this.currentRoute === SettingsRoute.ACCOUNT) {
      return '校园账号';
    }
    if (this.currentRoute === SettingsRoute.PARTNER) {
      return '双人课表';
    }
    if (this.currentRoute === SettingsRoute.UTILITY) {
      return '宿舍水电与网费';
    }
    if (this.currentRoute === SettingsRoute.DATA) {
      return '课表与数据';
    }
    if (this.currentRoute === SettingsRoute.APPEARANCE) {
      return '外观与小组件';
    }
    if (this.currentRoute === SettingsRoute.NOTIFICATIONS) {
      return '通知与提醒';
    }
    if (this.currentRoute === SettingsRoute.ABOUT) {
      return '关于与反馈';
    }
    return '设置';
  }

  @Builder
  private buildNavHeader() {
    Row() {
      if (this.currentRoute !== SettingsRoute.ROOT) {
        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(16)
            .fontColor([$r('app.color.drift_accent')])
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
          Text('设置')
            .fontSize(15)
            .fontColor($r('app.color.drift_accent'))
        }
        .alignItems(VerticalAlign.Center)
        .width(68)
        .onClick(() => {
          this.feedbackBanner = '';
          this.currentRoute = SettingsRoute.ROOT;
        })
      } else {
        Row().width(68)
      }

      Blank()

      Text(this.getRouteTitle())
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.drift_text_primary'))

      Blank()

      Row().width(68)
    }
    .width('100%')
    .padding({
      left: 14,
      right: 14,
      top: this.topSafeHeight + 8,
      bottom: 10
    })
  }

  @Builder
  private buildHeroCard(iconRes: Resource, iconBg: string, title: string, desc: string) {
    Column({ space: 10 }) {
      Column() {
        SymbolGlyph(iconRes)
          .fontSize(26)
          .fontColor(['#FFFFFF'])
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .width(52)
      .height(52)
      .borderRadius(14)
      .backgroundColor(iconBg)

      Text(title)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.drift_text_primary'))

      Text(desc)
        .fontSize(12.5)
        .lineHeight(18)
        .textAlign(TextAlign.Center)
        .fontColor($r('app.color.drift_text_secondary'))
        .padding({ left: 10, right: 10 })
    }
    .alignItems(HorizontalAlign.Center)
    .width('100%')
    .padding({ top: 20, bottom: 20, left: 16, right: 16 })
    .borderRadius(18)
    .backgroundColor($r('app.color.drift_surface_elevated'))
    .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
  }

  @Builder
  private buildSectionLabel(label: string) {
    Text(label)
      .fontSize(12)
      .fontColor($r('app.color.drift_text_secondary'))
      .width('100%')
      .padding({ left: 8, top: 6, bottom: 2 })
  }

  @Builder
  private buildRootRow(
    iconRes: Resource,
    iconBg: string,
    isCircle: boolean,
    title: string,
    trailing: string,
    onTap: () => void
  ) {
    Row({ space: 12 }) {
      Column() {
        SymbolGlyph(iconRes)
          .fontSize(15)
          .fontColor(['#FFFFFF'])
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .width(28)
      .height(28)
      .borderRadius(isCircle ? 14 : 7)
      .backgroundColor(iconBg)

      Text(title)
        .fontSize(15)
        .fontColor($r('app.color.drift_text_primary'))
        .layoutWeight(1)

      Text(trailing)
        .fontSize(13.5)
        .fontColor($r('app.color.drift_text_secondary'))

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(13)
        .fontColor([$r('app.color.drift_text_tertiary')])
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
    }
    .width('100%')
    .padding({ top: 13, bottom: 13 })
    .onClick(() => {
      onTap();
    })
  }

  @Builder
  private buildInfoRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(14.5)
        .fontColor($r('app.color.drift_text_primary'))
      Blank()
      Text(value)
        .fontSize(14)
        .fontColor($r('app.color.drift_text_secondary'))
    }
    .width('100%')
    .padding({ top: 13, bottom: 13 })
  }

  @Builder
  private buildBlueActionRow(icon: string, label: string, onTap: () => void) {
    Row({ space: 10 }) {
      if (icon.length > 0) {
        Text(icon)
          .fontSize(15)
          .fontColor($r('app.color.drift_accent'))
      }
      Text(label)
        .fontSize(14.5)
        .fontColor($r('app.color.drift_accent'))
    }
    .width('100%')
    .padding({ top: 13, bottom: 13 })
    .onClick(() => {
      onTap();
    })
  }

  @Builder
  private buildToggleRow(label: string, isOn: boolean, onChange: (val: boolean) => void) {
    Row() {
      Text(label)
        .fontSize(14.5)
        .fontColor($r('app.color.drift_text_primary'))
        .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor($r('app.color.drift_success'))
        .onChange((checked: boolean) => {
          onChange(checked);
        })
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
  }

  // ===== 0. 设置首页 =====
  @Builder
  private buildRootPage() {
    Column({ space: 14 }) {
      // Group 1: 账号头像 + 双人课表
      Column() {
        Row({ space: 12 }) {
          Column() {
            Text('D')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
          }
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .width(48)
          .height(48)
          .borderRadius(24)
          .backgroundColor($r('app.color.drift_accent'))

          Column({ space: 3 }) {
            Text(this.getAccountTitle())
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.drift_text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.getAccountSubtitle())
              .fontSize(12)
              .fontColor(this.isLoggedIn ? $r('app.color.drift_text_secondary') : $r('app.color.drift_accent'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(13)
            .fontColor([$r('app.color.drift_text_tertiary')])
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        }
        .width('100%')
        .padding({ top: 14, bottom: 14 })
        .onClick(() => {
          if (!this.isLoggedIn) {
            this.onOpenCampusLogin();
          } else {
            this.currentRoute = SettingsRoute.ACCOUNT;
          }
        })

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        this.buildRootRow(
          $r('sys.symbol.person_2_fill'),
          '#FF2D55',
          true,
          '双人课表',
          this.config.partnerPairCode.length > 0 ? '已绑定' : '未绑定',
          () => {
            this.currentRoute = SettingsRoute.PARTNER;
          }
        )
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      // Group 2: 宿舍水电与网费 + 课表与数据
      Column() {
        this.buildRootRow(
          $r('sys.symbol.bolt_fill'),
          '#FF9500',
          false,
          '宿舍水电与网费',
          this.dormName,
          () => {
            this.currentRoute = SettingsRoute.UTILITY;
          }
        )

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        this.buildRootRow(
          $r('sys.symbol.arrow_2_circlepath'),
          '#32ADE6',
          false,
          '课表与数据',
          `${this.courseCount} 组课程`,
          () => {
            this.currentRoute = SettingsRoute.DATA;
          }
        )
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      // Group 3: 外观与小组件 + 通知与提醒
      Column() {
        this.buildRootRow(
          $r('sys.symbol.paintbrush_fill'),
          '#AF52DE',
          false,
          '外观与小组件',
          this.config.liquidGlassEnabled ? '液态玻璃' : '极简纯色',
          () => {
            this.currentRoute = SettingsRoute.APPEARANCE;
          }
        )

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        this.buildRootRow(
          $r('sys.symbol.bell_fill'),
          '#FF3B30',
          false,
          '通知与提醒',
          this.config.classReminderEnabled ? `课前 ${this.config.reminderMinutesBefore} 分` : '已关闭',
          () => {
            this.currentRoute = SettingsRoute.NOTIFICATIONS;
          }
        )
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      // Group 4: 关于与反馈
      Column() {
        this.buildRootRow(
          $r('sys.symbol.gearshape'),
          '#8E8E93',
          false,
          '关于与反馈',
          'v1.0.0',
          () => {
            this.currentRoute = SettingsRoute.ABOUT;
          }
        )
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
    }
    .width('100%')
  }

  // ===== 1. 校园账号 =====
  @Builder
  private buildAccountPage() {
    Column({ space: 12 }) {
      Column({ space: 8 }) {
        Column() {
          Text('D')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .width(64)
        .height(64)
        .borderRadius(32)
        .backgroundColor($r('app.color.drift_accent'))

        Text(this.getAccountTitle())
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.drift_text_primary'))

        Text(this.getAccountSubtitle())
          .fontSize(12.5)
          .fontColor($r('app.color.drift_text_secondary'))
      }
      .alignItems(HorizontalAlign.Center)
      .width('100%')
      .padding({ top: 20, bottom: 20 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('账号与同步')
      Column() {
        this.buildBlueActionRow('↻', this.isSyncing ? '正在同步整学期数据...' : '全量同步整学期数据', () => {
          this.feedbackBanner = '';
          this.onFullSyncSchool();
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildBlueActionRow('', this.isLoggedIn ? '切换校园账号' : '立即登录校园账号', () => {
          this.feedbackBanner = '';
          this.onOpenCampusLogin();
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('开学日期')
      Column() {
        Row() {
          Text('第 1 周周一')
            .fontSize(14.5)
            .fontColor($r('app.color.drift_text_primary'))
          Blank()
          Text(this.semesterStartDate)
            .fontSize(13.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.drift_text_primary'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .borderRadius(8)
            .backgroundColor($r('app.color.drift_card_bg'))
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        Row({ space: 10 }) {
          Button('提前 1 周', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(34)
            .fontSize(12.5)
            .fontColor($r('app.color.drift_accent'))
            .backgroundColor($r('app.color.drift_accent_soft'))
            .onClick(() => {
              this.shiftSemesterStart(-7);
            })
          Button('延后 1 周', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(34)
            .fontSize(12.5)
            .fontColor($r('app.color.drift_accent'))
            .backgroundColor($r('app.color.drift_accent_soft'))
            .onClick(() => {
              this.shiftSemesterStart(7);
            })
        }
        .width('100%')
        .padding({ top: 10, bottom: 12 })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      Button('退出登录', { type: ButtonType.Normal })
        .width('100%')
        .height(46)
        .borderRadius(16)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.drift_danger'))
        .backgroundColor($r('app.color.drift_surface_elevated'))
        .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
        .onClick(() => {
          this.onLogoutCampus();
          this.feedbackBanner = '已清除校园登录凭证';
          this.currentRoute = SettingsRoute.ROOT;
        })
    }
    .width('100%')
  }

  // ===== 2. 双人课表 =====
  @Builder
  private buildPartnerPage() {
    Column({ space: 12 }) {
      this.buildHeroCard(
        $r('sys.symbol.person_2_fill'),
        '#FF2D55',
        '双人课表',
        '通过 6 位邀请短码、8 位持久同步码或纯离线 DRIFT1: 口令与对方互通课表，分享时自动剥离个人笔记。'
      )

      this.buildSectionLabel('分享我的课表')
      Column() {
        this.buildBlueActionRow('➤', '生成 6 位分享短码', () => {
          this.feedbackBanner = '';
          this.onCreateShareCode();
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildBlueActionRow('↻', '创建并推送 8 位持久同步码', () => {
          this.feedbackBanner = '';
          this.onPushPartnerSync();
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('导入 / 绑定对方课表')
      Column() {
        TextInput({ text: this.partnerCodeDraft, placeholder: '粘贴 6 位短码或 8 位同步码' })
          .height(42)
          .fontSize(14)
          .fontColor($r('app.color.drift_text_primary'))
          .placeholderColor($r('app.color.drift_text_tertiary'))
          .backgroundColor(Color.Transparent)
          .onChange((val: string) => {
            this.partnerCodeDraft = val;
          })

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        this.buildBlueActionRow('', '导入 / 绑定对方课表', () => {
          this.feedbackBanner = '';
          this.onBindPartnerCode(this.partnerCodeDraft.trim());
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('高级：CLOUDFLARE WORKER 中转地址')
      Column() {
        TextInput({ text: this.relayUrlDraft, placeholder: 'https://starbase401.top/api/drift（留空默认）' })
          .height(44)
          .fontSize(13.5)
          .fontColor($r('app.color.drift_accent'))
          .placeholderColor($r('app.color.drift_text_tertiary'))
          .backgroundColor(Color.Transparent)
          .onChange((val: string) => {
            this.relayUrlDraft = val;
            const next: DriftAppConfig = this.cloneConfig();
            next.customRelayUrl = val.trim();
            this.onUpdateConfig(next);
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
    }
    .width('100%')
  }

  // ===== 3. 宿舍水电与网费 =====
  @Builder
  private buildUtilityPage() {
    Column({ space: 12 }) {
      this.buildHeroCard(
        $r('sys.symbol.bolt_fill'),
        '#FF9500',
        '宿舍水电与网费',
        '绑定所在楼栋与宿舍水电表具，自动查询智慧能源余额与校园网套餐，并在低余额时推送预警。'
      )

      this.buildSectionLabel('宿舍绑定')
      Column() {
        Row() {
          Text('当前宿舍')
            .fontSize(15)
            .fontColor($r('app.color.drift_text_primary'))
          Blank()
          Text(`${this.dormName} ›`)
            .fontSize(14)
            .fontColor($r('app.color.drift_accent'))
        }
        .width('100%')
        .padding({ top: 13, bottom: 13 })
        .onClick(() => {
          this.onOpenDormPicker();
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildBlueActionRow('', '立即刷新水电与校园网', () => {
          this.feedbackBanner = '';
          this.onRefreshUtility();
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('低余额提醒阈值')
      Column({ space: 4 }) {
        this.buildToggleRow('开启低余额本地通知预警', this.config.utilityLowBalanceAlert, (checked: boolean) => {
          const next: DriftAppConfig = this.cloneConfig();
          next.utilityLowBalanceAlert = checked;
          this.onUpdateConfig(next);
        })

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        Column({ space: 4 }) {
          Row() {
            Text('电费预警阈值')
              .fontSize(14)
              .fontColor($r('app.color.drift_text_primary'))
            Blank()
            Text(`${Math.round(this.config.elecAlertThreshold)} 度`)
              .fontSize(13.5)
              .fontColor($r('app.color.drift_text_secondary'))
          }
          .width('100%')

          Slider({ value: this.config.elecAlertThreshold, min: 5, max: 50, step: 1, style: SliderStyle.OutSet })
            .selectedColor($r('app.color.drift_accent'))
            .onChange((val: number) => {
              const next: DriftAppConfig = this.cloneConfig();
              next.elecAlertThreshold = val;
              this.onUpdateConfig(next);
            })
        }
        .padding({ top: 8, bottom: 4 })

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        Column({ space: 4 }) {
          Row() {
            Text('水费预警阈值')
              .fontSize(14)
              .fontColor($r('app.color.drift_text_primary'))
            Blank()
            Text(`${this.config.waterAlertThreshold.toFixed(1)} 吨`)
              .fontSize(13.5)
              .fontColor($r('app.color.drift_text_secondary'))
          }
          .width('100%')

          Slider({ value: this.config.waterAlertThreshold * 10, min: 10, max: 150, step: 5, style: SliderStyle.OutSet })
            .selectedColor($r('app.color.drift_accent'))
            .onChange((val: number) => {
              const next: DriftAppConfig = this.cloneConfig();
              next.waterAlertThreshold = val / 10;
              this.onUpdateConfig(next);
            })
        }
        .padding({ top: 8, bottom: 8 })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
    }
    .width('100%')
  }

  // ===== 4. 课表与数据 =====
  @Builder
  private buildDataPage() {
    Column({ space: 12 }) {
      this.buildHeroCard(
        $r('sys.symbol.arrow_2_circlepath'),
        '#32ADE6',
        '课表与数据',
        '导入或导出标准课表 JSON 文件，与安卓版及 iOS 版 DriftSchedule 导出格式完全互通。'
      )

      this.buildSectionLabel('导入与导出')
      Column() {
        this.buildBlueActionRow('↓', '从文件导入课表 JSON', () => {
          this.feedbackBanner = '已预留系统文件选择器导入入口';
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildBlueActionRow('↑', '导出 / 分享课表 JSON', () => {
          this.feedbackBanner = '当前缓存路径：filesDir/drift_schedule_cache.json';
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildBlueActionRow('❐', '恢复内置示例课表数据', () => {
          this.onResetMockSchedule();
          this.feedbackBanner = '已恢复默认示例课表';
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('本地缓存信息')
      Column() {
        this.buildInfoRow('课程组数', `${this.courseCount} 组`)
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildInfoRow('学期代码', '2026-2027-1')
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildInfoRow('手动调整', '无')
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildInfoRow('作息时间表', '官方 12 节 ›')
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
    }
    .width('100%')
  }

  // ===== 5. 外观与小组件 =====
  @Builder
  private buildAppearancePage() {
    Column({ space: 12 }) {
      this.buildHeroCard(
        $r('sys.symbol.paintbrush_fill'),
        '#AF52DE',
        '外观与小组件',
        '切换浅色与深色模式，分别定制主课表壁纸与小组件壁纸，并实时预览不同尺寸的小组件。'
      )

      this.buildSectionLabel('主题与材质')
      Column() {
        this.buildInfoRow('外观模式', '跟随系统 ⌄')
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildToggleRow('液态玻璃效果', this.config.liquidGlassEnabled, (checked: boolean) => {
          const next: DriftAppConfig = this.cloneConfig();
          next.liquidGlassEnabled = checked;
          this.onUpdateConfig(next);
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        Row() {
          Text('课程配色主题')
            .fontSize(14.5)
            .fontColor($r('app.color.drift_text_primary'))
          Blank()
          Text(`${this.getColorThemeLabel()} ⌄`)
            .fontSize(14)
            .fontColor($r('app.color.drift_text_secondary'))
        }
        .width('100%')
        .padding({ top: 13, bottom: 13 })
        .onClick(() => {
          this.cycleColorTheme();
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildToggleRow('周网格显示周末', this.config.showWeekend, (checked: boolean) => {
          const next: DriftAppConfig = this.cloneConfig();
          next.showWeekend = checked;
          this.onUpdateConfig(next);
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('主页面课表壁纸')
      Column({ space: 4 }) {
        this.buildBlueActionRow(
          '',
          this.config.customBackgroundUri.length > 0 ? '清除主课表壁纸遮罩' : '从相册选择主课表壁纸（切换演示遮罩）',
          () => {
            const next: DriftAppConfig = this.cloneConfig();
            next.customBackgroundUri = next.customBackgroundUri.length > 0 ? '' : 'preset_tint';
            this.onUpdateConfig(next);
          }
        )
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        Column({ space: 2 }) {
          Row() {
            Text('主课表遮罩透明度')
              .fontSize(14)
              .fontColor($r('app.color.drift_text_primary'))
            Blank()
            Text(`${Math.round(this.config.backgroundOverlayOpacity * 100)}%`)
              .fontSize(13.5)
              .fontColor($r('app.color.drift_text_secondary'))
          }
          .width('100%')

          Slider({
            value: Math.round(this.config.backgroundOverlayOpacity * 100),
            min: 0,
            max: 85,
            step: 5,
            style: SliderStyle.OutSet
          })
            .selectedColor($r('app.color.drift_accent'))
            .onChange((val: number) => {
              const next: DriftAppConfig = this.cloneConfig();
              next.backgroundOverlayOpacity = val / 100;
              this.onUpdateConfig(next);
            })
        }
        .padding({ top: 8, bottom: 4 })

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        Column({ space: 2 }) {
          Row() {
            Text('主课表背景模糊度')
              .fontSize(14)
              .fontColor($r('app.color.drift_text_primary'))
            Blank()
            Text(`${Math.round(this.config.backgroundBlurRadius)} pt`)
              .fontSize(13.5)
              .fontColor($r('app.color.drift_text_secondary'))
          }
          .width('100%')

          Slider({ value: this.config.backgroundBlurRadius, min: 0, max: 30, step: 2, style: SliderStyle.OutSet })
            .selectedColor($r('app.color.drift_accent'))
            .onChange((val: number) => {
              const next: DriftAppConfig = this.cloneConfig();
              next.backgroundBlurRadius = val;
              this.onUpdateConfig(next);
            })
        }
        .padding({ top: 8, bottom: 8 })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      // 桌面小组件预览卡片（对应截图 5）
      this.buildSectionLabel('桌面小组件预览')
      Column({ space: 12 }) {
        Row({ space: 4 }) {
          Button('2×2', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(30)
            .fontSize(12)
            .fontColor(this.widgetPreviewSize === 0 ? $r('app.color.drift_accent') : $r('app.color.drift_text_secondary'))
            .backgroundColor(this.widgetPreviewSize === 0 ? $r('app.color.drift_accent_soft') : Color.Transparent)
            .onClick(() => {
              this.widgetPreviewSize = 0;
            })
          Button('2×4', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(30)
            .fontSize(12)
            .fontColor(this.widgetPreviewSize === 1 ? $r('app.color.drift_accent') : $r('app.color.drift_text_secondary'))
            .backgroundColor(this.widgetPreviewSize === 1 ? $r('app.color.drift_accent_soft') : Color.Transparent)
            .onClick(() => {
              this.widgetPreviewSize = 1;
            })
          Button('4×4', { type: ButtonType.Capsule })
            .layoutWeight(1)
            .height(30)
            .fontSize(12)
            .fontColor(this.widgetPreviewSize === 2 ? $r('app.color.drift_accent') : $r('app.color.drift_text_secondary'))
            .backgroundColor(this.widgetPreviewSize === 2 ? $r('app.color.drift_accent_soft') : Color.Transparent)
            .onClick(() => {
              this.widgetPreviewSize = 2;
            })
        }
        .width('100%')
        .padding(3)
        .borderRadius(16)
        .backgroundColor($r('app.color.drift_card_bg'))

        // 小组件液态玻璃预览卡片
        Row({ space: 12 }) {
          Column({ space: 4 }) {
            Text('今日课表')
              .fontSize(11)
              .fontColor('#B3FFFFFF')
            Text('第 14 周')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor('#38BDF8')
            Text('12月11日 周五')
              .fontSize(10.5)
              .fontColor('#99FFFFFF')
            Blank()
            Text('共 2 节课')
              .fontSize(10)
              .fontColor('#60A5FA')
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(8)
              .backgroundColor('#2838BDF8')
          }
          .alignItems(HorizontalAlign.Start)
          .height(this.widgetPreviewSize === 2 ? 150 : 108)

          if (this.widgetPreviewSize >= 1) {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                Column()
                  .width(3)
                  .height(30)
                  .borderRadius(2)
                  .backgroundColor('#38BDF8')
                Column({ space: 2 }) {
                  Text('操作系统原理')
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#FFFFFF')
                  Text('07:50–09:30 · 理教 302')
                    .fontSize(10.5)
                    .fontColor('#B3FFFFFF')
                }
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')
              .padding(10)
              .borderRadius(12)
              .backgroundColor('#1EFFFFFF')
              .border({ width: 0.6, color: '#30FFFFFF' })

              if (this.widgetPreviewSize === 2) {
                Row({ space: 8 }) {
                  Column()
                    .width(3)
                    .height(30)
                    .borderRadius(2)
                    .backgroundColor('#34D399')
                  Column({ space: 2 }) {
                    Text('软件工程与架构')
                      .fontSize(13)
                      .fontWeight(FontWeight.Bold)
                      .fontColor('#FFFFFF')
                    Text('14:00–16:45 · 信工楼 502')
                      .fontSize(10.5)
                      .fontColor('#B3FFFFFF')
                  }
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .padding(10)
                .borderRadius(12)
                .backgroundColor('#1EFFFFFF')
                .border({ width: 0.6, color: '#30FFFFFF' })
              }
            }
            .layoutWeight(1)
          }
        }
        .width(this.widgetPreviewSize === 0 ? 156 : '100%')
        .padding(14)
        .borderRadius(20)
        .linearGradient({
          angle: 135,
          colors: [['#1E293B', 0.0], ['#312E81', 0.55], ['#4C1D95', 1.0]]
        })
        .border({ width: 1, color: '#33FFFFFF' })
      }
      .alignItems(HorizontalAlign.Center)
      .width('100%')
      .padding(14)
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
    }
    .width('100%')
  }

  // ===== 6. 通知与提醒 =====
  @Builder
  private buildNotificationsPage() {
    Column({ space: 12 }) {
      this.buildHeroCard(
        $r('sys.symbol.bell_fill'),
        '#FF3B30',
        '通知与提醒',
        '通过系统本地通知准时推送课前提醒、考试倒计时与水电低余额预警。'
      )

      this.buildSectionLabel('提醒开关')
      Column() {
        this.buildToggleRow('课前提醒', this.config.classReminderEnabled, (checked: boolean) => {
          const next: DriftAppConfig = this.cloneConfig();
          next.classReminderEnabled = checked;
          this.onUpdateConfig(next);
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        Row() {
          Text('提前提醒时间')
            .fontSize(14.5)
            .fontColor($r('app.color.drift_text_primary'))
          Blank()
          Text(`课前 ${this.config.reminderMinutesBefore} 分钟 ⌄`)
            .fontSize(14)
            .fontColor($r('app.color.drift_text_secondary'))
        }
        .width('100%')
        .padding({ top: 13, bottom: 13 })
        .onClick(() => {
          this.cycleReminderMinutes();
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildToggleRow('考试倒计时提醒', this.config.examReminderEnabled, (checked: boolean) => {
          const next: DriftAppConfig = this.cloneConfig();
          next.examReminderEnabled = checked;
          this.onUpdateConfig(next);
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildToggleRow('宿舍水电低余额预警', this.config.utilityLowBalanceAlert, (checked: boolean) => {
          const next: DriftAppConfig = this.cloneConfig();
          next.utilityLowBalanceAlert = checked;
          this.onUpdateConfig(next);
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      Button('立即重新排程未来 7 天本地通知', { type: ButtonType.Normal })
        .width('100%')
        .height(46)
        .borderRadius(16)
        .fontSize(14.5)
        .fontColor($r('app.color.drift_accent'))
        .backgroundColor($r('app.color.drift_surface_elevated'))
        .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
        .onClick(() => {
          this.feedbackBanner = '已完成未来 7 天课前提醒排程（模拟）';
        })
    }
    .width('100%')
  }

  // ===== 7. 关于与反馈 =====
  @Builder
  private buildAboutPage() {
    Column({ space: 12 }) {
      this.buildHeroCard(
        $r('sys.symbol.gearshape'),
        '#8E8E93',
        'Drift',
        '原生校园课表、学业成绩与宿舍水电助手。'
      )

      this.buildSectionLabel('应用信息')
      Column() {
        this.buildInfoRow('版本', '1.2.1')
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildInfoRow('最低系统', 'HarmonyOS NEXT')
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildInfoRow('包名', 'top.starbase401.drift')
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        this.buildInfoRow('云端同步协议', '/api/drift')
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('反馈与联系')
      Column() {
        Row() {
          Text('反馈邮箱')
            .fontSize(14.5)
            .fontColor($r('app.color.drift_accent'))
          Blank()
          Text('rex.zhuang401@gmail.com ↗')
            .fontSize(13.5)
            .fontColor($r('app.color.drift_text_secondary'))
        }
        .width('100%')
        .padding({ top: 14, bottom: 14 })
        .onClick(() => {
          this.feedbackBanner = '联系邮箱：rex.zhuang401@gmail.com';
        })

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        Row() {
          Text('开源地址')
            .fontSize(14.5)
            .fontColor($r('app.color.drift_accent'))
          Blank()
          Text('GitHub ↗')
            .fontSize(13.5)
            .fontColor($r('app.color.drift_text_secondary'))
        }
        .width('100%')
        .padding({ top: 14, bottom: 14 })
        .onClick(() => {
          this.feedbackBanner = '开源地址：https://github.com/Starship30/Drift-mobile';
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('法律与声明')
      Column() {
        this.buildInfoRow('免责声明', '›')
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
      .onClick(() => {
        this.feedbackBanner = '本应用仅用于个人校园课表与水电查询辅助展示';
      })
    }
    .width('100%')
  }

  build() {
    Column() {
      this.buildNavHeader()

      Scroll() {
        Column({ space: 12 }) {
          if (this.feedbackBanner.length > 0 || this.syncStatusText.length > 0) {
            Text(this.feedbackBanner.length > 0 ? this.feedbackBanner : this.syncStatusText)
              .fontSize(12)
              .fontColor($r('app.color.drift_accent'))
              .width('100%')
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .borderRadius(12)
              .backgroundColor($r('app.color.drift_accent_soft'))
          }

          if (this.currentRoute === SettingsRoute.ROOT) {
            this.buildRootPage()
          } else if (this.currentRoute === SettingsRoute.ACCOUNT) {
            this.buildAccountPage()
          } else if (this.currentRoute === SettingsRoute.PARTNER) {
            this.buildPartnerPage()
          } else if (this.currentRoute === SettingsRoute.UTILITY) {
            this.buildUtilityPage()
          } else if (this.currentRoute === SettingsRoute.DATA) {
            this.buildDataPage()
          } else if (this.currentRoute === SettingsRoute.APPEARANCE) {
            this.buildAppearancePage()
          } else if (this.currentRoute === SettingsRoute.NOTIFICATIONS) {
            this.buildNotificationsPage()
          } else {
            this.buildAboutPage()
          }
        }
        .width('100%')
        .padding({
          left: 14,
          right: 14,
          top: 6,
          bottom: this.bottomInsetHeight
        })
      }
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .layoutWeight(1)
      .width('100%')
      .backgroundColor($r('app.color.drift_card_bg'))
    }
    .width('100%')
    .height('100%')
  }
}
