import {
  createDefaultAppConfig,
  DEFAULT_SECTION_TIMES,
  DriftAppConfig,
  getDayOfWeekLabel,
  ScheduleOverride,
  SectionTime
} from '../model/ScheduleModels';

enum SettingsRoute {
  ROOT = 'root',
  ACCOUNT = 'account',
  PARTNER = 'partner',
  UTILITY = 'utility',
  DATA = 'data',
  SECTION_TIMES = 'section_times',
  OVERRIDES = 'overrides',
  APPEARANCE = 'appearance',
  NOTIFICATIONS = 'notifications',
  ABOUT = 'about',
  DISCLAIMER = 'disclaimer'
}

const COLOR_THEME_KEYS: string[] = ['apple', 'classic', 'morandi', 'monochrome'];
const COLOR_THEME_LABELS: string[] = ['柔彩', '纯蓝', '莫兰迪', '素墨'];
const APPEARANCE_KEYS: string[] = ['system', 'light', 'dark'];
const APPEARANCE_LABELS: string[] = ['跟随系统', '浅色模式', '深色模式'];
const REMINDER_OPTIONS: number[] = [5, 10, 15, 20, 30];

@Component
struct SettingsNavRow {
  @Prop iconRes: Resource = $r('sys.symbol.gearshape');
  @Prop iconBg: string = '#8E8E93';
  @Prop isCircle: boolean = false;
  @Prop title: string = '';
  @Prop trailing: string = '';
  onTap: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Column() {
        SymbolGlyph(this.iconRes)
          .fontSize(15)
          .fontColor(['#FFFFFF'])
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .width(28)
      .height(28)
      .borderRadius(this.isCircle ? 14 : 7)
      .backgroundColor(this.iconBg)

      Text(this.title)
        .fontSize(15)
        .fontColor($r('app.color.drift_text_primary'))
        .layoutWeight(1)

      Text(this.trailing)
        .fontSize(13.5)
        .fontColor($r('app.color.drift_text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 150 })

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(13)
        .fontColor([$r('app.color.drift_text_tertiary')])
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
    }
    .width('100%')
    .padding({ top: 13, bottom: 13 })
    .onClick(() => {
      this.onTap();
    })
  }
}

@Component
struct SettingsInfoRow {
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop showChevron: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      Text(this.label)
        .fontSize(14.5)
        .fontColor($r('app.color.drift_text_primary'))
      Blank()
      Text(this.value)
        .fontSize(14)
        .fontColor($r('app.color.drift_text_secondary'))
      if (this.showChevron) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(13)
          .fontColor([$r('app.color.drift_text_tertiary')])
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
      }
    }
    .width('100%')
    .padding({ top: 13, bottom: 13 })
    .onClick(() => {
      this.onTap();
    })
  }
}

@Component
struct SettingsActionRow {
  @Prop icon: string = '';
  @Prop label: string = '';
  @Prop isDestructive: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 10 }) {
      if (this.icon.length > 0) {
        Text(this.icon)
          .fontSize(15)
          .fontColor(this.isDestructive ? $r('app.color.drift_danger') : $r('app.color.drift_accent'))
      }
      Text(this.label)
        .fontSize(14.5)
        .fontColor(this.isDestructive ? $r('app.color.drift_danger') : $r('app.color.drift_accent'))
    }
    .width('100%')
    .padding({ top: 13, bottom: 13 })
    .onClick(() => {
      this.onTap();
    })
  }
}

@Component
struct SettingsToggleRow {
  @Prop label: string = '';
  @Prop isOn: boolean = false;
  onChange: (val: boolean) => void = () => {};

  build() {
    Row() {
      Text(this.label)
        .fontSize(14.5)
        .fontColor($r('app.color.drift_text_primary'))
        .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: this.isOn })
        .selectedColor($r('app.color.drift_success'))
        .onChange((checked: boolean) => {
          this.onChange(checked);
        })
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
  }
}

@Component
export struct SettingsView {
  @Prop config: DriftAppConfig = createDefaultAppConfig();
  @Prop isLoggedIn: boolean = false;
  @Prop semesterCode: string = '2026-2027-1';
  @Prop semesterStartDate: string = '2026-09-07';
  @Prop courseCount: number = 10;
  @Prop overrides: ScheduleOverride[] = [];
  @Prop sectionTimes: SectionTime[] = DEFAULT_SECTION_TIMES;
  @Prop dormName: string = '';
  @Prop hasCustomDorm: boolean = false;
  @Prop isSyncing: boolean = false;
  @Prop syncStatusText: string = '';
  @Prop topSafeHeight: number = 0;
  @Prop bottomInsetHeight: number = 104;

  @State currentRoute: SettingsRoute = SettingsRoute.ROOT;
  @State pairCodeDraft: string = '';
  @State partnerCodeDraft: string = '';
  @State relayUrlDraft: string = '';
  @State jsonImportDraft: string = '';
  @State showJsonImportBox: boolean = false;
  @State editingSectionNum: number = -1;
  @State editStartDraft: string = '';
  @State editEndDraft: string = '';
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
  onResetDormSelection: () => void = () => {};
  onExportScheduleJson: () => void = () => {};
  onImportScheduleJson: (rawJson: string) => boolean = () => false;
  onUpdateSectionTime: (section: number, startTime: string, endTime: string) => void = () => {};
  onResetSectionTimes: () => void = () => {};
  onRemoveOverride: (overrideId: string) => void = () => {};
  onClearAllOverrides: () => void = () => {};
  onUpdateConfig: (updated: DriftAppConfig) => void = () => {};
  onUpdateSemesterStart: (newDate: string) => void = () => {};
  onClearScheduleCache: () => void = () => {};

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
      widgetTransparentEnabled: this.config.widgetTransparentEnabled ?? true,
      widgetBgOpacity: this.config.widgetBgOpacity ?? 0.62,
      courseColorTheme: this.config.courseColorTheme,
      appearanceMode: this.config.appearanceMode,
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

  private getAppearanceModeLabel(): string {
    const idx: number = APPEARANCE_KEYS.indexOf(this.config.appearanceMode);
    return idx >= 0 ? APPEARANCE_LABELS[idx] : '跟随系统';
  }

  private setAppearanceMode(mode: string): void {
    const next: DriftAppConfig = this.cloneConfig();
    next.appearanceMode = mode;
    this.onUpdateConfig(next);
  }

  private getColorThemeLabel(): string {
    const idx: number = COLOR_THEME_KEYS.indexOf(this.config.courseColorTheme);
    return idx >= 0 ? COLOR_THEME_LABELS[idx] : '柔彩';
  }

  private setColorTheme(themeKey: string): void {
    const next: DriftAppConfig = this.cloneConfig();
    next.courseColorTheme = themeKey;
    this.onUpdateConfig(next);
  }

  private setReminderMinutes(mins: number): void {
    const next: DriftAppConfig = this.cloneConfig();
    next.reminderMinutesBefore = mins;
    this.onUpdateConfig(next);
  }

  private getParentRoute(): SettingsRoute {
    if (this.currentRoute === SettingsRoute.SECTION_TIMES || this.currentRoute === SettingsRoute.OVERRIDES) {
      return SettingsRoute.DATA;
    }
    if (this.currentRoute === SettingsRoute.DISCLAIMER) {
      return SettingsRoute.ABOUT;
    }
    return SettingsRoute.ROOT;
  }

  private getBackLabel(): string {
    if (this.currentRoute === SettingsRoute.SECTION_TIMES || this.currentRoute === SettingsRoute.OVERRIDES) {
      return '课表';
    }
    if (this.currentRoute === SettingsRoute.DISCLAIMER) {
      return '关于';
    }
    return '设置';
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
    if (this.currentRoute === SettingsRoute.SECTION_TIMES) {
      return '作息时间表';
    }
    if (this.currentRoute === SettingsRoute.OVERRIDES) {
      return '手动调整管理';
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
    if (this.currentRoute === SettingsRoute.DISCLAIMER) {
      return '免责声明';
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
          Text(this.getBackLabel())
            .fontSize(15)
            .fontColor($r('app.color.drift_accent'))
        }
        .alignItems(VerticalAlign.Center)
        .width(68)
        .onClick(() => {
          this.feedbackBanner = '';
          this.currentRoute = this.getParentRoute();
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
  private buildAppearanceModeMenu() {
    Menu() {
      ForEach(APPEARANCE_KEYS, (key: string, idx: number) => {
        MenuItem({
          content: APPEARANCE_LABELS[idx],
          labelInfo: this.config.appearanceMode === key ? '✓' : ''
        })
          .onClick(() => {
            this.setAppearanceMode(key);
          })
      }, (key: string) => `appear-menu-${key}`)
    }
  }

  @Builder
  private buildColorThemeMenu() {
    Menu() {
      ForEach(COLOR_THEME_KEYS, (key: string, idx: number) => {
        MenuItem({
          content: COLOR_THEME_LABELS[idx],
          labelInfo: this.config.courseColorTheme === key ? '✓' : ''
        })
          .onClick(() => {
            this.setColorTheme(key);
          })
      }, (key: string) => `theme-menu-${key}`)
    }
  }

  @Builder
  private buildReminderMenu() {
    Menu() {
      ForEach(REMINDER_OPTIONS, (mins: number) => {
        MenuItem({
          content: `课前 ${mins} 分钟`,
          labelInfo: this.config.reminderMinutesBefore === mins ? '✓' : ''
        })
          .onClick(() => {
            this.setReminderMinutes(mins);
          })
      }, (mins: number) => `rem-menu-${mins}`)
    }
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

        SettingsNavRow({
          iconRes: $r('sys.symbol.person_2_fill'),
          iconBg: '#FF2D55',
          isCircle: true,
          title: '双人课表',
          trailing: this.config.partnerPairCode.length > 0 ? '已绑定' : '未绑定',
          onTap: () => {
            this.currentRoute = SettingsRoute.PARTNER;
          }
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      // Group 2: 宿舍水电与网费 + 课表与数据
      Column() {
        SettingsNavRow({
          iconRes: $r('sys.symbol.bolt_fill'),
          iconBg: '#FF9500',
          isCircle: false,
          title: '宿舍水电与网费',
          trailing: this.dormName,
          onTap: () => {
            this.currentRoute = SettingsRoute.UTILITY;
          }
        })

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        SettingsNavRow({
          iconRes: $r('sys.symbol.arrow_2_circlepath'),
          iconBg: '#32ADE6',
          isCircle: false,
          title: '课表与数据',
          trailing: `${this.courseCount} 组课程`,
          onTap: () => {
            this.currentRoute = SettingsRoute.DATA;
          }
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      // Group 3: 外观与小组件 + 通知与提醒
      Column() {
        SettingsNavRow({
          iconRes: $r('sys.symbol.paintbrush_fill'),
          iconBg: '#AF52DE',
          isCircle: false,
          title: '外观与小组件',
          trailing: this.config.liquidGlassEnabled ? '液态玻璃' : '极简纯色',
          onTap: () => {
            this.currentRoute = SettingsRoute.APPEARANCE;
          }
        })

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

        SettingsNavRow({
          iconRes: $r('sys.symbol.bell_fill'),
          iconBg: '#FF3B30',
          isCircle: false,
          title: '通知与提醒',
          trailing: this.config.classReminderEnabled ? `课前 ${this.config.reminderMinutesBefore} 分` : '已关闭',
          onTap: () => {
            this.currentRoute = SettingsRoute.NOTIFICATIONS;
          }
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      // Group 4: 关于与反馈
      Column() {
        SettingsNavRow({
          iconRes: $r('sys.symbol.gearshape'),
          iconBg: '#8E8E93',
          isCircle: false,
          title: '关于与反馈',
          trailing: 'v1.2.3',
          onTap: () => {
            this.currentRoute = SettingsRoute.ABOUT;
          }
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
        SettingsActionRow({
          icon: '↻',
          label: this.isSyncing ? '正在同步整学期数据...' : '全量同步整学期数据',
          onTap: () => {
            this.feedbackBanner = '';
            this.onFullSyncSchool();
          }
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsActionRow({
          icon: '',
          label: this.isLoggedIn ? '切换校园账号' : '立即登录校园账号',
          onTap: () => {
            this.feedbackBanner = '';
            this.onOpenCampusLogin();
          }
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
        SettingsActionRow({
          icon: '➤',
          label: '生成 6 位分享短码',
          onTap: () => {
            this.feedbackBanner = '';
            this.onCreateShareCode();
          }
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsActionRow({
          icon: '↻',
          label: '创建并推送 8 位持久同步码',
          onTap: () => {
            this.feedbackBanner = '';
            this.onPushPartnerSync();
          }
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

        SettingsActionRow({
          icon: '',
          label: '导入 / 绑定对方课表',
          onTap: () => {
            this.feedbackBanner = '';
            this.onBindPartnerCode(this.partnerCodeDraft.trim());
          }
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
        SettingsActionRow({
          icon: '',
          label: '立即刷新水电与校园网',
          onTap: () => {
            this.feedbackBanner = '';
            this.onRefreshUtility();
          }
        })
        if (this.hasCustomDorm) {
          Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
          SettingsActionRow({
            icon: '',
            label: '恢复自动识别本人宿舍',
            isDestructive: true,
            onTap: () => {
              this.feedbackBanner = '';
              this.onResetDormSelection();
            }
          })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('低余额提醒阈值')
      Column({ space: 4 }) {
        SettingsToggleRow({
          label: '开启低余额本地通知预警',
          isOn: this.config.utilityLowBalanceAlert,
          onChange: (checked: boolean) => {
            const next: DriftAppConfig = this.cloneConfig();
            next.utilityLowBalanceAlert = checked;
            this.onUpdateConfig(next);
          }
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
        SettingsActionRow({
          icon: '↓',
          label: this.showJsonImportBox ? '收起 JSON 导入输入框' : '粘贴导入课表 JSON',
          onTap: () => {
            this.showJsonImportBox = !this.showJsonImportBox;
          }
        })
        if (this.showJsonImportBox) {
          Column({ space: 8 }) {
            TextArea({
              text: this.jsonImportDraft,
              placeholder: '粘贴标准 Drift 课表 JSON 内容...'
            })
              .height(110)
              .fontSize(12.5)
              .fontColor($r('app.color.drift_text_primary'))
              .placeholderColor($r('app.color.drift_text_tertiary'))
              .backgroundColor($r('app.color.drift_card_bg'))
              .borderRadius(12)
              .onChange((val: string) => {
                this.jsonImportDraft = val;
              })

            Row({ space: 10 }) {
              Button('取消', { type: ButtonType.Capsule })
                .height(34)
                .layoutWeight(1)
                .fontSize(13)
                .fontColor($r('app.color.drift_text_secondary'))
                .backgroundColor($r('app.color.drift_card_bg'))
                .onClick(() => {
                  this.showJsonImportBox = false;
                  this.jsonImportDraft = '';
                })
              Button('确认导入', { type: ButtonType.Capsule })
                .height(34)
                .layoutWeight(1)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
                .backgroundColor($r('app.color.drift_accent'))
                .onClick(() => {
                  const ok: boolean = this.onImportScheduleJson(this.jsonImportDraft);
                  if (ok) {
                    this.showJsonImportBox = false;
                    this.jsonImportDraft = '';
                    this.feedbackBanner = '课表 JSON 导入成功并已刷新缓存';
                  } else {
                    this.feedbackBanner = 'JSON 格式无效，请确认包含 courses 数组';
                  }
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding({ bottom: 12 })
        }
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsActionRow({
          icon: '↑',
          label: '复制导出课表 JSON 到剪贴板',
          onTap: () => {
            this.onExportScheduleJson();
            this.feedbackBanner = '已复制标准课表 JSON 到系统剪贴板';
          }
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsActionRow({
          icon: '✕',
          label: '清空本地课表缓存',
          onTap: () => {
            this.onClearScheduleCache();
            this.feedbackBanner = '已清空本地课表缓存';
          }
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('本地缓存信息')
      Column() {
        SettingsInfoRow({ label: '课程组数', value: `${this.courseCount} 组` })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsInfoRow({ label: '学期代码', value: this.semesterCode.length > 0 ? this.semesterCode : '2026-2027-1' })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsInfoRow({ label: '开学日期', value: this.semesterStartDate })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsInfoRow({
          label: '手动调整管理',
          value: this.overrides.length > 0 ? `${this.overrides.length} 项` : '无',
          showChevron: true,
          onTap: () => {
            this.feedbackBanner = '';
            this.currentRoute = SettingsRoute.OVERRIDES;
          }
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsInfoRow({
          label: '作息时间表',
          value: '12 节可自定义',
          showChevron: true,
          onTap: () => {
            this.feedbackBanner = '';
            this.editingSectionNum = -1;
            this.currentRoute = SettingsRoute.SECTION_TIMES;
          }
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

  // ===== 4.1 二级子页：官方/自定义 12 节作息时间表 =====
  @Builder
  private buildSectionTimesPage() {
    Column({ space: 12 }) {
      this.buildSectionLabel('点击任意节次即可修改起止时间（独立持久化，教务同步不覆盖）')
      Column() {
        ForEach(this.sectionTimes, (sec: SectionTime, idx: number) => {
          Column() {
            Row() {
              Text(`第 ${sec.section} 节`)
                .fontSize(14.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.drift_text_primary'))
              Blank()
              Text(`${sec.startTime} – ${sec.endTime}`)
                .fontSize(14)
                .fontColor(this.editingSectionNum === sec.section ? $r('app.color.drift_accent') : $r('app.color.drift_text_secondary'))
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .onClick(() => {
              if (this.editingSectionNum === sec.section) {
                this.editingSectionNum = -1;
              } else {
                this.editingSectionNum = sec.section;
                this.editStartDraft = sec.startTime;
                this.editEndDraft = sec.endTime;
              }
            })

            if (this.editingSectionNum === sec.section) {
              Row({ space: 8 }) {
                TextInput({ text: this.editStartDraft, placeholder: '07:50' })
                  .layoutWeight(1)
                  .height(36)
                  .fontSize(13)
                  .borderRadius(10)
                  .backgroundColor($r('app.color.drift_card_bg'))
                  .onChange((v: string) => {
                    this.editStartDraft = v;
                  })
                Text('–')
                  .fontSize(14)
                  .fontColor($r('app.color.drift_text_secondary'))
                TextInput({ text: this.editEndDraft, placeholder: '08:35' })
                  .layoutWeight(1)
                  .height(36)
                  .fontSize(13)
                  .borderRadius(10)
                  .backgroundColor($r('app.color.drift_card_bg'))
                  .onChange((v: string) => {
                    this.editEndDraft = v;
                  })
                Button('保存', { type: ButtonType.Capsule })
                  .height(34)
                  .padding({ left: 14, right: 14 })
                  .fontSize(12.5)
                  .fontColor('#FFFFFF')
                  .backgroundColor($r('app.color.drift_accent'))
                  .onClick(() => {
                    const sTrim: string = this.editStartDraft.trim();
                    const eTrim: string = this.editEndDraft.trim();
                    if (/^\d{2}:\d{2}$/.test(sTrim) && /^\d{2}:\d{2}$/.test(eTrim)) {
                      this.onUpdateSectionTime(sec.section, sTrim, eTrim);
                      this.editingSectionNum = -1;
                      this.feedbackBanner = `已更新第 ${sec.section} 节时间为 ${sTrim}–${eTrim}`;
                    } else {
                      this.feedbackBanner = '时间格式请使用 HH:MM（如 08:00）';
                    }
                  })
              }
              .width('100%')
              .padding({ bottom: 12 })
            }

            if (idx < this.sectionTimes.length - 1) {
              Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
            }
          }
        }, (sec: SectionTime) => `sec-time-${sec.section}-${sec.startTime}-${sec.endTime}`)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      Column() {
        SettingsActionRow({
          icon: '↻',
          label: '恢复韩师官方 12 节默认作息时间',
          onTap: () => {
            this.onResetSectionTimes();
            this.editingSectionNum = -1;
            this.feedbackBanner = '已恢复官方默认作息时间表';
          }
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

  // ===== 4.2 二级子页：手动调整管理（停课 / 自定义日程） =====
  @Builder
  private buildOverridesPage() {
    Column({ space: 12 }) {
      if (this.overrides.length === 0) {
        Column({ space: 8 }) {
          Text('暂无手动调整记录')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.drift_text_primary'))
          Text('在课表页左上角点击 + 可添加自定义日程，点击任意课程详情可设置单周停课。')
            .fontSize(12.5)
            .textAlign(TextAlign.Center)
            .fontColor($r('app.color.drift_text_secondary'))
        }
        .width('100%')
        .padding(24)
        .borderRadius(18)
        .backgroundColor($r('app.color.drift_surface_elevated'))
        .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
      } else {
        this.buildSectionLabel(`共 ${this.overrides.length} 项本地调整（与教务同步隔离）`)
        Column() {
          ForEach(this.overrides, (ov: ScheduleOverride, idx: number) => {
            Column() {
              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text(ov.type === 'custom' ? `[自定义] ${ov.name ?? '未命名'}` : `[停课] ${ov.courseKey.split('|')[0]}`)
                    .fontSize(14.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.drift_text_primary'))
                  Text(
                    ov.type === 'custom'
                      ? `${getDayOfWeekLabel(ov.dayOfWeek ?? 1)} 第 ${ov.startSection ?? 1}–${ov.endSection ?? 1} 节 · ${ov.scope === 'allWeeks' ? '全学期' : `第 ${ov.targetWeek} 周`}`
                      : (ov.scope === 'allWeeks'
                        ? '全学期隐藏'
                        : (ov.scope === 'fromWeek' ? `第 ${ov.targetWeek} 周及以后停课` : `仅第 ${ov.targetWeek} 周停课`))
                  )
                    .fontSize(12)
                    .fontColor($r('app.color.drift_text_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text('移除')
                  .fontSize(13)
                  .fontColor($r('app.color.drift_danger'))
                  .padding({ left: 10, right: 4, top: 6, bottom: 6 })
                  .onClick(() => {
                    this.onRemoveOverride(ov.id);
                  })
              }
              .width('100%')
              .padding({ top: 12, bottom: 12 })

              if (idx < this.overrides.length - 1) {
                Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
              }
            }
          }, (ov: ScheduleOverride) => `ov-item-${ov.id}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .borderRadius(18)
        .backgroundColor($r('app.color.drift_surface_elevated'))
        .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

        Column() {
          SettingsActionRow({
            icon: '',
            label: '清空全部手动调整',
            isDestructive: true,
            onTap: () => {
              this.onClearAllOverrides();
              this.feedbackBanner = '已清空全部停课与自定义日程';
            }
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .borderRadius(18)
        .backgroundColor($r('app.color.drift_surface_elevated'))
        .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
      }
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
        Row() {
          Text('外观模式')
            .fontSize(14.5)
            .fontColor($r('app.color.drift_text_primary'))
          Blank()
          Text(`${this.getAppearanceModeLabel()} ⌄`)
            .fontSize(14)
            .fontColor($r('app.color.drift_accent'))
        }
        .width('100%')
        .padding({ top: 13, bottom: 13 })
        .bindMenu(this.buildAppearanceModeMenu())

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsToggleRow({
          label: '液态玻璃效果',
          isOn: this.config.liquidGlassEnabled,
          onChange: (checked: boolean) => {
            const next: DriftAppConfig = this.cloneConfig();
            next.liquidGlassEnabled = checked;
            this.onUpdateConfig(next);
          }
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        Row() {
          Text('课程配色主题')
            .fontSize(14.5)
            .fontColor($r('app.color.drift_text_primary'))
          Blank()
          Text(`${this.getColorThemeLabel()} ⌄`)
            .fontSize(14)
            .fontColor($r('app.color.drift_accent'))
        }
        .width('100%')
        .padding({ top: 13, bottom: 13 })
        .bindMenu(this.buildColorThemeMenu())

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsToggleRow({
          label: '周网格显示周末',
          isOn: this.config.showWeekend,
          onChange: (checked: boolean) => {
            const next: DriftAppConfig = this.cloneConfig();
            next.showWeekend = checked;
            this.onUpdateConfig(next);
          }
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })

      this.buildSectionLabel('主页面课表壁纸')
      Column({ space: 4 }) {
        SettingsActionRow({
          icon: '',
          label: this.config.customBackgroundUri.length > 0 ? '清除主课表壁纸遮罩' : '开启主课表暗角遮罩预览',
          onTap: () => {
            const next: DriftAppConfig = this.cloneConfig();
            next.customBackgroundUri = next.customBackgroundUri.length > 0 ? '' : 'preset_tint';
            this.onUpdateConfig(next);
          }
        })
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

      // 桌面小组件透明度与预览
      this.buildSectionLabel('桌面小组件透明度与预览')
      Column({ space: 12 }) {
        SettingsToggleRow({
          label: '小组件透明效果',
          isOn: this.config.widgetTransparentEnabled !== false,
          onChange: (checked: boolean) => {
            const next: DriftAppConfig = this.cloneConfig();
            next.widgetTransparentEnabled = checked;
            this.onUpdateConfig(next);
          }
        })

        if (this.config.widgetTransparentEnabled !== false) {
          Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
          Column({ space: 2 }) {
            Row({ space: 8 }) {
              Text('背景不透明度')
                .fontSize(14)
                .fontColor($r('app.color.drift_text_primary'))
              Blank()
              Text(`${Math.round((this.config.widgetBgOpacity ?? 0.62) * 100)}%`)
                .fontSize(13.5)
                .fontColor($r('app.color.drift_text_secondary'))
              Text(
                (this.config.widgetBgOpacity ?? 0.62) <= 0.15
                  ? '全透玻璃'
                  : ((this.config.widgetBgOpacity ?? 0.62) >= 0.92 ? '实底卡片' : '磨砂玻璃')
              )
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.drift_accent'))
            }
            .width('100%')

            Slider({
              value: Math.round((this.config.widgetBgOpacity ?? 0.62) * 100),
              min: 0,
              max: 100,
              step: 2,
              style: SliderStyle.OutSet
            })
              .selectedColor($r('app.color.drift_accent'))
              .onChange((val: number) => {
                const next: DriftAppConfig = this.cloneConfig();
                next.widgetBgOpacity = val / 100;
                this.onUpdateConfig(next);
              })
          }
          .width('100%')
        }

        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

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
        .opacity(this.config.widgetTransparentEnabled === false ? 1.0 : Math.max(0.22, this.config.widgetBgOpacity ?? 0.62))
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
        SettingsToggleRow({
          label: '课前提醒',
          isOn: this.config.classReminderEnabled,
          onChange: (checked: boolean) => {
            const next: DriftAppConfig = this.cloneConfig();
            next.classReminderEnabled = checked;
            this.onUpdateConfig(next);
          }
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        Row() {
          Text('提前提醒时间')
            .fontSize(14.5)
            .fontColor($r('app.color.drift_text_primary'))
          Blank()
          Text(`课前 ${this.config.reminderMinutesBefore} 分钟 ⌄`)
            .fontSize(14)
            .fontColor($r('app.color.drift_accent'))
        }
        .width('100%')
        .padding({ top: 13, bottom: 13 })
        .bindMenu(this.buildReminderMenu())
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsToggleRow({
          label: '考试倒计时提醒',
          isOn: this.config.examReminderEnabled,
          onChange: (checked: boolean) => {
            const next: DriftAppConfig = this.cloneConfig();
            next.examReminderEnabled = checked;
            this.onUpdateConfig(next);
          }
        })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsToggleRow({
          label: '宿舍水电低余额预警',
          isOn: this.config.utilityLowBalanceAlert,
          onChange: (checked: boolean) => {
            const next: DriftAppConfig = this.cloneConfig();
            next.utilityLowBalanceAlert = checked;
            this.onUpdateConfig(next);
          }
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
        SettingsInfoRow({ label: '版本', value: '1.2.3' })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsInfoRow({ label: '最低系统', value: 'HarmonyOS NEXT' })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsInfoRow({ label: '包名', value: 'top.starbase401.drift' })
        Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
        SettingsInfoRow({ label: '云端同步协议', value: '/api/drift' })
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
        SettingsInfoRow({
          label: '免责声明',
          value: '',
          showChevron: true,
          onTap: () => {
            this.feedbackBanner = '';
            this.currentRoute = SettingsRoute.DISCLAIMER;
          }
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

  // ===== 7.1 二级子页：免责声明 =====
  @Builder
  private buildDisclaimerPage() {
    Column({ space: 12 }) {
      Column({ space: 10 }) {
        Text('隐私与免责声明')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.drift_text_primary'))
          .width('100%')

        Text('1. 本应用（Drift）为个人开源校园辅助工具，用于查询与展示个人课表、考试倒计时、成绩总览及宿舍水电网费。')
          .fontSize(13.5)
          .lineHeight(20)
          .fontColor($r('app.color.drift_text_secondary'))
          .width('100%')

        Text('2. 校园统一认证登录仅在本地直连学校官方认证与教务服务换取临时令牌，不向任何第三方服务器上传您的学号或密码，且不落盘保存明文密码。')
          .fontSize(13.5)
          .lineHeight(20)
          .fontColor($r('app.color.drift_text_secondary'))
          .width('100%')

        Text('3. 双人/搭子课表云端中转仅在您主动点击「分享/推送」时上传脱敏后的课程时间安排，自动剥离个人备注、调课记录及考试成绩。')
          .fontSize(13.5)
          .lineHeight(20)
          .fontColor($r('app.color.drift_text_secondary'))
          .width('100%')

        Text('4. 所有数据以学校教务系统与智慧能源官方平台实时公布为准，如遇教务调整请及时点击刷新。')
          .fontSize(13.5)
          .lineHeight(20)
          .fontColor($r('app.color.drift_text_secondary'))
          .width('100%')
      }
      .width('100%')
      .padding(18)
      .borderRadius(18)
      .backgroundColor($r('app.color.drift_surface_elevated'))
      .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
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
          } else if (this.currentRoute === SettingsRoute.SECTION_TIMES) {
            this.buildSectionTimesPage()
          } else if (this.currentRoute === SettingsRoute.OVERRIDES) {
            this.buildOverridesPage()
          } else if (this.currentRoute === SettingsRoute.APPEARANCE) {
            this.buildAppearancePage()
          } else if (this.currentRoute === SettingsRoute.NOTIFICATIONS) {
            this.buildNotificationsPage()
          } else if (this.currentRoute === SettingsRoute.DISCLAIMER) {
            this.buildDisclaimerPage()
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
