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

  private buildingsCache: DormCascadeItem[] = [];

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
      const bldgs: DormCascadeItem[] = await this.utilityClient.fetchPayBuildings(area.id);
      this.buildingsCache = bldgs;
      this.items = bldgs;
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

  private normalizeRoomBase(raw: string): string {
    return raw
      .replace(/空调末端/g, '')
      .replace(/空调/g, '')
      .replace(/[（）()\-\s]/g, '')
      .trim();
  }

  private extractDigits(raw: string): string {
    const matches: RegExpMatchArray | null = raw.match(/\d+/g);
    return matches !== null ? matches.join('') : '';
  }

  private async handleRoomSelection(item: DormCascadeItem): Promise<void> {
    const baseName: string = item.name
      .replace(/空调末端/g, '')
      .replace(/空调/g, '')
      .replace(/（）/g, '')
      .replace(/\(\)/g, '')
      .trim();
    const normBase: string = this.normalizeRoomBase(item.name);
    const targetDigits: string = this.extractDigits(normBase);

    const labelParts: string[] = [];
    if (this.selectedArea !== null && this.selectedArea.name.length > 0) {
      labelParts.push(this.selectedArea.name);
    }
    if (this.selectedBuilding !== null && this.selectedBuilding.name.length > 0) {
      labelParts.push(this.selectedBuilding.name);
    }
    labelParts.push(baseName.length > 0 ? baseName : item.name);
    const fullLabel: string = labelParts.join(' · ');

    // 1. 同楼层房间列表中直接配对空调房（对齐 Android RealDormTreePickerDialog）
    let partnerId: string = '';
    for (let i = 0; i < this.items.length; i++) {
      const cand: DormCascadeItem = this.items[i];
      if (cand.id === item.id) {
        continue;
      }
      const candIsAc: boolean = cand.name.includes('空调') || item.name.includes('空调');
      if (!candIsAc) {
        continue;
      }
      const candNorm: string = this.normalizeRoomBase(cand.name);
      if (candNorm.toLowerCase() === normBase.toLowerCase()) {
        partnerId = cand.id;
        break;
      }
      if (targetDigits.length > 0 && this.extractDigits(candNorm) === targetDigits) {
        partnerId = cand.id;
        break;
      }
    }

    // 2. 若同层未命中，检查兄弟空调楼栋（例如「南一C栋空调」）
    if (partnerId.length === 0 && this.selectedBuilding !== null && this.selectedFloor !== null) {
      const bldgBase: string = this.selectedBuilding.name.replace(/空调/g, '').trim();
      let acBldg: DormCascadeItem | null = null;
      for (let i = 0; i < this.buildingsCache.length; i++) {
        const b: DormCascadeItem = this.buildingsCache[i];
        if (b.id !== this.selectedBuilding.id && b.name.includes('空调')) {
          if (bldgBase.length === 0 || b.name.includes(bldgBase)) {
            acBldg = b;
            break;
          }
        }
      }
      if (acBldg !== null) {
        this.isLoading = true;
        try {
          const siblingRooms: DormCascadeItem[] = await this.utilityClient.fetchPayRooms(acBldg.id, this.selectedFloor.id);
          for (let i = 0; i < siblingRooms.length; i++) {
            const cand: DormCascadeItem = siblingRooms[i];
            const cn: string = this.normalizeRoomBase(cand.name);
            if (cn.toLowerCase() === normBase.toLowerCase() || (targetDigits.length > 0 && this.extractDigits(cn) === targetDigits)) {
              partnerId = cand.id;
              break;
            }
          }
        } catch (_err) {
          // ignore sibling AC lookup error, fallback to resolveAcPartnerRoomId in fetchZhnyUtility
        }
        this.isLoading = false;
      }
    }

    const combinedIds: string = partnerId.length > 0 && partnerId !== item.id
      ? `${item.id},${partnerId}`
      : item.id;
    this.onSelectDorm(combinedIds, fullLabel);
    this.onClose();
  }

  private handleItemTap(item: DormCascadeItem): void {
    if (this.step === 0) {
      this.loadBuildings(item);
    } else if (this.step === 1) {
      this.loadFloors(item);
    } else if (this.step === 2) {
      this.loadRooms(item);
    } else {
      this.handleRoomSelection(item);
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
