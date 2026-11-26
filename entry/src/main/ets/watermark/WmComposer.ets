import { image } from '@kit.ImageKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { Context } from '@kit.AbilityKit';
import { LengthMetricsUnit } from '@kit.ArkUI';
import { WmLogoType, WmUtils, WmColorUtil } from './WmSettingsStore';
import { WmLayout } from './WmLayout';

/**
 * 水印合成输入。时间、地点与企业文字合并到同一个文字框内，内容不可编辑；
 * 文字框与企业 Logo 的位置均可拖动调整。
 */
export class WmCompositeInput {
  photoPixelMap: image.PixelMap | undefined = undefined;
  photoWidth: number = 0;
  photoHeight: number = 0;
  logoType: WmLogoType = WmLogoType.TEXT;
  logoPath: string = '';
  customText: string = '';
  textFontSize: number = 0.045;
  textFontFamily: string = 'sans-serif';
  textColor: string = '#FFFFFF';
  timeText: string = '';
  addressText: string = '';
  coordinateText: string = '';
  wmRatioX: number = 0.03;
  wmRatioY: number = 0.72;
  logoRatioX: number = 0.03;
  logoRatioY: number = 0.05;
  wmScale: number = 1;
  wmRotation: number = 0;
  wmRadiusRatio: number = 0.012;
  wmBlurRatio: number = 0.03;
}

class WmTextLine {
  text: string = '';
  fontSize: number = 0;
  fontFamily: string = 'sans-serif';
  color: string = '#FFFFFF';
}

export class WmComposer {
  static async composite(input: WmCompositeInput): Promise<image.PixelMap> {
    if (input.photoPixelMap === undefined) {
      throw new Error('photo pixelMap is empty');
    }
    const width = input.photoWidth;
    const height = input.photoHeight;
    const canvas = new OffscreenCanvas(width, height, LengthMetricsUnit.PX);
    const ctx = canvas.getContext('2d', new RenderingContextSettings(true));
    ctx.drawImage(input.photoPixelMap, 0, 0, width, height);

    WmComposer.drawWatermarkBox(ctx, input, width, height);
    await WmComposer.drawLogo(ctx, input, width, height);

    return ctx.getPixelMap(0, 0, width, height);
  }

  private static drawWatermarkBox(ctx: OffscreenCanvasRenderingContext2D, input: WmCompositeInput,
    width: number, height: number): void {
    const lines: Array<WmTextLine> = [];
    const fixedFontSize = Math.round(width * WmLayout.FIXED_FONT_RATIO * input.wmScale);
    const addressFontSize = Math.round(width * WmLayout.ADDRESS_FONT_RATIO * input.wmScale);
    if (input.addressText.length > 0) {
      ctx.font = `${addressFontSize}px sans-serif`;
      const maxLineWidth = width * WmLayout.ADDRESS_MAX_WIDTH_RATIO * input.wmScale;
      const addressLines = WmComposer.wrapText(ctx, input.addressText, maxLineWidth, 3);
      for (let i = 0; i < addressLines.length; i++) {
        const line = new WmTextLine();
        line.text = addressLines[i];
        line.fontSize = addressFontSize;
        line.color = input.textColor;
        lines.push(line);
      }
    }
    if (input.coordinateText.length > 0) {
      const line = new WmTextLine();
      line.text = input.coordinateText;
      line.fontSize = fixedFontSize;
      line.color = input.textColor;
      lines.push(line);
    }
    if (input.timeText.length > 0) {
      const line = new WmTextLine();
      line.text = input.timeText;
      line.fontSize = fixedFontSize;
      line.color = input.textColor;
      lines.push(line);
    }
    if (input.logoType === WmLogoType.TEXT && input.customText.length > 0) {
      const line = new WmTextLine();
      line.text = input.customText;
      line.fontSize = Math.round(width * input.textFontSize * input.wmScale);
      line.fontFamily = input.textFontFamily;
      line.color = input.textColor;
      lines.push(line);
    }
    if (lines.length === 0) {
      return;
    }

    const pad = Math.round(width * WmLayout.FIXED_PAD_RATIO * input.wmScale);
    const gap = Math.round(width * WmLayout.FIXED_GAP_RATIO * input.wmScale);
    let maxTextWidth = 0;
    let textHeight = 0;
    for (let i = 0; i < lines.length; i++) {
      ctx.font = WmComposer.canvasFont(lines[i].fontSize, lines[i].fontFamily);
      const metrics = ctx.measureText(lines[i].text);
      if (metrics.width > maxTextWidth) {
        maxTextWidth = metrics.width;
      }
      textHeight += Math.round(lines[i].fontSize * WmLayout.LINE_HEIGHT_RATIO);
    }
    const blockWidth = pad * 2 + maxTextWidth;
    const blockHeight = pad * 2 + textHeight + gap * (lines.length - 1);
    const radius = Math.min(Math.round(width * input.wmRadiusRatio * input.wmScale),
      Math.floor(blockWidth / 2), Math.floor(blockHeight / 2));
    const blockX = WmUtils.clamp(input.wmRatioX * width, 0, Math.max(0, width - blockWidth));
    const blockY = WmUtils.clamp(input.wmRatioY * height, 0, Math.max(0, height - blockHeight));

    const centerX = blockX + blockWidth / 2;
    const centerY = blockY + blockHeight / 2;
    ctx.save();
    ctx.translate(centerX, centerY);
    ctx.rotate(input.wmRotation * Math.PI / 180);
    ctx.translate(-centerX, -centerY);

    if (input.photoPixelMap !== undefined) {
      ctx.save();
      ctx.beginPath();
      ctx.roundRect(blockX, blockY, blockWidth, blockHeight, radius);
      ctx.clip();
      const blurPx = Math.round(width * input.wmBlurRatio * input.wmScale);
      ctx.filter = `blur(${blurPx}px)`;
      ctx.drawImage(input.photoPixelMap, 0, 0, width, height);
      ctx.filter = 'none';
      ctx.fillStyle = WmColorUtil.panelColorFor(input.textColor, true);
      ctx.fillRect(blockX, blockY, blockWidth, blockHeight);
      ctx.restore();
      ctx.strokeStyle = WmColorUtil.glassBorderFor(input.textColor);
      ctx.lineWidth = Math.max(1, Math.round(width * 0.0015));
      ctx.beginPath();
      ctx.roundRect(blockX, blockY, blockWidth, blockHeight, radius);
      ctx.stroke();
    } else {
      ctx.fillStyle = WmColorUtil.panelColorFor(input.textColor);
      ctx.beginPath();
      ctx.roundRect(blockX, blockY, blockWidth, blockHeight, radius);
      ctx.fill();
    }

    ctx.textBaseline = 'top';
    let cursorY = blockY + pad;
    for (let i = 0; i < lines.length; i++) {
      const lineHeight = Math.round(lines[i].fontSize * WmLayout.LINE_HEIGHT_RATIO);
      ctx.font = WmComposer.canvasFont(lines[i].fontSize, lines[i].fontFamily);
      ctx.fillStyle = lines[i].color;
      ctx.fillText(lines[i].text, blockX + pad, cursorY + (lineHeight - lines[i].fontSize) / 2);
      cursorY += lineHeight + gap;
    }
    ctx.restore();
  }

  private static wrapText(ctx: OffscreenCanvasRenderingContext2D, text: string,
    maxWidth: number, maxLines: number): Array<string> {
    const result: Array<string> = [];
    if (maxWidth <= 0 || maxLines <= 0) {
      result.push(text);
      return result;
    }
    let current = '';
    for (let i = 0; i < text.length; i++) {
      const ch = text.charAt(i);
      const candidate = current + ch;
      if (result.length < maxLines - 1 && current.length > 0 &&
        ctx.measureText(candidate).width > maxWidth) {
        result.push(current);
        current = ch;
      } else {
        current = candidate;
      }
    }
    if (current.length > 0) {
      result.push(current);
    }
    return result;
  }

  private static canvasFont(size: number, family: string): string {
    const safe = family.length > 0 ? family : 'sans-serif';
    const quoted = safe.indexOf(' ') >= 0 ? `"${safe}"` : safe;
    return `${size}px ${quoted}`;
  }

  private static async drawLogo(ctx: OffscreenCanvasRenderingContext2D, input: WmCompositeInput,
    width: number, height: number): Promise<void> {
    if (input.logoType !== WmLogoType.LOGO || input.logoPath.length === 0) {
      return;
    }
    const logoPixelMap = await WmComposer.decodePixelMap(input.logoPath);
    if (logoPixelMap === undefined) {
      return;
    }
    const logoSize = Math.round(width * WmLayout.LOGO_SIZE_RATIO);
    const cx = WmUtils.clamp(input.logoRatioX * width, 0, Math.max(0, width - logoSize));
    const cy = WmUtils.clamp(input.logoRatioY * height, 0, Math.max(0, height - logoSize));
    ctx.shadowColor = 'rgba(0, 0, 0, 0.4)';
    ctx.shadowBlur = 6;
    ctx.drawImage(logoPixelMap, cx, cy, logoSize, logoSize);
    ctx.shadowBlur = 0;
    logoPixelMap.release();
  }

  static async decodePixelMap(path: string): Promise<image.PixelMap | undefined> {
    try {
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      try {
        const source = image.createImageSource(file.fd);
        return await source.createPixelMap();
      } finally {
        fileIo.closeSync(file);
      }
    } catch (error) {
      return undefined;
    }
  }

  /**
   * 将合成后的 PixelMap 编码为 JPEG 临时文件，返回文件路径。
   */
  static async encodeJpeg(context: Context, pixelMap: image.PixelMap, quality: number,
    prefix: string): Promise<string> {
    const savePath = `${context.filesDir}/${prefix}${Date.now()}.jpg`;
    const file = fileIo.openSync(savePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
    const packer = image.createImagePacker();
    try {
      const options: image.PackingOption = { format: 'image/jpeg', quality: quality };
      await packer.packToFile(pixelMap, file.fd, options);
    } finally {
      fileIo.closeSync(file);
      packer.release();
    }
    return savePath;
  }

  /**
   * 将已编码的 JPEG 文件保存到系统图库。
   */
  static async saveToGallery(context: Context, filePath: string): Promise<void> {
    const helper = photoAccessHelper.getPhotoAccessHelper(context);
    const request = photoAccessHelper.MediaAssetChangeRequest.createImageAssetRequest(context,
      fileUri.getUriFromPath(filePath));
    await helper.applyChanges(request);
  }

  /**
   * 从已编码的 JPEG 复制一份本地副本，用于取景页“最近拍摄”缩略入口。
   */
  static async copyLocalCopy(context: Context, sourcePath: string): Promise<string> {
    const path = `${context.filesDir}/wm_recent_${Date.now()}.jpg`;
    const source = fileIo.openSync(sourcePath, fileIo.OpenMode.READ_ONLY);
    const dest = fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
    try {
      fileIo.copyFileSync(source.fd, dest.fd);
    } finally {
      fileIo.closeSync(source);
      fileIo.closeSync(dest);
    }
    return path;
  }
}
