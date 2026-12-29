import { pickCourseColor, ScheduleOverride } from '../model/ScheduleModels';
import { LiquidGlassModifier, LiquidGlassVariant } from './LiquidGlassModifier';

const DAY_LABELS: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

@Component
export struct AddCustomCourseSheet {
  @Prop currentWeek: number = 1;
  @Prop liquidGlassEnabled: boolean = true;
  @Prop bottomSafeHeight: number = 24;

  @State titleInput: string = '';
  @State locationInput: string = '';
  @State teacherInput: string = '';
  @State dayOfWeek: number = 1;
  @State startSection: number = 1;
  @State endSection: number = 2;
  @State scopeAllWeeks: boolean = false;
  @State errorTip: string = '';

  onConfirm: (override: ScheduleOverride) => void = () => {};
  onClose: () => void = () => {};

  private handleSave(): void {
    const cleanName: string = this.titleInput.trim();
    if (cleanName.length === 0) {
      this.errorTip = '请输入日程或课程名称';
      return;
    }
    const safeStart: number = Math.max(1, Math.min(12, this.startSection));
    const safeEnd: number = Math.max(safeStart, Math.min(12, this.endSection));
    const weeksList: number[] = [];
    if (this.scopeAllWeeks) {
      for (let w = 1; w <= 20; w++) {
        weeksList.push(w);
      }
    } else {
      weeksList.push(this.currentWeek);
    }

    const item: ScheduleOverride = {
      id: `custom_course_${Date.now()}`,
      type: 'custom',
      courseKey: `${cleanName}|${this.dayOfWeek}|${safeStart}`,
      scope: this.scopeAllWeeks ? 'allWeeks' : 'singleWeek',
      targetWeek: this.currentWeek,
      name: cleanName,
      location: this.locationInput.trim(),
      teacher: this.teacherInput.trim(),
      dayOfWeek: this.dayOfWeek,
      startSection: safeStart,
      endSection: safeEnd,
      weeks: weeksList,
      colorHex: pickCourseColor(cleanName)
    };
    this.onConfirm(item);
    this.onClose();
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text('添加自定义日程')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.drift_text_primary'))
        Blank()
        Text('关闭')
          .fontSize(14.5)
          .fontColor($r('app.color.drift_accent'))
          .onClick(() => {
            this.onClose();
          })
      }
      .width('100%')

      Column({ space: 10 }) {
        TextInput({ text: this.titleInput, placeholder: '日程 / 课程名称（如：社团例会、实验补课）' })
          .height(42)
          .borderRadius(12)
          .fontSize(14)
          .fontColor($r('app.color.drift_text_primary'))
          .placeholderColor($r('app.color.drift_text_tertiary'))
          .backgroundColor($r('app.color.drift_page_bg'))
          .onChange((v: string) => {
            this.titleInput = v;
            this.errorTip = '';
          })

        Row({ space: 8 }) {
          TextInput({ text: this.locationInput, placeholder: '地点（选填）' })
            .layoutWeight(1)
            .height(42)
            .borderRadius(12)
            .fontSize(13.5)
            .fontColor($r('app.color.drift_text_primary'))
            .placeholderColor($r('app.color.drift_text_tertiary'))
            .backgroundColor($r('app.color.drift_page_bg'))
            .onChange((v: string) => {
              this.locationInput = v;
            })

          TextInput({ text: this.teacherInput, placeholder: '备注 / 负责人（选填）' })
            .layoutWeight(1)
            .height(42)
            .borderRadius(12)
            .fontSize(13.5)
            .fontColor($r('app.color.drift_text_primary'))
            .placeholderColor($r('app.color.drift_text_tertiary'))
            .backgroundColor($r('app.color.drift_page_bg'))
            .onChange((v: string) => {
              this.teacherInput = v;
            })
        }
        .width('100%')

        // 星期选择
        Scroll() {
          Row({ space: 6 }) {
            ForEach(DAY_LABELS, (lbl: string, idx: number) => {
              Button(lbl, { type: ButtonType.Capsule })
                .height(30)
                .padding({ left: 10, right: 10 })
                .fontSize(12)
                .fontWeight(this.dayOfWeek === idx + 1 ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.dayOfWeek === idx + 1 ? '#FFFFFF' : $r('app.color.drift_text_secondary'))
                .backgroundColor(this.dayOfWeek === idx + 1 ? $r('app.color.drift_accent') : $r('app.color.drift_card_bg'))
                .onClick(() => {
                  this.dayOfWeek = idx + 1;
                })
            }, (lbl: string, idx: number) => `custom-day-${idx}`)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')

        // 节次范围与生效范围
        Row({ space: 10 }) {
          Row({ space: 6 }) {
            Text('开始节')
              .fontSize(12.5)
              .fontColor($r('app.color.drift_text_secondary'))
            Button('-', { type: ButtonType.Circle })
              .width(26)
              .height(26)
              .fontSize(14)
              .fontColor($r('app.color.drift_accent'))
              .backgroundColor($r('app.color.drift_accent_soft'))
              .onClick(() => {
                if (this.startSection > 1) {
                  this.startSection -= 1;
                }
              })
            Text(`${this.startSection}`)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.drift_text_primary'))
              .width(20)
              .textAlign(TextAlign.Center)
            Button('+', { type: ButtonType.Circle })
              .width(26)
              .height(26)
              .fontSize(14)
              .fontColor($r('app.color.drift_accent'))
              .backgroundColor($r('app.color.drift_accent_soft'))
              .onClick(() => {
                if (this.startSection < 12) {
                  this.startSection += 1;
                  if (this.endSection < this.startSection) {
                    this.endSection = this.startSection;
                  }
                }
              })
          }
          .alignItems(VerticalAlign.Center)

          Blank()

          Row({ space: 6 }) {
            Text('结束节')
              .fontSize(12.5)
              .fontColor($r('app.color.drift_text_secondary'))
            Button('-', { type: ButtonType.Circle })
              .width(26)
              .height(26)
              .fontSize(14)
              .fontColor($r('app.color.drift_accent'))
              .backgroundColor($r('app.color.drift_accent_soft'))
              .onClick(() => {
                if (this.endSection > this.startSection) {
                  this.endSection -= 1;
                }
              })
            Text(`${this.endSection}`)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.drift_text_primary'))
              .width(20)
              .textAlign(TextAlign.Center)
            Button('+', { type: ButtonType.Circle })
              .width(26)
              .height(26)
              .fontSize(14)
              .fontColor($r('app.color.drift_accent'))
              .backgroundColor($r('app.color.drift_accent_soft'))
              .onClick(() => {
                if (this.endSection < 12) {
                  this.endSection += 1;
                }
              })
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')

        Row() {
          Text(this.scopeAllWeeks ? '生效范围：全学期每周' : `生效范围：仅第 ${this.currentWeek} 周`)
            .fontSize(13)
            .fontColor($r('app.color.drift_text_secondary'))
          Blank()
          Toggle({ type: ToggleType.Switch, isOn: this.scopeAllWeeks })
            .selectedColor($r('app.color.drift_success'))
            .onChange((checked: boolean) => {
              this.scopeAllWeeks = checked;
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(14)
      .attributeModifier(
        new LiquidGlassModifier(this.liquidGlassEnabled, LiquidGlassVariant.SHEET, 18)
      )

      if (this.errorTip.length > 0) {
        Text(this.errorTip)
          .fontSize(12)
          .fontColor($r('app.color.drift_danger'))
          .width('100%')
      }

      Row({ space: 10 }) {
        Button('取消', { type: ButtonType.Capsule })
          .width(90)
          .height(44)
          .fontSize(14)
          .fontColor($r('app.color.drift_text_secondary'))
          .backgroundColor($r('app.color.drift_card_bg'))
          .onClick(() => {
            this.onClose();
          })

        Button('添加至课表', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor($r('app.color.drift_accent'))
          .onClick(() => {
            this.handleSave();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({
      left: 20,
      right: 20,
      top: 14,
      bottom: Math.max(this.bottomSafeHeight, 16) + 12
    })
  }
}
