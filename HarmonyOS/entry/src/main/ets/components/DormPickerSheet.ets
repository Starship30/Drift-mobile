import { DormCascadeItem } from '../model/ScheduleModels';
import { UtilitySyncClient } from '../service/UtilitySyncClient';

@Component
export struct DormPickerSheet {
  @Prop bottomSafeHeight: number = 20;
  @Prop currentDormLabel: string = '';

  @State step: number = 0; // 0: area, 1: building, 2: floor, 3: room
  @State isLoading: boolean = false;
  @State errorText: string = '';
  @State items: DormCascadeItem[] = [];

  @State selectedArea: DormCascadeItem | null = null;
  @State selectedBuilding: DormCascadeItem | null = null;
  @State selectedFloor: DormCascadeItem | null = null;

  onSelectDorm: (roomId: string, label: string) => void = () => {};
  onClose: () => void = () => {};

  private utilityClient: UtilitySyncClient = UtilitySyncClient.getInstance();

  aboutToAppear(): void {
    this.loadAreas();
  }

  private getStepTitle(): string {
    if (this.step === 0) {
      return '选择校区 / 区域';
    }
    if (this.step === 1) {
      return '选择楼栋';
    }
    if (this.step === 2) {
      return '选择楼层';
    }
    return '选择宿舍房间';
  }

  private getBreadcrumb(): string {
    const parts: string[] = [];
    if (this.selectedArea !== null) {
      parts.push(this.selectedArea.name);
    }
    if (this.selectedBuilding !== null) {
      parts.push(this.selectedBuilding.name);
    }
    if (this.selectedFloor !== null) {
      parts.push(this.selectedFloor.name);
    }
    return parts.join(' · ');
  }

  private async loadAreas(): Promise<void> {
    this.step = 0;
    this.selectedArea = null;
    this.selectedBuilding = null;
    this.selectedFloor = null;
    this.isLoading = true;
    this.errorText = '';
    try {
      this.items = await this.utilityClient.fetchPayAreas();
    } catch (err) {
      const e: Error = err as Error;
      this.errorText = e.message.length > 0 ? e.message : '加载区域失败';
      this.items = [];
    }
    this.isLoading = false;
  }

  private async loadBuildings(area: DormCascadeItem): Promise<void> {
    this.step = 1;
    this.selectedArea = area;
    this.selectedBuilding = null;
    this.selectedFloor = null;
    this.isLoading = true;
    this.errorText = '';
    try {
      this.items = await this.utilityClient.fetchPayBuildings(area.id);
    } catch (err) {
      const e: Error = err as Error;
      this.errorText = e.message.length > 0 ? e.message : '加载楼栋失败';
      this.items = [];
    }
    this.isLoading = false;
  }

  private async loadFloors(building: DormCascadeItem): Promise<void> {
    this.step = 2;
    this.selectedBuilding = building;
    this.selectedFloor = null;
    this.isLoading = true;
    this.errorText = '';
    try {
      this.items = await this.utilityClient.fetchPayFloors(building.id);
    } catch (err) {
      const e: Error = err as Error;
      this.errorText = e.message.length > 0 ? e.message : '加载楼层失败';
      this.items = [];
    }
    this.isLoading = false;
  }

  private async loadRooms(floor: DormCascadeItem): Promise<void> {
    if (this.selectedBuilding === null) {
      return;
    }
    this.step = 3;
    this.selectedFloor = floor;
    this.isLoading = true;
    this.errorText = '';
    try {
      this.items = await this.utilityClient.fetchPayRooms(this.selectedBuilding.id, floor.id);
    } catch (err) {
      const e: Error = err as Error;
      this.errorText = e.message.length > 0 ? e.message : '加载宿舍失败';
      this.items = [];
    }
    this.isLoading = false;
  }

  private handleBackStep(): void {
    if (this.step === 1) {
      this.loadAreas();
    } else if (this.step === 2 && this.selectedArea !== null) {
      this.loadBuildings(this.selectedArea);
    } else if (this.step === 3 && this.selectedBuilding !== null) {
      this.loadFloors(this.selectedBuilding);
    }
  }

  private handleRetry(): void {
    if (this.step === 0) {
      this.loadAreas();
    } else if (this.step === 1 && this.selectedArea !== null) {
      this.loadBuildings(this.selectedArea);
    } else if (this.step === 2 && this.selectedBuilding !== null) {
      this.loadFloors(this.selectedBuilding);
    } else if (this.step === 3 && this.selectedFloor !== null) {
      this.loadRooms(this.selectedFloor);
    }
  }

  private handleItemTap(item: DormCascadeItem): void {
    if (this.step === 0) {
      this.loadBuildings(item);
    } else if (this.step === 1) {
      this.loadFloors(item);
    } else if (this.step === 2) {
      this.loadRooms(item);
    } else {
      const areaPrefix: string = this.selectedArea !== null ? this.selectedArea.name : '';
      const label: string = areaPrefix.length > 0 ? `${areaPrefix} · ${item.name}` : item.name;
      this.onSelectDorm(item.id, label);
      this.onClose();
    }
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        if (this.step > 0) {
          Text('‹ 返回')
            .fontSize(15)
            .fontColor($r('app.color.drift_accent'))
            .onClick(() => {
              this.handleBackStep();
            })
        } else {
          Text('取消')
            .fontSize(15)
            .fontColor($r('app.color.drift_text_secondary'))
            .onClick(() => {
              this.onClose();
            })
        }

        Blank()

        Text(this.getStepTitle())
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.drift_text_primary'))

        Blank()

        Text('关闭')
          .fontSize(15)
          .fontColor($r('app.color.drift_accent'))
          .onClick(() => {
            this.onClose();
          })
      }
      .width('100%')

      if (this.getBreadcrumb().length > 0) {
        Text(this.getBreadcrumb())
          .fontSize(12.5)
          .fontColor($r('app.color.drift_text_secondary'))
          .width('100%')
      } else if (this.currentDormLabel.length > 0) {
        Text(`当前绑定：${this.currentDormLabel}`)
          .fontSize(12.5)
          .fontColor($r('app.color.drift_text_secondary'))
          .width('100%')
      }

      if (this.isLoading) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(30)
            .height(30)
            .color($r('app.color.drift_accent'))
          Text('正在加载宿舍列表...')
            .fontSize(13)
            .fontColor($r('app.color.drift_text_secondary'))
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .width('100%')
        .height(260)
      } else if (this.errorText.length > 0) {
        Column({ space: 12 }) {
          Text(this.errorText)
            .fontSize(13.5)
            .fontColor($r('app.color.drift_warning'))
            .textAlign(TextAlign.Center)
          Button('重试')
            .fontSize(14)
            .fontColor('#FFFFFF')
            .backgroundColor($r('app.color.drift_accent'))
            .borderRadius(12)
            .padding({ left: 24, right: 24 })
            .onClick(() => {
              this.handleRetry();
            })
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .width('100%')
        .height(260)
      } else if (this.items.length === 0) {
        Column() {
          Text('暂无可选数据')
            .fontSize(13.5)
            .fontColor($r('app.color.drift_text_secondary'))
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .width('100%')
        .height(260)
      } else {
        Scroll() {
          Column() {
            ForEach(this.items, (item: DormCascadeItem, idx: number) => {
              Column() {
                Row() {
                  Text(item.name)
                    .fontSize(15)
                    .fontColor($r('app.color.drift_text_primary'))
                    .layoutWeight(1)
                  Text(this.step < 3 ? '›' : '选择')
                    .fontSize(14)
                    .fontColor(this.step < 3 ? $r('app.color.drift_text_tertiary') : $r('app.color.drift_accent'))
                }
                .width('100%')
                .padding({ top: 13, bottom: 13 })
                .onClick(() => {
                  this.handleItemTap(item);
                })

                if (idx < this.items.length - 1) {
                  Divider().strokeWidth(0.5).color($r('app.color.drift_grid_line'))
                }
              }
            }, (item: DormCascadeItem) => `${this.step}-${item.id}`)
          }
          .width('100%')
          .padding({ left: 14, right: 14 })
          .borderRadius(16)
          .backgroundColor($r('app.color.drift_surface_elevated'))
        }
        .width('100%')
        .height(300)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .padding({
      left: 16,
      right: 16,
      top: 16,
      bottom: Math.max(this.bottomSafeHeight, 20)
    })
    .backgroundColor($r('app.color.drift_card_bg'))
    .borderRadius({ topLeft: 24, topRight: 24 })
  }
}
