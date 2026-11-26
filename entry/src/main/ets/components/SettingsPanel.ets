import { fileIo, fileUri } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { Context } from '@kit.AbilityKit';
import {
  WmSettings,
  WmSettingsStore,
  WmLogoType,
  WM_FONT_FAMILIES,
  WM_FONT_SIZE_MIN,
  WM_FONT_SIZE_MAX,
  WM_TEXT_COLORS,
  WM_TEXT_MAX_LENGTH
} from '../watermark/WmSettingsStore';
import { Haptics } from '../utils/Haptics';

@Component
export struct SettingsPanel {
  @Link logoType: WmLogoType;
  @Link logoPath: string;
  @Link customText: string;
  @Link textFontSize: number;
  @Link textFontFamily: string;
  @Link textColor: string;
  @Link wmRadiusRatio: number;
  @Link wmBlurRatio: number;
  @Link wmScaleValue: number;
  @Link wmRotationValue: number;

  onClose: () => void = () => {};
  onReset: () => void = () => {};
  onPersist: () => void = () => {};

  private appContext: Context | undefined = undefined;
  private cached: WmSettings = new WmSettings();
  private persistTimer: number = -1;

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    this.appContext = context;
    WmSettingsStore.load(context).then((loaded: WmSettings) => {
      this.cached = loaded;
    });
  }

  aboutToDisappear(): void {
    if (this.persistTimer >= 0) {
      clearTimeout(this.persistTimer);
      this.persistTimer = -1;
      this.persist();
    }
  }

  private persist(): void {
    if (this.appContext === undefined) {
      return;
    }
    this.cached.logoType = this.logoType;
    this.cached.logoPath = this.logoPath;
    this.cached.customText = this.customText;
    this.cached.textFontSize = this.textFontSize;
    this.cached.textFontFamily = this.textFontFamily;
    this.cached.textColor = this.textColor;
    this.cached.wmRadiusRatio = this.wmRadiusRatio;
    this.cached.wmBlurRatio = this.wmBlurRatio;
    this.cached.wmScale = this.wmScaleValue;
    this.cached.wmRotation = this.wmRotationValue;
    WmSettingsStore.save(this.appContext, this.cached);
  }

  private persistDebounced(): void {
    if (this.persistTimer >= 0) {
      clearTimeout(this.persistTimer);
    }
    this.persistTimer = setTimeout(() => {
      this.persistTimer = -1;
      this.persist();
    }, 250);
  }

  private chooseLogoType(type: WmLogoType): void {
    this.logoType = type;
    this.persist();
  }

  private async pickLogo(): Promise<void> {
    if (this.appContext === undefined) {
      return;
    }
    try {
      const picker = new photoAccessHelper.PhotoViewPicker();
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = 1;
      const result = await picker.select(options);
      if (result.photoUris.length === 0) {
        return;
      }
      const srcUri = result.photoUris[0];
      const srcFile = fileIo.openSync(srcUri, fileIo.OpenMode.READ_ONLY);
      const destPath = `${this.appContext.filesDir}/wm_logo_${Date.now()}.img`;
      const destFile = fileIo.openSync(destPath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
      try {
        fileIo.copyFileSync(srcFile.fd, destFile.fd);
      } finally {
        fileIo.closeSync(srcFile);
        fileIo.closeSync(destFile);
      }
      if (this.logoPath.length > 0) {
        try {
          fileIo.unlinkSync(this.logoPath);
        } catch (error) {
        }
      }
      this.logoPath = destPath;
      this.persist();
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: '选择Logo失败' });
    }
  }

  private removeLogo(): void {
    if (this.logoPath.length > 0) {
      try {
        fileIo.unlinkSync(this.logoPath);
      } catch (error) {
      }
    }
    this.logoPath = '';
    this.persist();
  }

  private finish(): void {
    if (this.persistTimer >= 0) {
      clearTimeout(this.persistTimer);
      this.persistTimer = -1;
    }
    this.persist();
    this.onClose();
  }

  @Builder
  private sectionTitle(title: string) {
    Text(title)
      .fontSize(16)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_primary'))
      .width('100%')
  }

  @Builder
  private typeSelector() {
    Row({ space: 12 }) {
      Button('企业 Logo')
        .layoutWeight(1)
        .height(44)
        .fontColor(this.logoType === WmLogoType.LOGO ? $r('app.color.on_accent') : $r('app.color.text_primary'))
        .backgroundColor(this.logoType === WmLogoType.LOGO ? $r('app.color.accent') : $r('app.color.surface_alt'))
        .onClick(() => {
          Haptics.tap();
          this.chooseLogoType(WmLogoType.LOGO);
        })
      Button('文字')
        .layoutWeight(1)
        .height(44)
        .fontColor(this.logoType === WmLogoType.TEXT ? $r('app.color.on_accent') : $r('app.color.text_primary'))
        .backgroundColor(this.logoType === WmLogoType.TEXT ? $r('app.color.accent') : $r('app.color.surface_alt'))
        .onClick(() => {
          Haptics.tap();
          this.chooseLogoType(WmLogoType.TEXT);
        })
    }
    .width('100%')
  }

  @Builder
  private logoMode() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        if (this.logoPath.length > 0) {
          Image(fileUri.getUriFromPath(this.logoPath))
            .width(56)
            .height(56)
            .objectFit(ImageFit.Contain)
            .borderRadius(8)
            .backgroundColor($r('app.color.surface_bg'))
        } else {
          Column() {
            Text('未选择')
              .fontSize(12)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width(56)
          .height(56)
          .borderRadius(8)
          .backgroundColor($r('app.color.surface_alt'))
          .justifyContent(FlexAlign.Center)
        }
        Column({ space: 8 }) {
          Button('更换 Logo')
            .width('100%')
            .height(40)
            .onClick(() => {
              Haptics.tap();
              this.pickLogo();
            })
          if (this.logoPath.length > 0) {
            Button('移除 Logo')
              .width('100%')
              .height(40)
              .fontColor($r('app.color.danger'))
              .backgroundColor($r('app.color.surface_alt'))
              .onClick(() => {
                Haptics.tap();
                this.removeLogo();
              })
          }
        }
        .layoutWeight(1)
      }
      .width('100%')
    }
  }

  private currentFontLabel(): string {
    for (let i = 0; i < WM_FONT_FAMILIES.length; i++) {
      if (WM_FONT_FAMILIES[i].value === this.textFontFamily) {
        return WM_FONT_FAMILIES[i].label;
      }
    }
    return WM_FONT_FAMILIES[0].label;
  }

  private fontMenuItems(): Array<MenuElement> {
    const items: Array<MenuElement> = [];
    for (let i = 0; i < WM_FONT_FAMILIES.length; i++) {
      const option = WM_FONT_FAMILIES[i];
      items.push({
        value: option.label,
        action: () => {
          this.textFontFamily = option.value;
          this.persist();
        }
      });
    }
    return items;
  }

  @Builder
  private textMode() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        TextInput({ text: this.customText, placeholder: '输入企业名称（留空则不显示）' })
          .layoutWeight(1)
          .height(44)
          .maxLength(WM_TEXT_MAX_LENGTH)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_tertiary'))
          .backgroundColor($r('app.color.input_bg'))
          .onChange((value: string) => {
            this.customText = value;
            this.persistDebounced();
          })
        Text(`${this.customText.length}/${WM_TEXT_MAX_LENGTH}`)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')

      Row({ space: 8 }) {
        Text('字体')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .width(40)
        Row() {
          Text(this.currentFontLabel())
            .fontSize(13)
            .fontColor($r('app.color.text_primary'))
          Blank()
          Text('▾')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
        }
        .layoutWeight(1)
        .height(38)
        .padding({ left: 12, right: 12 })
        .borderRadius(10)
        .backgroundColor($r('app.color.surface_alt'))
        .bindMenu(this.fontMenuItems())
      }
      .width('100%')

      Row({ space: 8 }) {
        Text('字号')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .width(40)
        Slider({ value: Math.round(this.textFontSize * 1000), min: WM_FONT_SIZE_MIN * 1000,
          max: WM_FONT_SIZE_MAX * 1000, step: 5 })
          .layoutWeight(1)
          .onChange((value: number, mode: SliderChangeMode) => {
            this.textFontSize = value / 1000;
            if (mode === SliderChangeMode.End) {
              this.persist();
              this.onPersist();
            }
          })
        Text(`${(this.textFontSize * 100).toFixed(1)}%`)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width(48)
          .textAlign(TextAlign.End)
      }
      .width('100%')

      Row({ space: 8 }) {
        Text('颜色')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
        ForEach(WM_TEXT_COLORS, (color: string) => {
          Column()
            .width(32)
            .height(32)
            .borderRadius(16)
            .backgroundColor(color)
            .border({
              width: this.textColor === color ? 3 : 1,
              color: this.textColor === color ? $r('app.color.accent') : $r('app.color.divider')
            })
            .onClick(() => {
              Haptics.tap();
              this.textColor = color;
              this.persist();
            })
        }, (color: string) => color)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
  }

  @Builder
  private adjustControls() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text('大小')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .width(48)
        Slider({ value: Math.round(this.wmScaleValue * 100), min: 50, max: 300, step: 5 })
          .layoutWeight(1)
          .onChange((value: number, mode: SliderChangeMode) => {
            this.wmScaleValue = value / 100;
            if (mode === SliderChangeMode.End) {
              this.persist();
              this.onPersist();
            }
          })
        Text(`${Math.round(this.wmScaleValue * 100)}%`)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width(48)
          .textAlign(TextAlign.End)
      }
      .width('100%')

      Row({ space: 8 }) {
        Text('方向')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .width(48)
        Slider({ value: this.wmRotationValue, min: -180, max: 180, step: 5 })
          .layoutWeight(1)
          .onChange((value: number, mode: SliderChangeMode) => {
            this.wmRotationValue = value;
            if (mode === SliderChangeMode.End) {
              this.persist();
              this.onPersist();
            }
          })
        Text(`${Math.round(this.wmRotationValue)}°`)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width(48)
          .textAlign(TextAlign.End)
      }
      .width('100%')

      Button('重置位置')
        .width('100%')
        .height(40)
        .fontSize(13)
        .fontColor($r('app.color.text_primary'))
        .backgroundColor($r('app.color.surface_alt'))
        .onClick(() => {
          Haptics.tap();
          this.onReset();
        })
    }
    .width('100%')
  }

  @Builder
  private styleControls() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text('圆角')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .width(64)
        Slider({ value: Math.round(this.wmRadiusRatio * 1000), min: 0, max: 50, step: 1 })
          .layoutWeight(1)
          .onChange((value: number, mode: SliderChangeMode) => {
            this.wmRadiusRatio = value / 1000;
            if (mode === SliderChangeMode.End) {
              this.persist();
              this.onPersist();
            }
          })
        Text(`${(this.wmRadiusRatio * 100).toFixed(1)}%`)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width(48)
          .textAlign(TextAlign.End)
      }
      .width('100%')

      Row({ space: 8 }) {
        Text('模糊强度')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .width(64)
        Slider({ value: Math.round(this.wmBlurRatio * 1000), min: 0, max: 80, step: 5 })
          .layoutWeight(1)
          .onChange((value: number, mode: SliderChangeMode) => {
            this.wmBlurRatio = value / 1000;
            if (mode === SliderChangeMode.End) {
              this.persist();
              this.onPersist();
            }
          })
        Text(`${(this.wmBlurRatio * 100).toFixed(0)}%`)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width(48)
          .textAlign(TextAlign.End)
      }
      .width('100%')
    }
    .width('100%')
  }

  build() {
    Column() {
      Row() {
        Text('水印调整')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Button('完成')
          .height(32)
          .fontSize(13)
          .onClick(() => {
            Haptics.tap();
            this.finish();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .margin({ top: 8, bottom: 8 })

      Scroll() {
        Column({ space: 20 }) {
          Column({ space: 12 }) {
            this.sectionTitle('文字修改')
            this.typeSelector()
            if (this.logoType === WmLogoType.LOGO) {
              this.logoMode()
            } else {
              this.textMode()
            }
          }
          .width('100%')

          Divider()
            .color($r('app.color.divider'))

          Column({ space: 12 }) {
            this.sectionTitle('水印调整')
            this.adjustControls()
          }
          .width('100%')

          Divider()
            .color($r('app.color.divider'))

          Column({ space: 12 }) {
            this.sectionTitle('水印样式')
            this.styleControls()
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 24 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }
}
