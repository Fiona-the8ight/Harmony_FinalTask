import { AppColors, AppGlass } from '../../common/Theme';

const storage: LocalStorage = new LocalStorage();

@Entry(storage)
@Component
struct MedicationWidget {
  @LocalStorageProp('nextMed') nextMed: string = '正在读取用药计划';
  @LocalStorageProp('nextTime') nextTime: string = '--:--';
  @LocalStorageProp('nextPeriod') nextPeriod: string = '药渐康';
  @LocalStorageProp('nextDose') nextDose: string = '请稍候';
  @LocalStorageProp('nextStatus') nextStatus: string = '准备中';
  @LocalStorageProp('canTake') canTake: string = '0';
  @LocalStorageProp('takeMedId') takeMedId: string = '';
  @LocalStorageProp('takeSlotIndex') takeSlotIndex: string = '0';

  @Builder
  WidgetAction() {
    if (this.canTake === '1') {
      FormLink({
        action: 'message',
        params: {
          event: 'take',
          medId: this.takeMedId,
          slotIndex: this.takeSlotIndex
        }
      }) {
        Row({ space: 6 }) {
          Text('✓')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.PRIMARY_DARK)
          Text('已服用 · 打卡')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.PRIMARY_DARK)
        }
        .width('100%')
        .height(38)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .backgroundColor(AppGlass.TINT_PRIMARY)
        .linearGradient(AppGlass.dropPrimary())
        .borderRadius(19)
        .shadow({ radius: 12, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: 5 })
      }
      .width('100%')
    } else {
      FormLink({
        action: 'router',
        bundleName: 'com.example.biecuocuo',
        moduleName: 'entry',
        abilityName: 'EntryAbility',
        params: { source: 'widget' }
      }) {
        Row() {
          Text('打开药渐康')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.PRIMARY_DARK)
        }
        .width('100%')
        .height(38)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .backgroundColor(AppGlass.TINT)
        .linearGradient(AppGlass.dropNeutral())
        .borderRadius(19)
        .shadow({ radius: 12, color: AppGlass.CONTROL_SHADOW_COLOR, offsetX: 0, offsetY: 5 })
      }
      .width('100%')
    }
  }

  build() {
    Column() {
      Row() {
        Text('药渐康')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.PRIMARY_DARK)
        Blank()
        Text(this.nextStatus)
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.nextStatus === '该服药了' ? AppColors.DANGER : AppColors.SUCCESS)
          .backgroundColor(this.nextStatus === '该服药了' ? '#33AD423A' : '#332D7357')
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .borderRadius(10)
      }
      .width('100%')
      .height(18)

      Row({ space: 7 }) {
        Text(this.nextTime)
          .fontSize(27)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT)
        Text(this.nextPeriod)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.MUTED)
          .padding({ top: 6 })
      }
      .width('100%')
      .height(29)
      .alignItems(VerticalAlign.Center)

      Text(this.nextMed)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT)
        .lineHeight(19)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Text(this.nextDose)
        .fontSize(11)
        .fontColor(AppColors.MUTED)
        .lineHeight(14)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      this.WidgetAction()
    }
    .width('100%')
    .height('100%')
    .padding({ left: 13, right: 13, top: 8, bottom: 16 })
    .justifyContent(FlexAlign.SpaceBetween)
    .linearGradient({ angle: 150, colors: [['#FFF9F2', 0], ['#F8E9E1', 0.55], ['#EAF3EE', 1]] })
    .borderRadius(22)
  }
}
