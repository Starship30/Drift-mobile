import {
  CourseItem,
  formatWeeksRange,
  getCourseTimeRange,
  getDayOfWeekLabel,
  SectionTime,
  SectionTimeRange
} from '../model/ScheduleModels';
import { LiquidGlassModifier, LiquidGlassVariant } from './LiquidGlassModifier';

function applyHexAlpha(hex: string, alphaHex: string): string {
  const clean: string = hex.startsWith('#') ? hex.substring(1) : hex;
  if (clean.length === 6) {
    return `#${alphaHex}${clean}`;
  }
  return `#${alphaHex}007AFF`;
}

@Component
export struct CourseDetailSheet {
  @Prop course: CourseItem = {
    id: '',
    name: '',
    teacher: '',
    location: '',
    dayOfWeek: 1,
    startSection: 1,
    endSection: 2,
    weeks: [],
    colorHex: '#007AFF'
  };
  @Prop sectionTimes: SectionTime[] = [];
  @Prop sectionTimeRanges: SectionTimeRange[] = [];
  @Prop currentWeek: number = 1;
  @Prop isPartnerMode: boolean = false;
  @Prop liquidGlassEnabled: boolean = true;
  @Prop bottomSafeHeight: number = 28;
  @State noteDraft: string = '';
  @State isEditingNote: boolean = false;
  @State showDeleteChoices: boolean = false;
  onSaveNote: (course: CourseItem, noteText: string) => void = () => {};
  onSkipCourse: (course: CourseItem, weekNum: number, scope: string) => void = () => {};
  onDeleteCustomCourse: (courseId: string) => void = () => {};
  onClose: () => void = () => {};

  aboutToAppear(): void {
    this.noteDraft = this.course.note !== undefined ? this.course.note : '';
  }

  @Builder
  private buildTelemetryRow(label: string, value: string, isLast: boolean) {
    Column() {
      Row() {
        Text(label)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.drift_text_secondary'))
          .width(76)

        Text(value)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.drift_text_primary'))
          .layoutWeight(1)
          .textAlign(TextAlign.End)
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })

      if (!isLast) {
        Divider()
          .strokeWidth(0.5)
          .color($r('app.color.drift_grid_line'))
      }
    }
    .width('100%')
  }

  private getRoomDisplayText(): string {
    if (this.course.roomAddress !== undefined && this.course.roomAddress.trim().length > 0) {
      return this.course.roomAddress.trim();
    }
    return this.course.location.length > 0 ? this.course.location : '待定';
  }

  private getWeeksDisplayText(): string {
    if (this.course.weekState !== undefined && this.course.weekState.trim().length > 0) {
      return `第 ${this.course.weekState.trim()} 周`;
    }
    return formatWeeksRange(this.course.weeks);
  }

  private hasMetaSection(): boolean {
    const hasCode: boolean = this.course.courseCode !== undefined && this.course.courseCode.length > 0;
    const hasNo: boolean = this.course.lessonNo !== undefined && this.course.lessonNo.length > 0;
    const hasCount: boolean = this.course.studentCount !== undefined && this.course.studentCount > 0;
    return hasCode || hasNo || hasCount;
  }

  build() {
    Column({ space: 14 }) {
      // 顶部课程标题、精确时间与主题色标识
      Row({ space: 12 }) {
        Column()
          .width(5)
          .height(46)
          .borderRadius(3)
          .backgroundColor(this.course.colorHex)

        Column({ space: 5 }) {
          Text(this.course.name)
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.drift_text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Row({ space: 6 }) {
            Text(`${getDayOfWeekLabel(this.course.dayOfWeek)} · 第 ${this.course.startSection}–${this.course.endSection} 节`)
              .fontSize(11.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.course.colorHex)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(10)
              .backgroundColor(applyHexAlpha(this.course.colorHex, '22'))

            Text(getCourseTimeRange(this.course, this.sectionTimes, this.sectionTimeRanges))
              .fontSize(11.5)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.drift_accent'))
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(10)
              .backgroundColor($r('app.color.drift_accent_soft'))

            if (this.course.credit !== undefined) {
              Text(`${this.course.credit.toFixed(1)} 学分`)
                .fontSize(11.5)
                .fontColor($r('app.color.drift_text_secondary'))
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(10)
                .backgroundColor($r('app.color.drift_card_bg'))
            }
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')

      // 课程排课详细信息面板（对齐教务详情页：时间、教室地址、教师、教学周）
      Column() {
        this.buildTelemetryRow(
          '上课时间',
          getCourseTimeRange(this.course, this.sectionTimes, this.sectionTimeRanges),
          false
        )
        this.buildTelemetryRow('上课教室', this.getRoomDisplayText(), false)
        this.buildTelemetryRow('授课教师', this.course.teacher.length > 0 ? this.course.teacher : '未填写', false)
        this.buildTelemetryRow('教学周次', this.getWeeksDisplayText(), !this.hasMetaSection())

        if (this.course.lessonNo !== undefined && this.course.lessonNo.length > 0) {
          this.buildTelemetryRow(
            '课程序号',
            this.course.lessonNo,
            !(this.course.studentCount !== undefined && this.course.studentCount > 0)
          )
        } else if (this.course.courseCode !== undefined && this.course.courseCode.length > 0) {
          this.buildTelemetryRow(
            '课程代码',
            this.course.courseCode,
            !(this.course.studentCount !== undefined && this.course.studentCount > 0)
          )
        }

        if (this.course.studentCount !== undefined && this.course.studentCount > 0) {
          this.buildTelemetryRow('教学班人数', `${this.course.studentCount} 人`, true)
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 4 })
      .attributeModifier(
        new LiquidGlassModifier(this.liquidGlassEnabled, LiquidGlassVariant.SHEET, 20)
      )

      // 课程备注（支持原地编辑与保存，与教务同步隔离）
      if (!this.isPartnerMode) {
        Column({ space: 8 }) {
          Row() {
            Text('课程备注')
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.drift_text_secondary'))
            Blank()
            Text(this.isEditingNote ? '保存' : (this.noteDraft.trim().length > 0 ? '编辑' : '+ 添加备注'))
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.drift_accent'))
              .onClick(() => {
                if (this.isEditingNote) {
                  this.onSaveNote(this.course, this.noteDraft.trim());
                  this.isEditingNote = false;
                } else {
                  this.isEditingNote = true;
                }
              })
          }
          .width('100%')

          if (this.isEditingNote) {
            TextInput({ text: this.noteDraft, placeholder: '输入课程备注（如：带实验报告、教室变动）' })
              .height(40)
              .borderRadius(10)
              .fontSize(13.5)
              .fontColor($r('app.color.drift_text_primary'))
              .placeholderColor($r('app.color.drift_text_tertiary'))
              .backgroundColor($r('app.color.drift_page_bg'))
              .onChange((val: string) => {
                this.noteDraft = val;
              })
          } else if (this.noteDraft.trim().length > 0) {
            Text(this.noteDraft.trim())
              .fontSize(14)
              .lineHeight(20)
              .fontColor($r('app.color.drift_text_primary'))
          } else {
            Text('暂无备注，点击右上角添加（教务刷新时自动保留）')
              .fontSize(12.5)
              .fontColor($r('app.color.drift_text_tertiary'))
          }
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding(14)
        .attributeModifier(
          new LiquidGlassModifier(this.liquidGlassEnabled, LiquidGlassVariant.SHEET, 18)
        )
      }

      // 删除 / 停课三选一确认面板
      if (!this.isPartnerMode && this.showDeleteChoices) {
        Column({ space: 0 }) {
          if (!(this.course.isCustom === true || this.course.id.startsWith('custom_')) || this.course.weeks.length > 1) {
            Column({ space: 2 }) {
              Text(`仅删除第 ${this.currentWeek} 周（本周停课）`)
                .fontSize(14.5)
                .fontWeight(FontWeight.SemiBold)
                .fontColor($r('app.color.drift_warning'))
              Text('仅隐藏本周该节次，其他周次不受影响')
                .fontSize(11.5)
                .fontColor($r('app.color.drift_text_secondary'))
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .padding({ top: 11, bottom: 11, left: 14, right: 14 })
            .onClick(() => {
              this.onSkipCourse(this.course, this.currentWeek, 'singleWeek');
              this.onClose();
            })

            Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))

            Column({ space: 2 }) {
              Text(`从第 ${this.currentWeek} 周起不再显示`)
                .fontSize(14.5)
                .fontWeight(FontWeight.SemiBold)
                .fontColor('#FFFF5E3A')
              Text(`隐藏第 ${this.currentWeek} 周及后续所有周次，保留前面历史`)
                .fontSize(11.5)
                .fontColor($r('app.color.drift_text_secondary'))
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .padding({ top: 11, bottom: 11, left: 14, right: 14 })
            .onClick(() => {
              this.onSkipCourse(this.course, this.currentWeek, 'fromWeek');
              this.onClose();
            })

            Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
          }

          Column({ space: 2 }) {
            Text(
              (this.course.isCustom === true || this.course.id.startsWith('custom_'))
                ? '删除整条自建日程'
                : '彻底隐藏整门课（全部周次）'
            )
              .fontSize(14.5)
              .fontWeight(FontWeight.SemiBold)
              .fontColor($r('app.color.drift_danger'))
            Text(
              (this.course.isCustom === true || this.course.id.startsWith('custom_'))
                ? '移除该自定义日程的全部安排'
                : '整个学期不再显示，教务同步不会恢复，可在设置中还原'
            )
              .fontSize(11.5)
              .fontColor($r('app.color.drift_text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding({ top: 11, bottom: 11, left: 14, right: 14 })
          .onClick(() => {
            if (this.course.isCustom === true || this.course.id.startsWith('custom_')) {
              this.onDeleteCustomCourse(this.course.id);
            } else {
              this.onSkipCourse(this.course, this.currentWeek, 'allWeeks');
            }
            this.onClose();
          })
        }
        .width('100%')
        .borderRadius(16)
        .backgroundColor($r('app.color.drift_card_bg'))
        .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
      }

      // 底部操作按钮：删除/停课 + 完成
      Row({ space: 10 }) {
        if (!this.isPartnerMode) {
          Button(
            this.showDeleteChoices
              ? '取消删除'
              : ((this.course.isCustom === true || this.course.id.startsWith('custom_')) ? '删除日程' : '删除 / 停课'),
            { type: ButtonType.Capsule }
          )
            .layoutWeight(1)
            .height(44)
            .fontSize(14.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.showDeleteChoices ? $r('app.color.drift_text_secondary') : $r('app.color.drift_danger'))
            .backgroundColor($r('app.color.drift_card_bg'))
            .onClick(() => {
              if ((this.course.isCustom === true || this.course.id.startsWith('custom_')) && this.course.weeks.length <= 1) {
                this.onDeleteCustomCourse(this.course.id);
                this.onClose();
              } else {
                this.showDeleteChoices = !this.showDeleteChoices;
              }
            })
        }

        Button('完成', { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.drift_text_primary'))
          .attributeModifier(
            new LiquidGlassModifier(this.liquidGlassEnabled, LiquidGlassVariant.CAPSULE, 999)
          )
          .onClick(() => {
            if (this.isEditingNote) {
              this.onSaveNote(this.course, this.noteDraft.trim());
              this.isEditingNote = false;
            }
            this.onClose();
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
