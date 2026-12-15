import { ExamItem, formatDateYmd } from '../model/ScheduleModels';
import { LiquidGlassModifier, LiquidGlassVariant } from './LiquidGlassModifier';

const EXAM_TYPE_OPTIONS: string[] = ['期末考试', '期中考试', '随堂测验', '补考'];

@Component
export struct AddExamSheet {
  @Prop liquidGlassEnabled: boolean = true;
  @Prop bottomSafeHeight: number = 24;

  @State courseName: string = '';
  @State examType: string = '期末考试';
  @State dateInput: string = formatDateYmd(new Date(Date.now() + 7 * 86400000));
  @State timeRangeInput: string = '09:00 - 11:00';
  @State locationInput: string = '';
  @State seatInput: string = '';
  @State remarkInput: string = '';
  @State errorTip: string = '';

  onConfirm: (exam: ExamItem) => void = () => {};
  onClose: () => void = () => {};

  private handleSave(): void {
    const cleanName: string = this.courseName.trim();
    if (cleanName.length === 0) {
      this.errorTip = '请先填写考试科目名称';
      return;
    }
    const cleanDate: string = this.dateInput.trim();
    if (cleanDate.length > 0 && !/^\d{4}-\d{2}-\d{2}$/.test(cleanDate)) {
      this.errorTip = '日期格式请使用 YYYY-MM-DD（如 2027-01-10），或留空表示待定';
      return;
    }
    const cleanSeat: string = this.seatInput.trim();
    const item: ExamItem = {
      id: `custom_${Date.now()}`,
      courseName: cleanName,
      examType: this.examType,
      date: cleanDate,
      timeRange: this.timeRangeInput.trim().length > 0 ? this.timeRangeInput.trim() : '时间待定',
      location: this.locationInput.trim().length > 0 ? this.locationInput.trim() : '考场待公布',
      seatNumber: cleanSeat.length > 0 ? (cleanSeat.includes('座位') ? cleanSeat : `座位 ${cleanSeat}`) : '',
      remark: this.remarkInput.trim(),
      finished: false,
      isCustom: true
    };
    this.onConfirm(item);
    this.onClose();
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text('添加考试倒计时')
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

      // 考试类型快捷选择胶囊
      Row({ space: 8 }) {
        ForEach(EXAM_TYPE_OPTIONS, (t: string) => {
          Button(t, { type: ButtonType.Capsule })
            .height(30)
            .padding({ left: 12, right: 12 })
            .fontSize(12)
            .fontWeight(this.examType === t ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.examType === t ? '#FFFFFF' : $r('app.color.drift_text_secondary'))
            .backgroundColor(this.examType === t ? $r('app.color.drift_accent') : $r('app.color.drift_card_bg'))
            .onClick(() => {
              this.examType = t;
            })
        }, (t: string) => `exam-type-${t}`)
      }
      .width('100%')

      Column({ space: 10 }) {
        TextInput({ text: this.courseName, placeholder: '科目名称（如：高等数学）' })
          .height(42)
          .borderRadius(12)
          .fontSize(14)
          .fontColor($r('app.color.drift_text_primary'))
          .placeholderColor($r('app.color.drift_text_tertiary'))
          .backgroundColor($r('app.color.drift_page_bg'))
          .onChange((v: string) => {
            this.courseName = v;
            this.errorTip = '';
          })

        Row({ space: 8 }) {
          TextInput({ text: this.dateInput, placeholder: 'YYYY-MM-DD' })
            .layoutWeight(1)
            .height(42)
            .borderRadius(12)
            .fontSize(13.5)
            .fontColor($r('app.color.drift_text_primary'))
            .placeholderColor($r('app.color.drift_text_tertiary'))
            .backgroundColor($r('app.color.drift_page_bg'))
            .onChange((v: string) => {
              this.dateInput = v;
              this.errorTip = '';
            })

          TextInput({ text: this.timeRangeInput, placeholder: '09:00 - 11:00' })
            .layoutWeight(1)
            .height(42)
            .borderRadius(12)
            .fontSize(13.5)
            .fontColor($r('app.color.drift_text_primary'))
            .placeholderColor($r('app.color.drift_text_tertiary'))
            .backgroundColor($r('app.color.drift_page_bg'))
            .onChange((v: string) => {
              this.timeRangeInput = v;
            })
        }
        .width('100%')

        Row({ space: 8 }) {
          TextInput({ text: this.locationInput, placeholder: '考场地点（如：理科楼 A105）' })
            .layoutWeight(2)
            .height(42)
            .borderRadius(12)
            .fontSize(13.5)
            .fontColor($r('app.color.drift_text_primary'))
            .placeholderColor($r('app.color.drift_text_tertiary'))
            .backgroundColor($r('app.color.drift_page_bg'))
            .onChange((v: string) => {
              this.locationInput = v;
            })

          TextInput({ text: this.seatInput, placeholder: '座位号' })
            .layoutWeight(1)
            .height(42)
            .borderRadius(12)
            .fontSize(13.5)
            .fontColor($r('app.color.drift_text_primary'))
            .placeholderColor($r('app.color.drift_text_tertiary'))
            .backgroundColor($r('app.color.drift_page_bg'))
            .onChange((v: string) => {
              this.seatInput = v;
            })
        }
        .width('100%')

        TextInput({ text: this.remarkInput, placeholder: '备注（选填，如：允许携带计算器）' })
          .height(42)
          .borderRadius(12)
          .fontSize(13.5)
          .fontColor($r('app.color.drift_text_primary'))
          .placeholderColor($r('app.color.drift_text_tertiary'))
          .backgroundColor($r('app.color.drift_page_bg'))
          .onChange((v: string) => {
            this.remarkInput = v;
          })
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
          .padding({ left: 4 })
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

        Button('保存考试', { type: ButtonType.Capsule })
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
