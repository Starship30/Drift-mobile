import { curves } from '@kit.ArkUI';
import {
  applyOverridesAndNotesForWeek,
  CourseItem,
  CourseNoteEntry,
  createDefaultAppConfig,
  createEmptyPartnerScheduleData,
  createEmptyScheduleData,
  DEFAULT_SECTION_TIMES,
  DriftAppConfig,
  getCourseTimeRange,
  getCurrentWeekNumber,
  getWeekDayHeaders,
  resolveCourseThemeColor,
  ScheduleData,
  ScheduleOverride,
  SectionTime,
  WeekDayHeader
} from '../model/ScheduleModels';
import { CourseDetailSheet } from '../components/CourseDetailSheet';
import { LiquidGlassModifier, LiquidGlassVariant } from '../components/LiquidGlassModifier';

const TIME_AXIS_WIDTH = 34;
const SHORT_DAY_CHARS: string[] = ['一', '二', '三', '四', '五', '六', '日'];

function applyHexAlpha(hex: string, alphaHex: string): string {
  const clean: string = hex.startsWith('#') ? hex.substring(1) : hex;
  if (clean.length === 6) {
    return `#${alphaHex}${clean}`;
  }
  return `#${alphaHex}007AFF`;
}

@Component
export struct ScheduleView {
  @Prop mySchedule: ScheduleData = createEmptyScheduleData();
  @Prop partnerSchedule: ScheduleData = createEmptyPartnerScheduleData();
  @Prop appConfig: DriftAppConfig = createDefaultAppConfig();
  @Prop overrides: ScheduleOverride[] = [];
  @Prop courseNotes: CourseNoteEntry[] = [];
  @Prop customSectionTimes: SectionTime[] = DEFAULT_SECTION_TIMES;
  @Prop topSafeHeight: number = 0;
  @Prop bottomInsetHeight: number = 104;
  @Prop syncBannerText: string = '';

  @State currentWeek: number = 1;
  @State actualWeek: number = 1;
  @State selectedDayOfWeek: number = 4; // 1..7
  @State isGridMode: boolean = false;
  @State isPartnerMode: boolean = false;
  @State selectedCourse: CourseItem | null = null;
  @State showCourseSheet: boolean = false;

  // 日选框拖动状态
  @State dayStripWidth: number = 336;
  @State isDraggingDay: boolean = false;
  @State dayDragStartX: number = 0;
  @State dayDragCurrentX: number = 0;

  // 周网格单屏自适应行高（无需滑动即可看完 12 节）
  @State gridRowHeight: number = 42;

  onRefreshRequest: () => void = () => {};
  onOpenAddCustomCourse: (currentWeek: number) => void = () => {};
  onSaveCourseNote: (course: CourseItem, noteText: string) => void = () => {};
  onSkipCourse: (course: CourseItem, weekNum: number, scope: string) => void = () => {};
  onDeleteCustomCourse: (courseId: string) => void = () => {};

  aboutToAppear(): void {
    const active: ScheduleData = this.getActiveSchedule();
    this.actualWeek = getCurrentWeekNumber(active.semester);
    this.currentWeek = this.actualWeek;

    const jsDay: number = new Date().getDay();
    const todayWeekday: number = jsDay === 0 ? 7 : jsDay;
    this.selectedDayOfWeek = todayWeekday;
  }

  private getActiveSchedule(): ScheduleData {
    return this.isPartnerMode ? this.partnerSchedule : this.mySchedule;
  }

  private getAllDayHeaders(): WeekDayHeader[] {
    const active: ScheduleData = this.getActiveSchedule();
    return getWeekDayHeaders(active.semester.startDate, this.currentWeek);
  }

  private getVisibleGridHeaders(): WeekDayHeader[] {
    const allHeaders: WeekDayHeader[] = this.getAllDayHeaders();
    const count: number = this.appConfig.showWeekend ? 7 : 5;
    return allHeaders.slice(0, count);
  }

  private getDayCellWidth(): number {
    return this.dayStripWidth > 0 ? this.dayStripWidth / 7 : 48;
  }

  private getDayLensOffsetX(): number {
    if (this.isDraggingDay) {
      return this.dayDragCurrentX;
    }
    return (this.selectedDayOfWeek - 1) * this.getDayCellWidth();
  }

  private getDaySpringAnim(): AnimateParam {
    if (this.isDraggingDay) {
      const immediate: AnimateParam = { duration: 0 };
      return immediate;
    }
    const springParam: AnimateParam = {
      curve: curves.springMotion(0.32, 0.82)
    };
    return springParam;
  }

  private getSelectedDateSubtitle(): string {
    const headers: WeekDayHeader[] = this.getAllDayHeaders();
    const idx: number = this.selectedDayOfWeek - 1;
    let dateText: string = '';
    if (idx >= 0 && idx < headers.length) {
      const parts: string[] = headers[idx].dateLabel.split('/');
      if (parts.length === 2) {
        dateText = `${parts[0]}月${parts[1]}日`;
      }
    }
    const rawSemCode: string = this.getActiveSchedule().semester.semesterCode ?? '';
    const semTag: string = this.isPartnerMode
      ? `${this.appConfig.partnerName.length > 0 ? this.appConfig.partnerName : '星'}的课表`
      : (rawSemCode.length > 0 ? rawSemCode : '2026-2027-1');
    return `${dateText} · ${semTag}`;
  }

  private getDayNumberText(header: WeekDayHeader): string {
    const parts: string[] = header.dateLabel.split('/');
    return parts.length === 2 ? parts[1] : header.dateLabel;
  }

  private getCurrentMonthLabel(): string {
    const headers: WeekDayHeader[] = this.getVisibleGridHeaders();
    if (headers.length === 0) {
      return '';
    }
    const parts: string[] = headers[0].dateLabel.split('/');
    return parts.length > 0 ? `${parts[0]}月` : '';
  }

  private getEffectiveSectionTimes(): SectionTime[] {
    if (this.customSectionTimes.length > 0) {
      return this.customSectionTimes;
    }
    return this.getActiveSchedule().semester.sectionTimes;
  }

  private getCoursesForDayInWeek(dayOfWeek: number, weekNum: number): CourseItem[] {
    const active: ScheduleData = this.getActiveSchedule();
    const weekCourses: CourseItem[] = this.isPartnerMode
      ? active.courses.filter((item: CourseItem) => item.weeks.includes(weekNum))
      : applyOverridesAndNotesForWeek(active.courses, this.overrides, this.courseNotes, weekNum);
    const result: CourseItem[] = [];
    for (let i = 0; i < weekCourses.length; i++) {
      const item: CourseItem = weekCourses[i];
      if (item.dayOfWeek === dayOfWeek) {
        result.push(item);
      }
    }
    result.sort((a: CourseItem, b: CourseItem) => a.startSection - b.startSection);
    return result;
  }

  private getCoursesForDay(dayOfWeek: number): CourseItem[] {
    return this.getCoursesForDayInWeek(dayOfWeek, this.currentWeek);
  }

  private getTomorrowTargetWeek(): number {
    if (this.selectedDayOfWeek === 7) {
      const maxWeek: number = this.getActiveSchedule().semester.totalWeeks;
      return this.currentWeek < maxWeek ? this.currentWeek + 1 : this.currentWeek;
    }
    return this.currentWeek;
  }

  private getTomorrowDayOfWeek(): number {
    return this.selectedDayOfWeek === 7 ? 1 : this.selectedDayOfWeek + 1;
  }

  private getTomorrowCourses(): CourseItem[] {
    return this.getCoursesForDayInWeek(this.getTomorrowDayOfWeek(), this.getTomorrowTargetWeek());
  }

  private getTomorrowHeaderLabel(): string {
    const nextDay: number = this.getTomorrowDayOfWeek();
    const nextWeek: number = this.getTomorrowTargetWeek();
    const headers: WeekDayHeader[] = getWeekDayHeaders(this.getActiveSchedule().semester.startDate, nextWeek);
    let dateText: string = '';
    if (nextDay - 1 >= 0 && nextDay - 1 < headers.length) {
      const parts: string[] = headers[nextDay - 1].dateLabel.split('/');
      if (parts.length === 2) {
        dateText = `${parts[0]}月${parts[1]}日`;
      }
    }
    return `明日课程 · 周${SHORT_DAY_CHARS[nextDay - 1]} (${dateText})`;
  }

  private hasPartnerConflict(course: CourseItem, weekNum: number): boolean {
    const other: ScheduleData = this.isPartnerMode ? this.mySchedule : this.partnerSchedule;
    for (let i = 0; i < other.courses.length; i++) {
      const item: CourseItem = other.courses[i];
      if (item.dayOfWeek === course.dayOfWeek && item.weeks.includes(weekNum)) {
        const overlaps: boolean =
          item.startSection <= course.endSection && item.endSection >= course.startSection;
        if (overlaps) {
          return true;
        }
      }
    }
    return false;
  }

  private switchWeek(delta: number): void {
    const total: number = this.getActiveSchedule().semester.totalWeeks;
    const nextWeek: number = this.currentWeek + delta;
    if (nextWeek >= 1 && nextWeek <= total) {
      this.currentWeek = nextWeek;
    }
  }

  @Builder
  private buildCourseDetailSheet() {
    if (this.selectedCourse !== null) {
      CourseDetailSheet({
        course: this.selectedCourse,
        sectionTimes: this.getEffectiveSectionTimes(),
        sectionTimeRanges: this.getActiveSchedule().semester.sectionTimeRanges ?? [],
        currentWeek: this.currentWeek,
        isPartnerMode: this.isPartnerMode,
        liquidGlassEnabled: this.appConfig.liquidGlassEnabled,
        bottomSafeHeight: 24,
        onSaveNote: (course: CourseItem, noteText: string) => {
          this.onSaveCourseNote(course, noteText);
        },
        onSkipCourse: (course: CourseItem, weekNum: number, scope: string) => {
          this.onSkipCourse(course, weekNum, scope);
        },
        onDeleteCustomCourse: (courseId: string) => {
          this.onDeleteCustomCourse(courseId);
        },
        onClose: () => {
          this.showCourseSheet = false;
        }
      })
    }
  }

  @Builder
  private buildNavHeader() {
    Row() {
      // 左侧：日列表 / 周网格切换 + 添加自定义日程
      Row({ space: 6 }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph(this.isGridMode ? $r('sys.symbol.list_bullet') : $r('sys.symbol.square_grid_2x2'))
            .fontSize(17)
            .fontColor([$r('app.color.drift_accent')])
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        }
        .width(34)
        .height(34)
        .attributeModifier(
          new LiquidGlassModifier(this.appConfig.liquidGlassEnabled, LiquidGlassVariant.BUTTON, 17)
        )
        .onClick(() => {
          this.isGridMode = !this.isGridMode;
        })

        if (!this.isPartnerMode) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(16)
              .fontColor([$r('app.color.drift_accent')])
              .renderingStrategy(SymbolRenderingStrategy.SINGLE)
          }
          .width(34)
          .height(34)
          .attributeModifier(
            new LiquidGlassModifier(this.appConfig.liquidGlassEnabled, LiquidGlassVariant.BUTTON, 17)
          )
          .onClick(() => {
            this.onOpenAddCustomCourse(this.currentWeek);
          })
        }
      }

      Blank()

      Text(this.isPartnerMode ? `${this.appConfig.partnerName}的课表` : '课表')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.drift_text_primary'))

      Blank()

      // 右侧：刷新 + 搭子/我的 头像切换
      Row({ space: 6 }) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(16)
            .fontColor([$r('app.color.drift_accent')])
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        }
        .width(34)
        .height(34)
        .attributeModifier(
          new LiquidGlassModifier(this.appConfig.liquidGlassEnabled, LiquidGlassVariant.BUTTON, 17)
        )
        .onClick(() => {
          this.onRefreshRequest();
        })

        Button(
          this.isPartnerMode ? '我' : (this.appConfig.partnerName.length > 0 ? this.appConfig.partnerName.substring(0, 1) : '星'),
          { type: ButtonType.Circle }
        )
          .width(34)
          .height(34)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor(this.isPartnerMode ? $r('app.color.drift_accent') : '#30B0C7')
          .onClick(() => {
            this.isPartnerMode = !this.isPartnerMode;
          })
      }
    }
    .width('100%')
    .padding({
      left: 14,
      right: 14,
      top: this.topSafeHeight + 6,
      bottom: 4
    })
  }

  private getWeekNumberList(): number[] {
    const total: number = Math.max(1, this.getActiveSchedule().semester.totalWeeks);
    const list: number[] = [];
    for (let w = 1; w <= total; w++) {
      list.push(w);
    }
    return list;
  }

  private getThemedColor(course: CourseItem): string {
    return resolveCourseThemeColor(course.colorHex, this.appConfig.courseColorTheme, course.name);
  }

  @Builder
  private buildWeekPickerMenu() {
    Menu() {
      ForEach(this.getWeekNumberList(), (weekNum: number) => {
        MenuItem({
          content: weekNum === this.actualWeek ? `第 ${weekNum} 周（本周）` : `第 ${weekNum} 周`,
          labelInfo: weekNum === this.currentWeek ? '✓' : ''
        })
          .onClick(() => {
            this.currentWeek = weekNum;
          })
      }, (weekNum: number) => `week-jump-${weekNum}`)
    }
  }

  @Builder
  private buildWeekAndDayStrip() {
    Column({ space: 6 }) {
      // 第 X 周 + 本周 + 前后切换
      Row() {
        Column({ space: 2 }) {
          Row({ space: 7 }) {
            Row({ space: 4 }) {
              Text(`第 ${this.currentWeek} 周`)
                .fontSize(21)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.drift_text_primary'))
              Text('⌄')
                .fontSize(15)
                .fontColor($r('app.color.drift_text_tertiary'))
                .margin({ bottom: 2 })
            }
            .alignItems(VerticalAlign.Center)
            .bindMenu(this.buildWeekPickerMenu())

            if (this.currentWeek === this.actualWeek) {
              Text('本周')
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.drift_accent'))
                .padding({ left: 8, right: 8, top: 2.5, bottom: 2.5 })
                .borderRadius(10)
                .backgroundColor($r('app.color.drift_accent_soft'))
            } else {
              Text('回本周')
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.drift_text_secondary'))
                .padding({ left: 8, right: 8, top: 2.5, bottom: 2.5 })
                .borderRadius(10)
                .backgroundColor($r('app.color.drift_card_bg'))
                .onClick(() => {
                  this.currentWeek = this.actualWeek;
                })
            }
          }
          .alignItems(VerticalAlign.Center)

          Text(this.getSelectedDateSubtitle())
            .fontSize(11.5)
            .fontColor($r('app.color.drift_text_secondary'))
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Row({ space: 6 }) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(14)
              .fontColor([this.currentWeek > 1 ? $r('app.color.drift_accent') : $r('app.color.drift_text_tertiary')])
              .renderingStrategy(SymbolRenderingStrategy.SINGLE)
          }
          .width(30)
          .height(30)
          .attributeModifier(
            new LiquidGlassModifier(this.appConfig.liquidGlassEnabled, LiquidGlassVariant.BUTTON, 15)
          )
          .enabled(this.currentWeek > 1)
          .onClick(() => {
            this.switchWeek(-1);
          })

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(14)
              .fontColor([
                this.currentWeek < this.getActiveSchedule().semester.totalWeeks
                  ? $r('app.color.drift_accent')
                  : $r('app.color.drift_text_tertiary')
              ])
              .renderingStrategy(SymbolRenderingStrategy.SINGLE)
          }
          .width(30)
          .height(30)
          .attributeModifier(
            new LiquidGlassModifier(this.appConfig.liquidGlassEnabled, LiquidGlassVariant.BUTTON, 15)
          )
          .enabled(this.currentWeek < this.getActiveSchedule().semester.totalWeeks)
          .onClick(() => {
            this.switchWeek(1);
          })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 14 })

      // 日列表模式：可拖动滑动选框的 7 天横向选择条
      if (!this.isGridMode) {
        Row() {
          Stack({ alignContent: Alignment.Start }) {
            // 可滑动/拖动的柔蓝选框指示器（弹簧物理曲线 weekday-lens）
            Column()
              .width(this.getDayCellWidth())
              .height(46)
              .borderRadius(13)
              .backgroundColor($r('app.color.drift_accent_soft'))
              .border({ width: 0.6, color: '#33007AFF' })
              .translate({ x: this.getDayLensOffsetX() })
              .animation(this.getDaySpringAnim())

            Row({ space: 0 }) {
              ForEach(this.getAllDayHeaders(), (header: WeekDayHeader) => {
                Column({ space: 2 }) {
                  Text(SHORT_DAY_CHARS[header.dayOfWeek - 1])
                    .fontSize(10.5)
                    .fontWeight(this.selectedDayOfWeek === header.dayOfWeek ? FontWeight.Bold : FontWeight.Medium)
                    .fontColor(
                      this.selectedDayOfWeek === header.dayOfWeek
                        ? $r('app.color.drift_accent')
                        : $r('app.color.drift_text_secondary')
                    )

                  Text(this.getDayNumberText(header))
                    .fontSize(14.5)
                    .fontWeight(
                      this.selectedDayOfWeek === header.dayOfWeek || header.isToday
                        ? FontWeight.Bold
                        : FontWeight.Medium
                    )
                    .fontColor(
                      this.selectedDayOfWeek === header.dayOfWeek
                        ? $r('app.color.drift_accent')
                        : (this.getCoursesForDay(header.dayOfWeek).length > 0
                          ? $r('app.color.drift_text_primary')
                          : $r('app.color.drift_text_tertiary'))
                    )
                }
                .justifyContent(FlexAlign.Center)
                .layoutWeight(1)
                .height(50)
                .onClick(() => {
                  this.selectedDayOfWeek = header.dayOfWeek;
                })
              }, (header: WeekDayHeader) => `day-pill-${this.currentWeek}-${header.dayOfWeek}`)
            }
            .width('100%')
          }
          .width('100%')
          .height(50)
          .onAreaChange((_oldVal: Area, newVal: Area) => {
            const w: number = Number(newVal.width);
            if (!Number.isNaN(w) && w > 0) {
              this.dayStripWidth = w;
            }
          })
          .gesture(
            PanGesture({ direction: PanDirection.Horizontal, distance: 3 })
              .onActionStart(() => {
                const cellW: number = this.getDayCellWidth();
                this.dayDragStartX = (this.selectedDayOfWeek - 1) * cellW;
                this.dayDragCurrentX = this.dayDragStartX;
                this.isDraggingDay = true;
              })
              .onActionUpdate((event: GestureEvent) => {
                const cellW: number = this.getDayCellWidth();
                const maxOffset: number = cellW * 6;
                let nextX: number = this.dayDragStartX + event.offsetX;
                if (nextX < 0) {
                  nextX = 0;
                }
                if (nextX > maxOffset) {
                  nextX = maxOffset;
                }
                this.dayDragCurrentX = nextX;
                const targetIdx: number = Math.round(nextX / cellW);
                const clampedDay: number = Math.max(1, Math.min(7, targetIdx + 1));
                if (clampedDay !== this.selectedDayOfWeek) {
                  this.selectedDayOfWeek = clampedDay;
                }
              })
              .onActionEnd(() => {
                this.isDraggingDay = false;
              })
              .onActionCancel(() => {
                this.isDraggingDay = false;
              })
          )
        }
        .width('100%')
        .padding({ left: 10, right: 10, bottom: 4 })
      } else {
        // 周网格模式：紧凑星期表头
        Row() {
          Text(this.getCurrentMonthLabel())
            .width(TIME_AXIS_WIDTH)
            .fontSize(10.5)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.drift_text_secondary'))
            .textAlign(TextAlign.Center)

          ForEach(this.getVisibleGridHeaders(), (header: WeekDayHeader) => {
            Column({ space: 1 }) {
              Text(header.shortLabel)
                .fontSize(11)
                .fontWeight(header.isToday ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(header.isToday ? $r('app.color.drift_accent') : $r('app.color.drift_text_primary'))
              Text(header.dateLabel)
                .fontSize(9.5)
                .fontColor(header.isToday ? $r('app.color.drift_accent') : $r('app.color.drift_text_tertiary'))
            }
            .layoutWeight(1)
            .padding({ top: 4, bottom: 4 })
            .borderRadius(8)
            .backgroundColor(header.isToday ? $r('app.color.drift_accent_soft') : Color.Transparent)
          }, (header: WeekDayHeader) => `grid-hdr-${this.currentWeek}-${header.dayOfWeek}-${this.appConfig.showWeekend}`)
        }
        .width('100%')
        .padding({ left: 4, right: 6, top: 2, bottom: 4 })
        .border({ width: { bottom: 0.5 }, color: $r('app.color.drift_grid_line') })
      }
    }
    .width('100%')
  }

  @Builder
  private buildDayListCard(course: CourseItem, weekNum: number, isTomorrowPreview: boolean) {
    Row({ space: 11 }) {
      // 左侧竖向主题色条
      Column()
        .width(3.5)
        .height(course.note !== undefined && course.note.length > 0 ? 50 : 38)
        .borderRadius(2)
        .backgroundColor(this.getThemedColor(course))

      // 中间课程详情
      Column({ space: 4 }) {
        Text(course.name)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.drift_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(`${getCourseTimeRange(course, this.getEffectiveSectionTimes(), this.getActiveSchedule().semester.sectionTimeRanges)}  ${course.location}  ${course.teacher}`)
          .fontSize(12)
          .fontColor($r('app.color.drift_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (course.note !== undefined && course.note.trim().length > 0) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.square_and_pencil'))
              .fontSize(11)
              .fontColor([$r('app.color.drift_text_tertiary')])
              .renderingStrategy(SymbolRenderingStrategy.SINGLE)
            Text(course.note)
              .fontSize(11)
              .fontColor($r('app.color.drift_text_tertiary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .alignItems(VerticalAlign.Center)
          .width('100%')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // 右侧节次标签与搭子同节状态
      Column({ space: 5 }) {
        Text(`${course.startSection}–${course.endSection}节`)
          .fontSize(10.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(course.colorHex)
          .padding({ left: 8, right: 8, top: 2.5, bottom: 2.5 })
          .borderRadius(9)
          .backgroundColor(applyHexAlpha(course.colorHex, '20'))

        if (!isTomorrowPreview) {
          Text(
            this.hasPartnerConflict(course, weekNum)
              ? `${this.appConfig.partnerName} · 同节有课`
              : `${this.appConfig.partnerName} · 空闲`
          )
            .fontSize(9.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.hasPartnerConflict(course, weekNum) ? '#30B0C7' : $r('app.color.drift_text_tertiary'))
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(8)
            .backgroundColor(this.hasPartnerConflict(course, weekNum) ? '#2230B0C7' : $r('app.color.drift_card_bg'))
        } else {
          Text('明日预告')
            .fontSize(9.5)
            .fontColor($r('app.color.drift_text_tertiary'))
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(8)
            .backgroundColor($r('app.color.drift_card_bg'))
        }
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding({ left: 13, right: 13, top: 13, bottom: 13 })
    .borderRadius(16)
    .backgroundColor($r('app.color.drift_surface_elevated'))
    .border({ width: 0.6, color: $r('app.color.drift_glass_border') })
    .opacity(isTomorrowPreview ? 0.88 : 1.0)
    .onClick(() => {
      this.selectedCourse = course;
      this.showCourseSheet = true;
    })
  }

  @Builder
  private buildDayListContent() {
    Scroll() {
      Column({ space: 10 }) {
        if (this.getCoursesForDay(this.selectedDayOfWeek).length === 0) {
          Column({ space: 4 }) {
            Text('当天无课程安排')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.drift_text_primary'))
            Text('下方已为你自动预告明日课程')
              .fontSize(12)
              .fontColor($r('app.color.drift_text_tertiary'))
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding(16)
          .borderRadius(16)
          .backgroundColor($r('app.color.drift_surface_elevated'))
          .border({ width: 0.6, color: $r('app.color.drift_glass_border') })
        } else {
          ForEach(this.getCoursesForDay(this.selectedDayOfWeek), (course: CourseItem) => {
            this.buildDayListCard(course, this.currentWeek, false)
          }, (course: CourseItem) => `day-${this.isPartnerMode ? 'p' : 'm'}-${this.currentWeek}-${this.selectedDayOfWeek}-${course.id}`)
        }

        // 当天课程少于 3 节（下方留空较多）时，自动补全明日课程预告
        if (this.getCoursesForDay(this.selectedDayOfWeek).length < 3 && this.getTomorrowCourses().length > 0) {
          Row({ space: 8 }) {
            Text(this.getTomorrowHeaderLabel())
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.drift_text_secondary'))

            Divider()
              .layoutWeight(1)
              .strokeWidth(0.5)
              .color($r('app.color.drift_grid_line'))
          }
          .width('100%')
          .padding({ left: 4, right: 4, top: 8, bottom: 2 })

          ForEach(this.getTomorrowCourses(), (course: CourseItem) => {
            this.buildDayListCard(course, this.getTomorrowTargetWeek(), true)
          }, (course: CourseItem) => `tmr-${this.isPartnerMode ? 'p' : 'm'}-${this.currentWeek}-${this.selectedDayOfWeek}-${course.id}`)
        }
      }
      .alignItems(HorizontalAlign.Start)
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

  private getGridTitleMaxLines(course: CourseItem): number {
    const span: number = Math.max(1, course.endSection - course.startSection + 1);
    const cardHeight: number = span * this.gridRowHeight - 9;
    const estRoomLines: number = course.location.length > 0
      ? Math.max(1, Math.ceil((course.location.length + 1) / 5))
      : 0;
    const roomReserve: number = estRoomLines > 0 ? (estRoomLines * 10.5 + 2) : 2;
    return Math.max(1, Math.floor((cardHeight - roomReserve) / 11.5));
  }

  @Builder
  private buildGridCourseCard(course: CourseItem) {
    Column({ space: 1.5 }) {
      Text(course.name)
        .fontSize(9.5)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.drift_text_primary'))
        .lineHeight(11.5)
        .maxLines(this.getGridTitleMaxLines(course))
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      if (course.location.length > 0) {
        Text(`@${course.location}`)
          .fontSize(8.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.getThemedColor(course))
          .lineHeight(10.5)
          .width('100%')
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .height((course.endSection - course.startSection + 1) * this.gridRowHeight - 3)
    .margin({ top: (course.startSection - 1) * this.gridRowHeight + 1.5 })
    .padding({ left: 3.5, right: 3.5, top: 3.5, bottom: 2.5 })
    .borderRadius(7)
    .backgroundBlurStyle(this.appConfig.liquidGlassEnabled ? BlurStyle.Thin : BlurStyle.NONE)
    .backgroundColor(applyHexAlpha(this.getThemedColor(course), '22'))
    .border({
      width: 0.7,
      color: applyHexAlpha(this.getThemedColor(course), '50')
    })
    .onClick(() => {
      this.selectedCourse = course;
      this.showCourseSheet = true;
    })
  }

  // 单屏自适应周网格（无需上下滑动即可一眼看完 1–12 节）
  @Builder
  private buildWeekGridContent() {
    Row({ space: 0 }) {
      // 左侧 1–12 节次轴
      Column() {
        ForEach(this.getActiveSchedule().semester.sectionTimes, (sec: SectionTime) => {
          Column({ space: 0.5 }) {
            Text(`${sec.section}`)
              .fontSize(10.5)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.drift_text_primary'))
            Text(sec.startTime)
              .fontSize(8)
              .fontColor($r('app.color.drift_text_tertiary'))
          }
          .justifyContent(FlexAlign.Center)
          .width(TIME_AXIS_WIDTH)
          .height(this.gridRowHeight)
        }, (sec: SectionTime) => `sec-${sec.section}`)
      }
      .width(TIME_AXIS_WIDTH)

      // 右侧单屏网格与课程块
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {
          ForEach(this.getActiveSchedule().semester.sectionTimes, (sec: SectionTime) => {
            Column() {
              Blank()
              Divider()
                .strokeWidth(0.5)
                .color($r('app.color.drift_grid_line'))
            }
            .width('100%')
            .height(this.gridRowHeight)
          }, (sec: SectionTime) => `grid-${sec.section}`)
        }
        .width('100%')

        Row({ space: 0 }) {
          ForEach(this.getVisibleGridHeaders(), (header: WeekDayHeader) => {
            Stack({ alignContent: Alignment.TopStart }) {
              ForEach(this.getCoursesForDay(header.dayOfWeek), (course: CourseItem) => {
                this.buildGridCourseCard(course)
              }, (course: CourseItem) => `g-${this.isPartnerMode ? 'p' : 'm'}-${this.currentWeek}-${course.id}`)
            }
            .layoutWeight(1)
            .height(this.getActiveSchedule().semester.sectionTimes.length * this.gridRowHeight)
            .padding({ left: 1.5, right: 1.5 })
          }, (header: WeekDayHeader) => `col-${this.currentWeek}-${header.dayOfWeek}-${this.appConfig.showWeekend}`)
        }
        .width('100%')
      }
      .layoutWeight(1)
    }
    .alignItems(VerticalAlign.Top)
    .layoutWeight(1)
    .width('100%')
    .padding({
      left: 4,
      right: 6,
      top: 2,
      bottom: this.bottomInsetHeight - 10
    })
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const totalH: number = Number(newVal.height);
      const count: number = this.getActiveSchedule().semester.sectionTimes.length;
      if (!Number.isNaN(totalH) && totalH > 120 && count > 0) {
        const usableH: number = totalH - (this.bottomInsetHeight - 8);
        const computed: number = Math.floor(usableH / count);
        if (computed >= 26 && Math.abs(computed - this.gridRowHeight) >= 1) {
          this.gridRowHeight = computed;
        }
      }
    })
  }

  build() {
    Column() {
      this.buildNavHeader()
      this.buildWeekAndDayStrip()

      if (this.syncBannerText.length > 0) {
        Text(this.syncBannerText)
          .fontSize(11.5)
          .fontColor($r('app.color.drift_accent'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ left: 14, right: 14, top: 4, bottom: 6 })
          .backgroundColor($r('app.color.drift_accent_soft'))
      }

      if (this.isGridMode) {
        this.buildWeekGridContent()
      } else {
        this.buildDayListContent()
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.showCourseSheet, this.buildCourseDetailSheet(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      backgroundColor: Color.Transparent,
      blurStyle: BlurStyle.Regular,
      onDisappear: () => {
        this.showCourseSheet = false;
      }
    })
  }
}
