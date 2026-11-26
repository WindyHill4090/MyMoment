import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { fileUri } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Haptics } from '../utils/Haptics';

@Component
export struct AlbumPanel {
  @Prop paths: Array<string> = [];
  onClose: () => void = () => {};
  onPick: (path: string) => void = () => {};
  onDelete: (path: string) => void = () => {};

  private async shareImage(path: string): Promise<void> {
    try {
      const uri = fileUri.getUriFromPath(path);
      const data = new systemShare.SharedData({
        utd: utd.UniformDataType.IMAGE,
        uri: uri,
        title: '水印照片',
        description: '分享水印照片',
        thumbnailUri: uri
      });
      const controller = new systemShare.ShareController(data);
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await controller.show(context, {
        previewMode: systemShare.SharePreviewMode.DEFAULT,
        selectionMode: systemShare.SelectionMode.SINGLE
      });
    } catch (error) {
      const err = error as BusinessError;
      this.getUIContext().getPromptAction().showToast({ message: `分享失败: ${err.message}` });
    }
  }

  private confirmDelete(path: string): void {
    AlertDialog.show({
      title: '删除照片',
      message: '删除后不可恢复，确定删除这张照片吗？',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#FF4D4F',
        action: () => {
          this.onDelete(path);
        }
      }
    });
  }

  build() {
    Column() {
      Row() {
        Text('最近照片')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Button('完成')
          .height(36)
          .onClick(() => {
            Haptics.tap();
            this.onClose();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .margin({ top: 8, bottom: 8 })

      if (this.paths.length === 0) {
        Column() {
          Text('还没有拍摄的照片')
            .fontSize(14)
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Grid() {
          ForEach(this.paths, (path: string) => {
            GridItem() {
              Column({ space: 8 }) {
                Image(fileUri.getUriFromPath(path))
                  .width('100%')
                  .aspectRatio(1)
                  .objectFit(ImageFit.Cover)
                  .borderRadius(14)
                  .onClick(() => {
                    Haptics.tap();
                    this.onPick(path);
                  })
                Row({ space: 10 }) {
                  Button('分享')
                    .layoutWeight(1)
                    .height(34)
                    .fontSize(14)
                    .fontColor($r('app.color.text_primary'))
                    .backgroundColor($r('app.color.surface_alt'))
                    .onClick(() => {
                      Haptics.tap();
                      this.shareImage(path);
                    })
                  Button('删除')
                    .layoutWeight(1)
                    .height(34)
                    .fontSize(14)
                    .fontColor($r('app.color.danger'))
                    .backgroundColor($r('app.color.surface_alt'))
                    .onClick(() => {
                      Haptics.tap();
                      this.confirmDelete(path);
                    })
                }
                .width('100%')
              }
            }
          }, (path: string) => path)
        }
        .columnsTemplate('1fr 1fr')
        .columnsGap(12)
        .rowsGap(14)
        .layoutWeight(1)
        .padding({ left: 16, right: 16, bottom: 16 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }
}
