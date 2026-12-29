import { common, Want } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import {
  createEmptyLifeData,
  LifeOverviewData
} from '../model/ScheduleModels';
import { LiquidGlassModifier, LiquidGlassVariant } from '../components/LiquidGlassModifier';

@Component
struct LifeMetricCard {
  @Prop iconRes: Resource = $r('sys.symbol.bolt_fill');
  @Prop iconBgHex: string = '#FF9500';
  @Prop title: string = '';
  @Prop valueText: string = '--';
  @Prop unitText: string = '';
  @Prop subtitle: string = '';
  @Prop isWarning: boolean = false;

  build() {
    Column({ space: 10 }) {
      // 图标 + 名称
      Row({ space: 8 }) {
        Column() {
          SymbolGlyph(this.iconRes)
            .fontSize(15)
            .fontColor(['#FFFFFF'])
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .width(26)
        .height(26)
        .borderRadius(8)
        .backgroundColor(this.iconBgHex)

        Text(this.title)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.drift_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(VerticalAlign.Center)
      .width('100%')

      // 主数值 + 单位
      Row({ space: 3 }) {
        Text(this.valueText)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isWarning ? $r('app.color.drift_warning') : $r('app.color.drift_text_primary'))

        Text(this.unitText)
          .fontSize(12)
          .fontColor(this.isWarning ? $r('app.color.drift_warning') : $r('app.color.drift_text_secondary'))
          .margin({ bottom: 3 })
      }
      .alignItems(VerticalAlign.Bottom)
      .width('100%')

      // 副标题 / 预警提示
      Text(this.subtitle)
        .fontSize(11)
        .fontColor(this.isWarning ? $r('app.color.drift_warning') : $r('app.color.drift_text_tertiary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(14)
    .borderRadius(18)
    .backgroundColor($r('app.color.drift_surface_elevated'))
    .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
  }
}

@Component
export struct LifeView {
  @Prop lifeData: LifeOverviewData = createEmptyLifeData();
  @Prop topSafeHeight: number = 0;
  @Prop bottomInsetHeight: number = 104;
  @Prop liquidGlassEnabled: boolean = true;
  @Prop isRefreshing: boolean = false;
  @Prop statusTip: string = '';
  @Prop elecAlertThreshold: number = 18;
  @Prop waterAlertThreshold: number = 5.0;

  @State localTip: string = '';

  onRefreshRequest: () => void = () => {};
  onOpenDormPicker: () => void = () => {};

  private copyTextToClipboard(text: string): void {
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setDataSync(data);
    } catch (_err) {
      // Previewer 环境下静默降级
    }
  }

  private handleOpenWeChatRecharge(): void {
    try {
      const hostContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const want: Want = {
        action: 'ohos.want.action.viewData',
        uri: 'weixin://'
      };
      hostContext.startAbility(want).then(() => {
        this.localTip = '已拉起微信，请搜索「韩山师范学院智慧能源」缴费';
      }).catch(() => {
        this.copyTextToClipboard('韩山师范学院智慧能源');
        this.localTip = '未检测到微信，已复制「韩山师范学院智慧能源」供微信搜索缴费';
      });
    } catch (_err) {
      this.copyTextToClipboard('韩山师范学院智慧能源');
      this.localTip = '已复制「韩山师范学院智慧能源」，请在微信中搜索缴费';
    }
  }

  private getDisplayTip(): string {
    if (this.statusTip.length > 0) {
      return this.statusTip;
    }
    return this.localTip;
  }

  private getNetworkUnitText(): string {
    const exp: string = this.lifeData.network.expireDate.trim();
    if (exp.startsWith('¥') || exp.length === 0 || exp === '--') {
      return '余额';
    }
    return '到期';
  }

  private getNetworkSubtitle(): string {
    if (this.lifeData.isMock === true) {
      return `剩 20 天 · ${this.lifeData.network.planName}`;
    }
    const balStr: string = `余额 ¥${this.lifeData.network.balance.toFixed(1)}`;
    if (this.lifeData.network.planName.length > 0) {
      return `${balStr} · ${this.lifeData.network.planName}`;
    }
    return balStr;
  }

  @Builder
  private buildNavHeader() {
    Row() {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.house'))
          .fontSize(16)
          .fontColor([$r('app.color.drift_accent')])
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
      }
      .width(34)
      .height(34)
      .attributeModifier(
        new LiquidGlassModifier(this.liquidGlassEnabled, LiquidGlassVariant.BUTTON, 17)
      )
      .onClick(() => {
        this.onOpenDormPicker();
      })

      Blank()

      Text('校园生活')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.drift_text_primary'))

      Blank()

      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.arrow_clockwise'))
          .fontSize(16)
          .fontColor([$r('app.color.drift_accent')])
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
      }
      .width(34)
      .height(34)
      .attributeModifier(
        new LiquidGlassModifier(this.liquidGlassEnabled, LiquidGlassVariant.BUTTON, 17)
      )
      .enabled(!this.isRefreshing)
      .onClick(() => {
        this.onRefreshRequest();
      })
    }
    .width('100%')
    .padding({
      left: 14,
      right: 14,
      top: this.topSafeHeight + 6,
      bottom: 8
    })
  }

  build() {
    Column() {
      this.buildNavHeader()

      Scroll() {
        Column({ space: 12 }) {
          if (this.getDisplayTip().length > 0) {
            Text(this.getDisplayTip())
              .fontSize(11.5)
              .fontColor($r('app.color.drift_accent'))
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .borderRadius(12)
              .backgroundColor($r('app.color.drift_accent_soft'))
          } else if (this.lifeData.isMock === true) {
            Text('尚未同步水电与校园网 · 登录校园账号后点击右上角刷新')
              .fontSize(11.5)
              .fontColor($r('app.color.drift_text_secondary'))
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .borderRadius(12)
              .backgroundColor($r('app.color.drift_surface_elevated'))
          }

          // 宿舍名称与更新时间行
          Row() {
            Text(this.lifeData.utility.dormName)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.drift_text_secondary'))

            Blank()

            Text(this.lifeData.utility.updatedAt)
              .fontSize(11.5)
              .fontColor($r('app.color.drift_text_tertiary'))
          }
          .width('100%')
          .padding({ left: 2, right: 2 })

          // 2x2 水电网费看板 - 第一行：照明插座 + 空调电费
          Row({ space: 10 }) {
            LifeMetricCard({
              iconRes: $r('sys.symbol.bolt_fill'),
              iconBgHex: '#FF9500',
              title: '照明插座',
              valueText: this.lifeData.utility.hasLightMeter === false && this.lifeData.isMock !== true
                ? '--'
                : this.lifeData.utility.lightRemainKwh.toFixed(1),
              unitText: '度',
              subtitle: this.lifeData.utility.hasLightMeter === false && this.lifeData.isMock !== true
                ? (this.isRefreshing ? '正在查询余额...' : '未查到绑定表具')
                : (this.lifeData.utility.lightRemainKwh < this.elecAlertThreshold
                  ? '余额偏低 · 建议及时充值'
                  : `日均 ${this.lifeData.utility.lightDailyAvg.toFixed(1)} 度 · 约用 ${this.lifeData.utility.lightEstimatedDays} 天`),
              isWarning: this.lifeData.utility.hasLightMeter !== false && this.lifeData.utility.lightRemainKwh < this.elecAlertThreshold
            })
              .layoutWeight(1)

            LifeMetricCard({
              iconRes: $r('sys.symbol.bolt_fill'),
              iconBgHex: '#34C759',
              title: '空调电费',
              valueText: this.lifeData.utility.hasAcMeter === false && this.lifeData.isMock !== true
                ? '--'
                : this.lifeData.utility.acRemainKwh.toFixed(1),
              unitText: '度',
              subtitle: this.lifeData.utility.hasAcMeter === false && this.lifeData.isMock !== true
                ? (this.isRefreshing ? '正在查询余额...' : '未查到绑定表具')
                : (this.lifeData.utility.acRemainKwh < this.elecAlertThreshold
                  ? '余额偏低 · 建议及时充值'
                  : `日均 ${this.lifeData.utility.acDailyAvg.toFixed(1)} 度 · 约用 ${this.lifeData.utility.acEstimatedDays} 天`),
              isWarning: this.lifeData.utility.hasAcMeter !== false && this.lifeData.utility.acRemainKwh < this.elecAlertThreshold
            })
              .layoutWeight(1)
          }
          .width('100%')

          // 2x2 水电网费看板 - 第二行：生活用水 + 校园网
          Row({ space: 10 }) {
            LifeMetricCard({
              iconRes: $r('sys.symbol.drop_fill'),
              iconBgHex: '#FF9F0A',
              title: '生活用水',
              valueText: this.lifeData.utility.hasWaterMeter === false && this.lifeData.isMock !== true
                ? '--'
                : this.lifeData.utility.waterRemainTon.toFixed(1),
              unitText: '吨',
              subtitle: this.lifeData.utility.hasWaterMeter === false && this.lifeData.isMock !== true
                ? (this.isRefreshing ? '正在查询余额...' : '未查到绑定表具')
                : (this.lifeData.utility.waterRemainTon < this.waterAlertThreshold
                  ? '余额偏低 · 建议及时充值'
                  : `日均 ${this.lifeData.utility.waterDailyAvg.toFixed(1)} 吨 · 约用 ${this.lifeData.utility.waterEstimatedDays} 天`),
              isWarning: this.lifeData.utility.hasWaterMeter !== false && this.lifeData.utility.waterRemainTon < this.waterAlertThreshold
            })
              .layoutWeight(1)

            LifeMetricCard({
              iconRes: $r('sys.symbol.wifi'),
              iconBgHex: '#5856D6',
              title: '校园网',
              valueText: this.lifeData.network.expireDate,
              unitText: this.getNetworkUnitText(),
              subtitle: this.getNetworkSubtitle(),
              isWarning: false
            })
              .layoutWeight(1)
          }
          .width('100%')

          // 流量与在线终端信息卡（对齐 Android / iOS：校园网未开通套餐时隐藏在线终端与流量）
          if (this.lifeData.isMock === true || this.lifeData.network.planName !== '未开通套餐') {
            Column() {
              Row() {
                Text('本月已用流量')
                  .fontSize(14)
                  .fontColor($r('app.color.drift_text_secondary'))
                Blank()
                Text(this.lifeData.network.usedFlowText !== undefined && this.lifeData.network.usedFlowText.length > 0
                  ? this.lifeData.network.usedFlowText
                  : `${this.lifeData.network.usedGb.toFixed(1)} GB`)
                  .fontSize(14.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.drift_text_primary'))
              }
              .width('100%')
              .padding({ top: 14, bottom: 14 })

              Divider()
                .strokeWidth(0.5)
                .color($r('app.color.drift_grid_line'))

              Row() {
                Text('当前在线终端')
                  .fontSize(14)
                  .fontColor($r('app.color.drift_text_secondary'))
                Blank()
                Text(`${this.lifeData.network.onlineDevices} / ${this.lifeData.network.maxOnlineDevices} 台`)
                  .fontSize(14.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.drift_text_primary'))
              }
              .width('100%')
              .padding({ top: 14, bottom: 14 })
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
            .borderRadius(18)
            .backgroundColor($r('app.color.drift_surface_elevated'))
            .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
          }

          // 打开微信前往充值卡片按钮
          Button({ type: ButtonType.Normal }) {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.message_fill'))
                .fontSize(16)
                .fontColor([$r('app.color.drift_success')])
                .renderingStrategy(SymbolRenderingStrategy.SINGLE)
              Text('打开微信前往充值')
                .fontSize(14.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.drift_success'))
            }
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .height(48)
          .borderRadius(16)
          .backgroundColor($r('app.color.drift_surface_elevated'))
          .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
          .onClick(() => {
            this.handleOpenWeChatRecharge();
          })
        }
        .width('100%')
        .padding({
          left: 14,
          right: 14,
          top: 10,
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
