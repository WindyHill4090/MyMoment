import { router } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { Context } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { WmComposer, WmCompositeInput } from '../watermark/WmComposer';
import {
  WmSettings,
  WmSettingsStore,
  WmLogoType,
  WmRecentStore,
  WmUtils,
  WmColorUtil
} from '../watermark/WmSettingsStore';
import { WmLayout } from '../watermark/WmLayout';
import { ConfirmPageParams } from './PageParams';
import { Haptics } from '../utils/Haptics';

@Entry
@Component
struct ConfirmPage {
  @State photoPixelMap: image.PixelMap | undefined = undefined;
  @State photoWidth: number = 0;
  @State photoHeight: number = 0;
  @State hasPhoto: boolean = false;
  @State isSaving: boolean = false;
  @State saved: boolean = false;
  @State timeStr: string = '';
  @State addressStr: string = '位置未获取';
  @State coordText: string = '';
  @State logoType: WmLogoType = WmLogoType.TEXT;
  @State logoUri: string = '';
  @State customText: string = '';
  @State textFontSize: number = 0.045;
  @State textFontFamily: string = 'sans-serif';
  @State textColor: string = '#FFFFFF';
  @State wmRatioX: number = 0.03;
  @State wmRatioY: number = 0.72;
  @State logoRatioX: number = 0.03;
  @State logoRatioY: number = 0.05;
  @State wmScale: number = 1;
  @State wmRotation: number = 0;
  @State wmRadiusRatio: number = 0.012;
  @State wmBlurRatio: number = 0.03;
  @State areaW: number = 0;
  @State areaH: number = 0;
  @State draggingText: boolean = false;
  @State draggingLogo: boolean = false;

  private appContext: Context | undefined = undefined;
  private logoPath: string = '';
  private shotFilePath: string = '';
  private boxW: number = 0;
  private boxH: number = 0;
  private textDragStartX: number = 0;
  private textDragStartY: number = 0;
  private logoDragStartX: number = 0;
  private logoDragStartY: number = 0;

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext();
    if (context !== undefined) {
      this.appContext = context;
      WmSettingsStore.load(context).then((loaded: WmSettings) => {
        this.logoType = loaded.logoType;
        this.logoPath = loaded.logoPath;
        this.logoUri = loaded.logoPath.length > 0 ? fileUri.getUriFromPath(loaded.logoPath) : '';
        this.customText = loaded.customText;
        this.textFontSize = loaded.textFontSize;
        this.textFontFamily = loaded.textFontFamily;
        this.textColor = loaded.textColor;
        this.wmRatioX = loaded.wmRatioX;
        this.wmRatioY = loaded.wmRatioY;
        this.logoRatioX = loaded.logoRatioX;
        this.logoRatioY = loaded.logoRatioY;
        this.wmScale = loaded.wmScale;
        this.wmRotation = loaded.wmRotation;
        this.wmRadiusRatio = loaded.wmRadiusRatio;
        this.wmBlurRatio = loaded.wmBlurRatio;
      });
    }

    const params = router.getParams() as ConfirmPageParams;
    this.shotFilePath = params.photoPath;
    this.timeStr = params.timeText;
    if (params.addressText.length > 0) {
      this.addressStr = params.addressText;
    }
    this.coordText = params.coordinateText;
    this.loadPhoto();
  }

  aboutToDisappear(): void {
    if (this.photoPixelMap !== undefined) {
      this.photoPixelMap.release();
      this.photoPixelMap = undefined;
    }
    if (this.shotFilePath.length > 0) {
      try {
        fileIo.unlinkSync(this.shotFilePath);
      } catch (error) {
      }
      this.shotFilePath = '';
    }
  }

  private async loadPhoto(): Promise<void> {
    if (this.shotFilePath.length === 0) {
      return;
    }
    const decoded = await WmComposer.decodePixelMap(this.shotFilePath);
    if (decoded === undefined) {
      this.getUIContext().getPromptAction().showToast({ message: '照片读取失败' });
      return;
    }
    if (this.photoPixelMap !== undefined) {
      this.photoPixelMap.release();
    }
    this.photoPixelMap = decoded;
    const info = await decoded.getImageInfo();
    this.photoWidth = info.size.width;
    this.photoHeight = info.size.height;
    this.hasPhoto = true;
  }

  private persistSettings(): void {
    if (this.appContext === undefined) {
      return;
    }
    const context = this.appContext;
    WmSettingsStore.load(context).then((loaded: WmSettings) => {
      loaded.wmRatioX = this.wmRatioX;
      loaded.wmRatioY = this.wmRatioY;
      loaded.logoRatioX = this.logoRatioX;
      loaded.logoRatioY = this.logoRatioY;
      loaded.wmScale = this.wmScale;
      loaded.wmRotation = this.wmRotation;
      loaded.wmRadiusRatio = this.wmRadiusRatio;
      loaded.wmBlurRatio = this.wmBlurRatio;
      WmSettingsStore.save(context, loaded);
    });
  }

  private retake(): void {
    router.back();
  }

  private async savePhoto(): Promise<void> {
    if (this.appContext === undefined || this.photoPixelMap === undefined || this.isSaving) {
      return;
    }
    this.isSaving = true;
    try {
      const input = new WmCompositeInput();
      input.photoPixelMap = this.photoPixelMap;
      input.photoWidth = this.photoWidth;
      input.photoHeight = this.photoHeight;
      input.logoType = this.logoType;
      input.logoPath = this.logoPath;
      input.customText = this.customText;
      input.textFontSize = this.textFontSize;
      input.textFontFamily = this.textFontFamily;
      input.textColor = this.textColor;
      input.timeText = this.timeStr;
      input.addressText = this.addressStr;
      input.coordinateText = this.coordText;
      input.wmRatioX = this.wmRatioX;
      input.wmRatioY = this.wmRatioY;
      input.logoRatioX = this.logoRatioX;
      input.logoRatioY = this.logoRatioY;
      input.wmScale = this.wmScale;
      input.wmRotation = this.wmRotation;
      input.wmRadiusRatio = this.wmRadiusRatio;
      input.wmBlurRatio = this.wmBlurRatio;

      const composited = await WmComposer.composite(input);
      const tmpPath = await WmComposer.encodeJpeg(this.appContext, composited, 100, 'wm_save_');
      composited.release();
      try {
        await WmComposer.saveToGallery(this.appContext, tmpPath);
        const recentPath = await WmComposer.copyLocalCopy(this.appContext, tmpPath);
        await WmRecentStore.push(this.appContext, recentPath);
      } finally {
        try {
          fileIo.unlinkSync(tmpPath);
        } catch (error) {
        }
      }

      this.saved = true;
      this.getUIContext().getPromptAction().showToast({ message: '已保存到图库' });
    } catch (error) {
      const err = error as BusinessError;
      this.getUIContext().getPromptAction().showToast({ message: `保存失败: ${err.message}` });
    }
    this.isSaving = false;
  }

  @Builder
  private watermarkBox() {
    Column({ space: this.areaW * WmLayout.FIXED_GAP_RATIO * this.wmScale }) {
      Text(this.addressStr)
        .fontSize(this.areaW * WmLayout.ADDRESS_FONT_RATIO * this.wmScale)
        .lineHeight(this.areaW * WmLayout.ADDRESS_FONT_RATIO * WmLayout.LINE_HEIGHT_RATIO * this.wmScale)
        .constraintSize({ maxWidth: this.areaW * WmLayout.ADDRESS_MAX_WIDTH_RATIO * this.wmScale })
        .fontColor(this.textColor)
        .maxLines(3)
      if (this.coordText.length > 0) {
        Text(this.coordText)
          .fontSize(this.areaW * WmLayout.FIXED_FONT_RATIO * this.wmScale)
          .lineHeight(this.areaW * WmLayout.FIXED_FONT_RATIO * WmLayout.LINE_HEIGHT_RATIO * this.wmScale)
          .fontColor(this.textColor)
          .maxLines(1)
      }
      if (this.timeStr.length > 0) {
        Text(this.timeStr)
          .fontSize(this.areaW * WmLayout.FIXED_FONT_RATIO * this.wmScale)
          .lineHeight(this.areaW * WmLayout.FIXED_FONT_RATIO * WmLayout.LINE_HEIGHT_RATIO * this.wmScale)
          .fontColor(this.textColor)
          .maxLines(1)
      }
      if (this.logoType === WmLogoType.TEXT && this.customText.length > 0) {
        Text(this.customText)
          .fontSize(this.areaW * this.textFontSize * this.wmScale)
          .lineHeight(this.areaW * this.textFontSize * WmLayout.LINE_HEIGHT_RATIO * this.wmScale)
          .fontFamily(this.textFontFamily)
          .fontColor(this.textColor)
          .maxLines(1)
      }
    }
    .padding(this.areaW * WmLayout.FIXED_PAD_RATIO * this.wmScale)
    .borderRadius(this.areaW * this.wmRadiusRatio * this.wmScale)
    .backgroundColor(WmColorUtil.panelColorFor(this.textColor, true))
    .backdropBlur(this.areaW * this.wmBlurRatio * this.wmScale)
    .alignItems(HorizontalAlign.Start)
    .position({ x: this.wmRatioX * this.areaW, y: this.wmRatioY * this.areaH })
    .rotate({ angle: this.wmRotation })
    .border({
      width: 1,
      color: this.draggingText ? '#FFFFFF' : WmColorUtil.glassBorderFor(this.textColor),
      style: this.draggingText ? BorderStyle.Dashed : BorderStyle.Solid
    })
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.boxW = Number(newArea.width);
      this.boxH = Number(newArea.height);
    })
    .gesture(
      PanGesture({ fingers: 1 })
        .onActionStart(() => {
          if (this.saved) {
            return;
          }
          this.textDragStartX = this.wmRatioX;
          this.textDragStartY = this.wmRatioY;
          this.draggingText = true;
        })
        .onActionUpdate((event: GestureEvent) => {
          if (this.saved || this.areaW <= 0 || this.areaH <= 0) {
            return;
          }
          const maxX = this.boxW > 0 ? 1 - this.boxW / this.areaW : WmLayout.MAX_RATIO_X;
          const maxY = this.boxH > 0 ? 1 - this.boxH / this.areaH : WmLayout.MAX_RATIO_Y;
          const rad = this.wmRotation * Math.PI / 180;
          const dx = event.offsetX * Math.cos(rad) - event.offsetY * Math.sin(rad);
          const dy = event.offsetX * Math.sin(rad) + event.offsetY * Math.cos(rad);
          this.wmRatioX = WmUtils.clamp(this.textDragStartX + dx / this.areaW,
            0, Math.max(0, maxX));
          this.wmRatioY = WmUtils.clamp(this.textDragStartY + dy / this.areaH,
            0, Math.max(0, maxY));
        })
        .onActionEnd(() => {
          this.draggingText = false;
          this.persistSettings();
        })
    )
  }

  @Builder
  private logoMark() {
    if (this.logoType === WmLogoType.LOGO && this.logoUri.length > 0) {
      Image(this.logoUri)
        .width(this.areaW * WmLayout.LOGO_SIZE_RATIO)
        .height(this.areaW * WmLayout.LOGO_SIZE_RATIO)
        .objectFit(ImageFit.Contain)
        .shadow({ radius: 3, color: 'rgba(0, 0, 0, 0.4)', offsetX: 0, offsetY: 1 })
        .position({ x: this.logoRatioX * this.areaW, y: this.logoRatioY * this.areaH })
        .border({
          width: this.draggingLogo ? 1 : 0,
          color: '#FFFFFF',
          style: BorderStyle.Dashed
        })
        .gesture(
          PanGesture({ fingers: 1 })
            .onActionStart(() => {
              if (this.saved) {
                return;
              }
              this.logoDragStartX = this.logoRatioX;
              this.logoDragStartY = this.logoRatioY;
              this.draggingLogo = true;
            })
            .onActionUpdate((event: GestureEvent) => {
              if (this.saved || this.areaW <= 0 || this.areaH <= 0) {
                return;
              }
              const maxX = 1 - WmLayout.LOGO_SIZE_RATIO;
              let maxY = 1 - WmLayout.LOGO_SIZE_RATIO * this.areaW / this.areaH;
              if (maxY < 0) {
                maxY = 0;
              }
              this.logoRatioX = WmUtils.clamp(this.logoDragStartX + event.offsetX / this.areaW, 0, maxX);
              this.logoRatioY = WmUtils.clamp(this.logoDragStartY + event.offsetY / this.areaH, 0, maxY);
            })
            .onActionEnd(() => {
              this.draggingLogo = false;
              this.persistSettings();
            })
        )
    }
  }

  @Builder
  private previewArea() {
    Stack() {
      if (this.hasPhoto && this.photoPixelMap !== undefined) {
        Image(this.photoPixelMap)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Fill)
      }
      this.watermarkBox()
      this.logoMark()
      if (this.isSaving) {
        Column({ space: 8 }) {
          LoadingProgress()
            .width(36)
            .height(36)
            .color('#FFFFFF')
          Text('保存中...')
            .fontSize(12)
            .fontColor('#FFFFFF')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('rgba(0, 0, 0, 0.25)')
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .aspectRatio(this.photoHeight > 0 ? this.photoWidth / this.photoHeight : WmLayout.PREVIEW_ASPECT_RATIO)
    .borderRadius(12)
    .clip(true)
    .backgroundColor('#111111')
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.areaW = Number(newArea.width);
      this.areaH = Number(newArea.height);
    })
  }

  @Builder
  private bottomBar() {
    Row({ space: 12 }) {
      Button('重拍')
        .layoutWeight(1)
        .height(48)
        .fontColor($r('app.color.text_primary'))
        .backgroundColor($r('app.color.surface_alt'))
        .backdropBlur(24)
        .border({ width: 1, color: $r('app.color.glass_border') })
        .onClick(() => {
          Haptics.tap();
          this.retake();
        })
      if (!this.saved) {
        Row() {
          SaveButton({ text: SaveDescription.SAVE, icon: SaveIconStyle.FULL_FILLED, buttonType: ButtonType.Capsule })
            .width('100%')
            .height(48)
            .onClick((event: ClickEvent, result: SaveButtonOnClickResult) => {
              Haptics.tap();
              if (result !== SaveButtonOnClickResult.SUCCESS) {
                this.getUIContext().getPromptAction().showToast({ message: '未获得保存授权' });
                return;
              }
              this.savePhoto();
            })
        }
        .layoutWeight(2)
        .height(48)
      } else {
        Button('已保存')
          .layoutWeight(2)
          .height(48)
          .enabled(false)
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
  }

  build() {
    Column() {
      Text('拍照确认')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
        .margin({ top: 12, bottom: 12 })
      this.previewArea()
      Text('时间、地点与企业文字合并为同一水印框，可拖动调整；内容不可编辑')
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: 8 })
      Blank()
      this.bottomBar()
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 32 })
    .backgroundColor($r('app.color.page_bg'))
  }
}
