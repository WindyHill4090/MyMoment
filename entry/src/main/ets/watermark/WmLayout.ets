/**
 * 水印排版比例常量：预览（取景页 / 确认页）与最终合成图（WmComposer）共用，
 * 保证水印位置、字号、比例在预览与成片之间保持一致。
 * 所有尺寸比例均相对照片宽度（或预览区域宽度）计算。
 */
export class WmLayout {
  // 固定信息（时间 / 地点）排版比例。
  static readonly FIXED_FONT_RATIO: number = 0.026;
  // 地址字体与最大宽度比例（最多三行完整显示）。
  static readonly ADDRESS_FONT_RATIO: number = 0.034;
  static readonly ADDRESS_MAX_WIDTH_RATIO: number = 0.72;
  static readonly FIXED_PAD_RATIO: number = 0.012;
  static readonly FIXED_GAP_RATIO: number = 0.004;
  static readonly FIXED_RADIUS_RATIO: number = 0.012;
  static readonly FIXED_X_RATIO: number = 0.03;
  static readonly FIXED_BOTTOM_RATIO: number = 0.14;
  // 企业 Logo 尺寸比例（相对照片宽度）。
  static readonly LOGO_SIZE_RATIO: number = 0.12;
  // 企业标识拖动范围上限（相对宽 / 高）。
  static readonly MAX_RATIO_X: number = 0.92;
  static readonly MAX_RATIO_Y: number = 0.9;
  // 水印文字行高（相对字号），预览与成片共用。
  static readonly LINE_HEIGHT_RATIO: number = 1.2;
  // 取景框宽高比（宽 / 高），与 4:3 拍照输出一致。
  static readonly PREVIEW_ASPECT_RATIO: number = 3 / 4;
}
