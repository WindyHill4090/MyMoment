import { preferences } from '@kit.ArkData';
import { fileIo } from '@kit.CoreFileKit';
import { Context } from '@kit.AbilityKit';

/**
 * 企业标识类型：Logo 与文字二选一，二者只能启用一个。
 */
export enum WmLogoType {
  LOGO = 'logo',
  TEXT = 'text'
}

/**
 * 水印设置模型。
 * 固定的时间、地点不可编辑；企业标识（Logo 或文字）可编辑、可拖动。
 */
export class WmSettings {
  logoType: WmLogoType = WmLogoType.TEXT;
  // Logo 模式：企业 Logo 本地文件路径。
  logoPath: string = '';
  // 文字模式：企业文字内容，与时间、地点合并到同一个水印文字框内。
  customText: string = '';
  // 文字模式：字号比例（相对照片宽度），与合成时保持一致。
  textFontSize: number = 0.045;
  // 文字模式：企业文字字体。
  textFontFamily: string = 'sans-serif';
  // 水印文字框颜色（时间、地点、企业文字统一使用），默认白色配深色底。
  textColor: string = '#FFFFFF';
  // 水印文字框在照片中的相对位置，范围 [0, 1)。
  wmRatioX: number = 0.03;
  wmRatioY: number = 0.72;
  // 企业 Logo 在照片中的相对位置，范围 [0, 1)。
  logoRatioX: number = 0.03;
  logoRatioY: number = 0.05;
  // 水印文字框整体缩放比例（取景时双指捏合调整），范围 [0.5, 3]。
  wmScale: number = 1;
  // 水印文字框旋转角度（度），范围 [-180, 180]。
  wmRotation: number = 0;
  // 水印框圆角半径比例（相对照片宽度）。
  wmRadiusRatio: number = 0.012;
  // 毛玻璃模糊强度比例（相对照片宽度）。
  wmBlurRatio: number = 0.03;
}

export interface WmFontFamilyOption {
  label: string;
  value: string;
}

export const WM_FONT_FAMILIES: Array<WmFontFamilyOption> = [
  { label: '默认', value: 'sans-serif' },
  { label: '鸿蒙', value: 'HarmonyOS Sans' },
  { label: '衬线', value: 'serif' },
  { label: '等宽', value: 'monospace' }
];

export const WM_FONT_SIZE_MIN: number = 0.02;
export const WM_FONT_SIZE_MAX: number = 0.1;

/**
 * 文字颜色预设。
 */
export const WM_TEXT_COLORS: Array<string> = ['#FFFFFF', '#000000', '#FFD700', '#FF4D4F', '#1890FF'];

/**
 * 文字模式最大字数。
 */
export const WM_TEXT_MAX_LENGTH: number = 20;

export class WmSettingsStore {
  private static readonly PREF_NAME: string = 'wm_settings';
  static readonly MIN_SCALE: number = 0.5;
  static readonly MAX_SCALE: number = 3;
  static readonly MIN_ROTATION: number = -180;
  static readonly MAX_ROTATION: number = 180;
  static readonly MIN_RADIUS: number = 0;
  static readonly MAX_RADIUS: number = 0.05;
  static readonly MIN_BLUR: number = 0;
  static readonly MAX_BLUR: number = 0.08;
  private static readonly KEY_LOGO_TYPE: string = 'logo_type';
  private static readonly KEY_LOGO_PATH: string = 'logo_path';
  private static readonly KEY_CUSTOM_TEXT: string = 'custom_text';
  private static readonly KEY_TEXT_FONT_SIZE: string = 'text_font_size';
  private static readonly KEY_TEXT_FONT_FAMILY: string = 'text_font_family';
  private static readonly KEY_TEXT_COLOR: string = 'text_color';
  private static readonly KEY_RATIO_X: string = 'wm_ratio_x';
  private static readonly KEY_RATIO_Y: string = 'wm_ratio_y';
  private static readonly KEY_LOGO_RATIO_X: string = 'logo_ratio_x';
  private static readonly KEY_LOGO_RATIO_Y: string = 'logo_ratio_y';
  private static readonly KEY_WM_SCALE: string = 'wm_scale';
  private static readonly KEY_WM_ROTATION: string = 'wm_rotation';
  private static readonly KEY_WM_RADIUS: string = 'wm_radius';
  private static readonly KEY_WM_BLUR: string = 'wm_blur';

  static async load(context: Context): Promise<WmSettings> {
    const settings = new WmSettings();
    try {
      const pref = await preferences.getPreferences(context, WmSettingsStore.PREF_NAME);

      const logoTypeVal = pref.getSync(WmSettingsStore.KEY_LOGO_TYPE, WmLogoType.TEXT as string);
      if (typeof logoTypeVal === 'string') {
        if (logoTypeVal === WmLogoType.LOGO) {
          settings.logoType = WmLogoType.LOGO;
        } else {
          settings.logoType = WmLogoType.TEXT;
        }
      }

      const logoPathVal = pref.getSync(WmSettingsStore.KEY_LOGO_PATH, '');
      if (typeof logoPathVal === 'string') {
        settings.logoPath = logoPathVal;
      }

      const customTextVal = pref.getSync(WmSettingsStore.KEY_CUSTOM_TEXT, '');
      if (typeof customTextVal === 'string') {
        settings.customText = customTextVal;
      }

      const textFontSizeVal = pref.getSync(WmSettingsStore.KEY_TEXT_FONT_SIZE, 0.045);
      if (typeof textFontSizeVal === 'number') {
        settings.textFontSize = WmUtils.clamp(textFontSizeVal, WM_FONT_SIZE_MIN, WM_FONT_SIZE_MAX);
      }

      const textFontFamilyVal = pref.getSync(WmSettingsStore.KEY_TEXT_FONT_FAMILY, 'sans-serif');
      if (typeof textFontFamilyVal === 'string' && textFontFamilyVal.length > 0) {
        settings.textFontFamily = textFontFamilyVal;
      }

      const textColorVal = pref.getSync(WmSettingsStore.KEY_TEXT_COLOR, '#FFFFFF');
      if (typeof textColorVal === 'string') {
        settings.textColor = textColorVal;
      }

      const ratioXVal = pref.getSync(WmSettingsStore.KEY_RATIO_X, 0.03);
      if (typeof ratioXVal === 'number') {
        settings.wmRatioX = ratioXVal;
      }

      const ratioYVal = pref.getSync(WmSettingsStore.KEY_RATIO_Y, 0.72);
      if (typeof ratioYVal === 'number') {
        settings.wmRatioY = ratioYVal;
      }

      const logoRatioXVal = pref.getSync(WmSettingsStore.KEY_LOGO_RATIO_X, 0.03);
      if (typeof logoRatioXVal === 'number') {
        settings.logoRatioX = logoRatioXVal;
      }

      const logoRatioYVal = pref.getSync(WmSettingsStore.KEY_LOGO_RATIO_Y, 0.05);
      if (typeof logoRatioYVal === 'number') {
        settings.logoRatioY = logoRatioYVal;
      }

      const wmScaleVal = pref.getSync(WmSettingsStore.KEY_WM_SCALE, 1);
      if (typeof wmScaleVal === 'number') {
        settings.wmScale = WmUtils.clamp(wmScaleVal, WmSettingsStore.MIN_SCALE, WmSettingsStore.MAX_SCALE);
      }

      const wmRotationVal = pref.getSync(WmSettingsStore.KEY_WM_ROTATION, 0);
      if (typeof wmRotationVal === 'number') {
        settings.wmRotation = WmUtils.clamp(wmRotationVal, WmSettingsStore.MIN_ROTATION, WmSettingsStore.MAX_ROTATION);
      }

      const wmRadiusVal = pref.getSync(WmSettingsStore.KEY_WM_RADIUS, 0.012);
      if (typeof wmRadiusVal === 'number') {
        settings.wmRadiusRatio = WmUtils.clamp(wmRadiusVal, WmSettingsStore.MIN_RADIUS, WmSettingsStore.MAX_RADIUS);
      }

      const wmBlurVal = pref.getSync(WmSettingsStore.KEY_WM_BLUR, 0.03);
      if (typeof wmBlurVal === 'number') {
        settings.wmBlurRatio = WmUtils.clamp(wmBlurVal, WmSettingsStore.MIN_BLUR, WmSettingsStore.MAX_BLUR);
      }
    } catch (error) {
    }
    return settings;
  }

  static async save(context: Context, settings: WmSettings): Promise<void> {
    try {
      const pref = await preferences.getPreferences(context, WmSettingsStore.PREF_NAME);
      pref.putSync(WmSettingsStore.KEY_LOGO_TYPE, settings.logoType as string);
      pref.putSync(WmSettingsStore.KEY_LOGO_PATH, settings.logoPath);
      pref.putSync(WmSettingsStore.KEY_CUSTOM_TEXT, settings.customText);
      pref.putSync(WmSettingsStore.KEY_TEXT_FONT_SIZE, settings.textFontSize);
      pref.putSync(WmSettingsStore.KEY_TEXT_FONT_FAMILY, settings.textFontFamily);
      pref.putSync(WmSettingsStore.KEY_TEXT_COLOR, settings.textColor);
      pref.putSync(WmSettingsStore.KEY_RATIO_X, settings.wmRatioX);
      pref.putSync(WmSettingsStore.KEY_RATIO_Y, settings.wmRatioY);
      pref.putSync(WmSettingsStore.KEY_LOGO_RATIO_X, settings.logoRatioX);
      pref.putSync(WmSettingsStore.KEY_LOGO_RATIO_Y, settings.logoRatioY);
      pref.putSync(WmSettingsStore.KEY_WM_SCALE, settings.wmScale);
      pref.putSync(WmSettingsStore.KEY_WM_ROTATION, settings.wmRotation);
      pref.putSync(WmSettingsStore.KEY_WM_RADIUS, settings.wmRadiusRatio);
      pref.putSync(WmSettingsStore.KEY_WM_BLUR, settings.wmBlurRatio);
      await pref.flush();
    } catch (error) {
    }
  }
}

/**
 * 最近拍摄照片记录：仅记录本应用拍摄并保存的本地副本路径，用于取景页缩略入口。
 */
export class WmRecentStore {
  private static readonly PREF_NAME: string = 'wm_recent';
  private static readonly KEY_PATHS: string = 'recent_paths';
  private static readonly MAX_COUNT: number = 6;

  static async list(context: Context): Promise<Array<string>> {
    try {
      const pref = await preferences.getPreferences(context, WmRecentStore.PREF_NAME);
      const val = pref.getSync(WmRecentStore.KEY_PATHS, '');
      if (typeof val === 'string' && val.length > 0) {
        const parsed = JSON.parse(val) as Array<string>;
        return parsed;
      }
    } catch (error) {
    }
    return [];
  }

  static async push(context: Context, path: string): Promise<Array<string>> {
    const current = await WmRecentStore.list(context);
    const next = [path].concat(current.filter((item: string) => item !== path));
    const trimmed = next.slice(0, WmRecentStore.MAX_COUNT);
    const removed = next.slice(WmRecentStore.MAX_COUNT);
    for (let i = 0; i < removed.length; i++) {
      try {
        fileIo.unlinkSync(removed[i]);
      } catch (error) {
      }
    }
    try {
      const pref = await preferences.getPreferences(context, WmRecentStore.PREF_NAME);
      pref.putSync(WmRecentStore.KEY_PATHS, JSON.stringify(trimmed));
      await pref.flush();
    } catch (error) {
    }
    return trimmed;
  }

  static async remove(context: Context, path: string): Promise<Array<string>> {
    const current = await WmRecentStore.list(context);
    const next = current.filter((item: string) => item !== path);
    try {
      fileIo.unlinkSync(path);
    } catch (error) {
    }
    try {
      const pref = await preferences.getPreferences(context, WmRecentStore.PREF_NAME);
      pref.putSync(WmRecentStore.KEY_PATHS, JSON.stringify(next));
      await pref.flush();
    } catch (error) {
    }
    return next;
  }
}

export class WmTimeUtil {
  static formatNow(): string {
    const now = new Date();
    const year = now.getFullYear();
    const month = WmTimeUtil.pad(now.getMonth() + 1);
    const day = WmTimeUtil.pad(now.getDate());
    const hour = WmTimeUtil.pad(now.getHours());
    const minute = WmTimeUtil.pad(now.getMinutes());
    const second = WmTimeUtil.pad(now.getSeconds());
    return `${year}-${month}-${day} ${hour}:${minute}:${second}`;
  }

  private static pad(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }
}

export class WmUtils {
  static clamp(value: number, min: number, max: number): number {
    if (value < min) {
      return min;
    }
    if (value > max) {
      return max;
    }
    return value;
  }
}

/**
 * 水印文字与底色对比度工具：浅色文字配深色底，深色文字配浅色底，
 * 保证预览、确认页与成片在任意照片背景下都能看清文字。
 */
export class WmColorUtil {
  static isLightColor(color: string): boolean {
    if (color.length !== 7 || color.charAt(0) !== '#') {
      return true;
    }
    const r = Number.parseInt(color.substring(1, 3), 16);
    const g = Number.parseInt(color.substring(3, 5), 16);
    const b = Number.parseInt(color.substring(5, 7), 16);
    if (Number.isNaN(r) || Number.isNaN(g) || Number.isNaN(b)) {
      return true;
    }
    return 0.299 * r + 0.587 * g + 0.114 * b > 150;
  }

  static panelColorFor(textColor: string, glass: boolean = false): string {
    if (WmColorUtil.isLightColor(textColor)) {
      return glass ? 'rgba(0, 0, 0, 0.3)' : 'rgba(0, 0, 0, 0.45)';
    }
    return glass ? 'rgba(255, 255, 255, 0.62)' : 'rgba(255, 255, 255, 0.82)';
  }

  static glassBorderFor(textColor: string): string {
    return WmColorUtil.isLightColor(textColor) ? 'rgba(255, 255, 255, 0.35)' : 'rgba(0, 0, 0, 0.12)';
  }
}
