import {
  calculateGpaSummary,
  createMockExams,
  createMockGrades,
  ExamItem,
  getExamDaysRemaining,
  GpaSummary,
  GradeItem,
  hasValidExamDate
} from '../model/ScheduleModels';
import { LiquidGlassModifier, LiquidGlassVariant } from '../components/LiquidGlassModifier';

@Component
export struct ExamsView {
  @Prop exams: ExamItem[] = createMockExams();
  @Prop grades: GradeItem[] = createMockGrades();
  @Prop topSafeHeight: number = 0;
  @Prop bottomInsetHeight: number = 104;
  @Prop liquidGlassEnabled: boolean = true;
  @Prop isSyncing: boolean = false;
  @Prop syncTip: string = '';
  @Prop isMockData: boolean = true;

  @State activeSubTab: number = 0; // 0 = 考试倒计时, 1 = 成绩与 GPA
  @State selectedTerm: string = ''; // '' = 全部学期
  @State showEndedExams: boolean = false;
  @State localTip: string = '';

  onRefreshRequest: () => void = () => {};
  onOpenAddExam: () => void = () => {};
  onDeleteExam: (examId: string) => void = () => {};

  private getDisplayTip(): string {
    return this.syncTip.length > 0 ? this.syncTip : this.localTip;
  }

  private getAvailableTerms(): string[] {
    const terms: string[] = [];
    for (let i = 0; i < this.grades.length; i++) {
      const term: string = this.grades[i].term.trim();
      if (term.length > 0 && !terms.includes(term)) {
        terms.push(term);
      }
    }
    terms.sort((a: string, b: string) => (a > b ? -1 : (a < b ? 1 : 0)));
    return terms;
  }

  private getEffectiveSelectedTerm(): string {
    if (this.selectedTerm.length === 0) {
      return '';
    }
    const terms: string[] = this.getAvailableTerms();
    return terms.includes(this.selectedTerm) ? this.selectedTerm : '';
  }

  private getFilteredGrades(): GradeItem[] {
    const activeTerm: string = this.getEffectiveSelectedTerm();
    if (activeTerm.length === 0) {
      return this.grades;
    }
    const filtered: GradeItem[] = [];
    for (let i = 0; i < this.grades.length; i++) {
      if (this.grades[i].term.trim() === activeTerm) {
        filtered.push(this.grades[i]);
      }
    }
    return filtered;
  }

  private isExamEnded(item: ExamItem): boolean {
    if (item.finished === true) {
      return true;
    }
    if (!hasValidExamDate(item.date)) {
      return false;
    }
    return getExamDaysRemaining(item.date) < 0;
  }

  private getUpcomingExams(): ExamItem[] {
    const list: ExamItem[] = [];
    for (let i = 0; i < this.exams.length; i++) {
      const item: ExamItem = this.exams[i];
      if (!this.isExamEnded(item)) {
        list.push(item);
      }
    }
    list.sort((a: ExamItem, b: ExamItem) => getExamDaysRemaining(a.date) - getExamDaysRemaining(b.date));
    return list;
  }

  private getEndedExams(): ExamItem[] {
    const list: ExamItem[] = [];
    for (let i = 0; i < this.exams.length; i++) {
      const item: ExamItem = this.exams[i];
      if (this.isExamEnded(item)) {
        list.push(item);
      }
    }
    list.sort((a: ExamItem, b: ExamItem) => getExamDaysRemaining(b.date) - getExamDaysRemaining(a.date));
    return list;
  }

  private formatDisplayTimeRange(rawRange: string): string {
    const trimmed: string = rawRange.trim();
    if (trimmed.length === 0) {
      return '时间待定';
    }
    return trimmed.replace(/\s*[–—-]\s*/g, ' – ');
  }

  private formatLocationLine(exam: ExamItem): string {
    const loc: string = exam.location.trim().length > 0 ? exam.location.trim() : '考场待公布';
    if (exam.seatNumber !== undefined && exam.seatNumber.trim().length > 0) {
      return `${loc} · ${exam.seatNumber.trim()}`;
    }
    return loc;
  }

  @Builder
  private buildNavHeader() {
    Column({ space: 10 }) {
      Row() {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.plus'))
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
          this.localTip = '';
          this.onOpenAddExam();
        })

        Blank()

        Text('学业')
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
        .enabled(!this.isSyncing)
        .onClick(() => {
          this.onRefreshRequest();
        })
      }
      .width('100%')

      // 顶部分段胶囊切换：考试倒计时 | 成绩与 GPA
      Row({ space: 3 }) {
        Button('考试倒计时', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(32)
          .borderRadius(10)
          .fontSize(13)
          .fontWeight(this.activeSubTab === 0 ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.activeSubTab === 0 ? $r('app.color.drift_text_primary') : $r('app.color.drift_text_secondary'))
          .backgroundColor(this.activeSubTab === 0 ? $r('app.color.drift_surface_elevated') : Color.Transparent)
          .onClick(() => {
            this.activeSubTab = 0;
          })

        Button('成绩与 GPA', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(32)
          .borderRadius(10)
          .fontSize(13)
          .fontWeight(this.activeSubTab === 1 ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.activeSubTab === 1 ? $r('app.color.drift_text_primary') : $r('app.color.drift_text_secondary'))
          .backgroundColor(this.activeSubTab === 1 ? $r('app.color.drift_surface_elevated') : Color.Transparent)
          .onClick(() => {
            this.activeSubTab = 1;
          })
      }
      .width('100%')
      .padding(3)
      .borderRadius(12)
      .backgroundColor($r('app.color.drift_card_bg'))
    }
    .width('100%')
    .padding({
      left: 16,
      right: 16,
      top: this.topSafeHeight + 6,
      bottom: 10
    })
  }

  @Builder
  private buildCustomExamMenu(examId: string) {
    Menu() {
      MenuItem({ content: '删除该自定义考试' })
        .contentFontColor($r('app.color.drift_danger'))
        .onClick(() => {
          this.onDeleteExam(examId);
        })
    }
  }

  @Builder
  private buildExamCard(exam: ExamItem, isEnded: boolean) {
    Row({ space: 14 }) {
      Column({ space: 7 }) {
        Row({ space: 8 }) {
          Text(exam.courseName)
            .fontSize(16.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(isEnded ? $r('app.color.drift_text_secondary') : $r('app.color.drift_text_primary'))
            .lineHeight(22)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)

          Text(exam.examType !== undefined && exam.examType.trim().length > 0 ? exam.examType.trim() : '期末考试')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(isEnded ? $r('app.color.drift_text_tertiary') : $r('app.color.drift_accent'))
            .padding({ left: 9, right: 9, top: 3, bottom: 3 })
            .borderRadius(999)
            .backgroundColor(isEnded ? $r('app.color.drift_card_bg') : $r('app.color.drift_accent_soft'))
            .flexShrink(0)

          if (exam.isCustom === true || exam.id.startsWith('custom_')) {
            Text('···')
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.drift_text_tertiary'))
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .bindMenu(this.buildCustomExamMenu(exam.id))
              .flexShrink(0)
          }
        }
        .alignItems(VerticalAlign.Center)
        .width('100%')

        Row({ space: 10 }) {
          if (hasValidExamDate(exam.date)) {
            Text(exam.date.trim())
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.drift_text_secondary'))
          }

          Text(this.formatDisplayTimeRange(exam.timeRange))
            .fontSize(13)
            .fontColor($r('app.color.drift_text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(VerticalAlign.Center)
        .width('100%')

        Text(this.formatLocationLine(exam))
          .fontSize(12.5)
          .fontColor($r('app.color.drift_text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        if (exam.remark !== undefined && exam.remark.trim().length > 0) {
          Text(exam.remark.trim())
            .fontSize(11.5)
            .fontColor($r('app.color.drift_text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // 右侧大字号倒计时天数
      Column({ space: 2 }) {
        if (isEnded) {
          Text('已结束')
            .fontSize(12)
            .fontColor($r('app.color.drift_text_tertiary'))
        } else if (!hasValidExamDate(exam.date)) {
          Text('待定')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.drift_accent'))
        } else if (getExamDaysRemaining(exam.date) === 0) {
          Text('今天')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.drift_accent'))
          Text('开考')
            .fontSize(11)
            .fontColor($r('app.color.drift_text_tertiary'))
        } else {
          Text(`${getExamDaysRemaining(exam.date)}`)
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.drift_accent'))
          Text('天后')
            .fontSize(11.5)
            .fontColor($r('app.color.drift_text_tertiary'))
        }
      }
      .alignItems(HorizontalAlign.Center)
      .width(52)
      .flexShrink(0)
    }
    .alignItems(VerticalAlign.Center)
    .width('100%')
    .padding({ left: 18, right: 18, top: 16, bottom: 16 })
    .borderRadius(20)
    .backgroundColor($r('app.color.drift_surface_elevated'))
    .border({ width: 0.6, color: $r('app.color.drift_glass_border') })
    .opacity(isEnded ? 0.65 : 1.0)
  }

  @Builder
  private buildTermFilterStrip() {
    Scroll() {
      Row({ space: 8 }) {
        Button('全部学期', { type: ButtonType.Capsule })
          .height(32)
          .padding({ left: 14, right: 14 })
          .fontSize(12.5)
          .fontWeight(this.getEffectiveSelectedTerm().length === 0 ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.getEffectiveSelectedTerm().length === 0 ? '#FFFFFF' : $r('app.color.drift_text_secondary'))
          .backgroundColor(
            this.getEffectiveSelectedTerm().length === 0
              ? $r('app.color.drift_accent')
              : $r('app.color.drift_surface_elevated')
          )
          .border({
            width: this.getEffectiveSelectedTerm().length === 0 ? 0 : 0.8,
            color: $r('app.color.drift_glass_border')
          })
          .onClick(() => {
            this.selectedTerm = '';
          })

        ForEach(this.getAvailableTerms(), (term: string) => {
          Button(term, { type: ButtonType.Capsule })
            .height(32)
            .padding({ left: 14, right: 14 })
            .fontSize(12.5)
            .fontWeight(this.getEffectiveSelectedTerm() === term ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.getEffectiveSelectedTerm() === term ? '#FFFFFF' : $r('app.color.drift_text_secondary'))
            .backgroundColor(
              this.getEffectiveSelectedTerm() === term
                ? $r('app.color.drift_accent')
                : $r('app.color.drift_surface_elevated')
            )
            .border({
              width: this.getEffectiveSelectedTerm() === term ? 0 : 0.8,
              color: $r('app.color.drift_glass_border')
            })
            .onClick(() => {
              this.selectedTerm = term;
            })
        }, (term: string) => `term-chip-${term}`)
      }
      .padding({ right: 4 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  private getCurrentGpaSummary(): GpaSummary {
    return calculateGpaSummary(this.getFilteredGrades());
  }

  private getCurrentTermLabel(): string {
    const t: string = this.getEffectiveSelectedTerm();
    return t.length === 0 ? '全部学期' : t;
  }

  @Builder
  private buildGpaOverviewCard() {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 3 }) {
          Text('加权平均绩点 (GPA)')
            .fontSize(12)
            .fontColor($r('app.color.drift_text_secondary'))
          Text(this.getCurrentGpaSummary().weightedGpa.toFixed(2))
            .fontSize(34)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.drift_accent'))
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Text(this.getCurrentTermLabel())
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.drift_text_secondary'))
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(12)
          .backgroundColor($r('app.color.drift_card_bg'))
      }
      .width('100%')

      Divider()
        .strokeWidth(0.5)
        .color($r('app.color.drift_grid_line'))

      Row() {
        Column({ space: 2 }) {
          Text('已修学分')
            .fontSize(11)
            .fontColor($r('app.color.drift_text_tertiary'))
          Text(this.getCurrentGpaSummary().totalCredits.toFixed(1))
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.drift_text_primary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 2 }) {
          Text('课程门数')
            .fontSize(11)
            .fontColor($r('app.color.drift_text_tertiary'))
          Text(`${this.getCurrentGpaSummary().courseCount} 门`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.drift_text_primary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Column({ space: 2 }) {
          Text('算术均分')
            .fontSize(11)
            .fontColor($r('app.color.drift_text_tertiary'))
          Text(this.getCurrentGpaSummary().averageScore.toFixed(1))
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.drift_text_primary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
    }
    .width('100%')
    .padding(18)
    .borderRadius(18)
    .backgroundColor($r('app.color.drift_surface_elevated'))
    .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
  }

  @Builder
  private buildEmptyCard(iconRes: Resource, title: string, subtitle: string) {
    Column({ space: 10 }) {
      SymbolGlyph(iconRes)
        .fontSize(30)
        .fontColor([$r('app.color.drift_text_tertiary')])
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)

      Text(title)
        .fontSize(15.5)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.drift_text_primary'))

      Text(subtitle)
        .fontSize(12.5)
        .fontColor($r('app.color.drift_text_secondary'))
        .textAlign(TextAlign.Center)

      Button(this.isSyncing ? '正在刷新...' : '立即同步', { type: ButtonType.Capsule })
        .height(34)
        .padding({ left: 18, right: 18 })
        .fontSize(12.5)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor($r('app.color.drift_accent'))
        .enabled(!this.isSyncing)
        .margin({ top: 4 })
        .onClick(() => {
          this.onRefreshRequest();
        })
    }
    .alignItems(HorizontalAlign.Center)
    .width('100%')
    .padding({ left: 20, right: 20, top: 28, bottom: 26 })
    .borderRadius(18)
    .backgroundColor($r('app.color.drift_surface_elevated'))
    .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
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
          } else if (this.isMockData) {
            Text('当前展示演示数据 · 登录校园账号后点击右上角同步真实考试与成绩')
              .fontSize(11.5)
              .fontColor($r('app.color.drift_text_secondary'))
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .borderRadius(12)
              .backgroundColor($r('app.color.drift_surface_elevated'))
          }

          if (this.activeSubTab === 0) {
            if (this.getUpcomingExams().length === 0 && this.getEndedExams().length === 0) {
              this.buildEmptyCard(
                $r('sys.symbol.calendar'),
                '当前学期暂无考试安排',
                '教务系统尚未公布本学期考场与座位信息，可点击下方按钮重新拉取。'
              )
            }

            // 全部未来待考采用统一极简倒计时卡片样式
            ForEach(this.getUpcomingExams(), (exam: ExamItem) => {
              this.buildExamCard(exam, false)
            }, (exam: ExamItem) => exam.id)

            // 可折叠已结束考试
            if (this.getEndedExams().length > 0) {
              Row() {
                Text(`已结束考试 (${this.getEndedExams().length})`)
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.drift_text_secondary'))
                Blank()
                Text(this.showEndedExams ? '收起' : '展开')
                  .fontSize(12)
                  .fontColor($r('app.color.drift_accent'))
              }
              .width('100%')
              .padding({ left: 4, right: 4, top: 4 })
              .onClick(() => {
                this.showEndedExams = !this.showEndedExams;
              })

              if (this.showEndedExams) {
                ForEach(this.getEndedExams(), (exam: ExamItem) => {
                  this.buildExamCard(exam, true)
                }, (exam: ExamItem) => `ended-${exam.id}`)
              }
            }
          } else {
            // 学期筛选胶囊条：全部学期 / 按学期筛选
            if (this.getAvailableTerms().length > 0) {
              this.buildTermFilterStrip()
            }

            this.buildGpaOverviewCard()

            if (this.getFilteredGrades().length === 0) {
              this.buildEmptyCard(
                $r('sys.symbol.book'),
                '暂无成绩记录',
                '教务系统暂未返回已发布成绩，可点击下方按钮重新同步。'
              )
            }

            ForEach(this.getFilteredGrades(), (item: GradeItem) => {
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text(item.courseName)
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.drift_text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  Row({ space: 8 }) {
                    Text(`${item.credit.toFixed(1)} 学分`)
                      .fontSize(11.5)
                      .fontColor($r('app.color.drift_text_secondary'))
                    if (item.courseType !== undefined && item.courseType.length > 0) {
                      Text(item.courseType)
                        .fontSize(11.5)
                        .fontColor($r('app.color.drift_text_tertiary'))
                    }
                    if (this.getEffectiveSelectedTerm().length === 0 && item.term.length > 0) {
                      Text(item.term)
                        .fontSize(11)
                        .fontColor($r('app.color.drift_text_tertiary'))
                    }
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Column({ space: 2 }) {
                  Text(item.score)
                    .fontSize(20)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.drift_text_primary'))
                  if (item.gpa !== undefined) {
                    Text(`GPA ${item.gpa.toFixed(1)}`)
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.drift_accent'))
                  }
                }
                .alignItems(HorizontalAlign.End)
              }
              .width('100%')
              .padding(16)
              .borderRadius(16)
              .backgroundColor($r('app.color.drift_surface_elevated'))
              .border({ width: 0.8, color: $r('app.color.drift_glass_border') })
            }, (item: GradeItem) => `${this.getEffectiveSelectedTerm()}-${item.id}`)
          }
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
