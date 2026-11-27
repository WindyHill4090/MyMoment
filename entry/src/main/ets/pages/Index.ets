import { router, curves, display } from '@kit.ArkUI';
import { displaySync } from '@kit.ArkGraphics2D';
import { sensor } from '@kit.SensorServiceKit';
import { hdsEffect } from '@kit.UIDesignKit';
import { camera } from '@kit.CameraKit';
import { fileUri } from '@kit.CoreFileKit';
import { abilityAccessCtrl, Context } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CameraController } from '../camera/CameraController';
import { WmLocationHelper } from '../watermark/WmLocationHelper';
import {
  WmSettings,
  WmSettingsStore,
  WmLogoType,
  WmTimeUtil,
  WmUtils,
  WmRecentStore,
  WmColorUtil
} from '../watermark/WmSettingsStore';
import { WmLayout } from '../watermark/WmLayout';
import { SettingsPanel } from '../components/SettingsPanel';
import { AlbumPanel } from '../components/AlbumPanel';
import { ConfirmPageParams } from './PageParams';
import { Haptics } from '../utils/Haptics';

interface FlyItemState {
  scale: number;
  opacity: number;
  offsetX: number;
  offsetY: number;
  blur: number;
}

function createFlyStates(): Array<FlyItemState> {
  const states: Array<FlyItemState> = [];
  for (let i = 0; i < 4; i++) {
    const state: FlyItemState = { scale: 0.2, opacity: 0, offsetX: 0, offsetY: 0, blur: 20 };
    states.push(state);
  }
  return states;
}

@Entry
@Component
struct Index {
  @State locationState: string = '正在获取位置...';
  @State addressStr: string = '';
  @State coordinateStr: string = '';
  @State logoType: WmLogoType = WmLogoType.TEXT;
  @State logoPath: string = '';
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
  @State pressedKey: string = '';
  @State areaW: number = 0;
  @State areaH: number = 0;
  @State stageW: number = 0;
  @State stageH: number = 0;
  @State cameraReady: boolean = false;
  @State cameraError: string = '';
  @State flashLabel: string = '关';
  @State hasFlash: boolean = false;
  @State zoomBarFading: boolean = false;
  @State isFront: boolean = false;
  @State shooting: boolean = false;
  @State draggingText: boolean = false;
  @State draggingLogo: boolean = false;
  @State recentUri: string = '';
  @State recentPaths: Array<string> = [];
  @State previewUri: string = '';
  @State showRecent: boolean = false;
  @State showWatermarkMenu: boolean = false;
  @State splashVisible: boolean = true;
  @State splashOpacity: number = 1;
  @State splashBlur: number = 50;
  @State splashIconScale: number = 0.86;
  @State splashIconOpacity: number = 0;
  @State showAlbum: boolean = false;
  @State zoomRatio: number = 1;
  @State barW: number = 0;
  @State zoomMin: number = 1;
  @State zoomMax: number = 1;
  @State rootW: number = 0;
  @State rootH: number = 0;
  @State uiRotation: number = 0;
  @State flyStates: Array<FlyItemState> = createFlyStates();

  private appContext: Context | undefined = undefined;
  private xComponentController: XComponentController = new XComponentController();
  private cameraController: CameraController = new CameraController();
  private surfaceId: string = '';
  private cameraGranted: boolean = false;
  private cameraRunning: boolean = false;
  private boxW: number = 0;
  private boxH: number = 0;
  private textDragStartX: number = 0;
  private textDragStartY: number = 0;
  private rotateStartAngle: number = 0;
  private scaleStartValue: number = 1;
  private logoDragStartX: number = 0;
  private logoDragStartY: number = 0;
  private pinchStartZoom: number = 1;
  private barStartProgress: number = 0;
  private presetCache: Array<number> = [];
  private presetKeyMin: number = -1;
  private presetKeyMax: number = -1;
  private zoomAnimTimer: number = -1;
  private zoomSync: displaySync.DisplaySync | undefined = undefined;
  private splashTimer: number = -1;
  private flyCenterX: Array<number> = [0, 0, 0, 0];
  private flyCenterY: Array<number> = [0, 0, 0, 0];
  private flyTimers: Array<number> = [];
  private flyPlayed: boolean = false;
  private lastFlipAt: number = 0;
  private switching: boolean = false;


  aboutToAppear(): void {
    this.startRotationListener();
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    this.appContext = context;
    this.refreshLocation();
    this.requestCameraPermission();
    this.splashTimer = setTimeout(() => {
      this.dismissSplash();
    }, 600);
  }

  onPageShow(): void {
    this.loadSettings();
    this.loadRecent();
    this.tryStartCamera();
    if (AppStorage.get<boolean>('appReturnFromBackground') === true) {
      AppStorage.setOrCreate('appReturnFromBackground', false);
      this.replayFlyIn();
    }
  }

  onPageHide(): void {
    this.pauseCamera();
  }

  aboutToDisappear(): void {
    this.pauseCamera();
    this.stopFlyIn();
    this.stopRotationListener();
    if (this.splashTimer >= 0) {
      clearTimeout(this.splashTimer);
      this.splashTimer = -1;
    }
  }

  private startRotationListener(): void {
    try {
      sensor.on(sensor.SensorId.GRAVITY, (data: sensor.GravityResponse) => {
        this.updateUiRotation(data.x, data.y);
      });
    } catch (e) {
    }
  }

  private stopRotationListener(): void {
    try {
      sensor.off(sensor.SensorId.GRAVITY);
    } catch (e) {
    }
  }

  private updateUiRotation(x: number, y: number): void {
    const raw = 90 - Math.round(Math.atan2(y, -x) / Math.PI * 180);
    const degree = raw >= 0 ? raw % 360 : raw % 360 + 360;
    const nearest = (Math.round(degree / 90) * 90) % 360;
    const angle = (360 - nearest) % 360;
    let diff = Math.abs(degree - nearest);
    if (diff > 180) {
      diff = 360 - diff;
    }
    if (diff <= 35 && angle !== this.uiRotation) {
      try {
        this.getUIContext().animateTo({
          duration: 200,
          curve: Curve.EaseOut
        }, () => {
          this.uiRotation = angle;
        });
      } catch (e) {
        this.uiRotation = angle;
      }
    }
  }

  private dismissSplash(): void {
    this.splashTimer = -1;
    this.startFlyIn();
    this.getUIContext().animateTo({
      duration: 520,
      curve: Curve.EaseOut
    }, () => {
      this.splashOpacity = 0;
      this.splashBlur = 0;
    });
    this.getUIContext().animateTo({
      duration: 620,
      curve: Curve.EaseInOut,
      onFinish: () => {
        this.splashVisible = false;
      }
    }, () => {
      this.splashIconScale = 10;
      this.splashIconOpacity = 0;
    });
  }

  private recordFlyCenter(index: number, area: Area): void {
    if (index < 0 || index >= this.flyCenterX.length) {
      return;
    }
    if (Math.abs(this.flyStates[index].offsetX) > 0.5 || Math.abs(this.flyStates[index].offsetY) > 0.5) {
      return;
    }
    this.flyCenterX[index] = Number(area.globalPosition.x) + Number(area.width) / 2;
    this.flyCenterY[index] = Number(area.globalPosition.y) + Number(area.height) / 2;
  }

  private stopFlyIn(): void {
    for (let i = 0; i < this.flyTimers.length; i++) {
      clearTimeout(this.flyTimers[i]);
    }
    this.flyTimers = [];
  }

  private startFlyIn(): void {
    if (this.flyPlayed) {
      return;
    }
    this.flyPlayed = true;
    const width = this.rootW > 0 ? this.rootW : 400;
    const height = this.rootH > 0 ? this.rootH : 800;
    const centerX = width / 2;
    const centerY = height / 2;
    const count = this.flyStates.length;
    const initial: Array<FlyItemState> = [];
    const distances: Array<number> = [];
    for (let i = 0; i < count; i++) {
      const itemX = this.flyCenterX[i] > 0 ? this.flyCenterX[i] : centerX;
      const itemY = this.flyCenterY[i] > 0 ? this.flyCenterY[i] : centerY;
      const dx = itemX - centerX;
      const dy = itemY - centerY;
      const state: FlyItemState = {
        scale: 0.2,
        opacity: 0,
        offsetX: (centerX - itemX) * 0.65,
        offsetY: (centerY - itemY) * 0.65,
        blur: i === 1 ? 0 : 20
      };
      initial.push(state);
      distances.push(Math.sqrt(dx * dx + dy * dy));
    }
    this.flyStates = initial;
    const order: Array<number> = [];
    for (let i = 0; i < count; i++) {
      order.push(i);
    }
    order.sort((a: number, b: number) => distances[a] - distances[b]);
    for (let rank = 0; rank < order.length; rank++) {
      const index = order[rank];
      const timer = setTimeout(() => {
        this.getUIContext().animateTo({
          duration: 520,
          curve: curves.springMotion(0.5, 0.82)
        }, () => {
          const finalState: FlyItemState = {
            scale: 1,
            opacity: 1,
            offsetX: 0,
            offsetY: 0,
            blur: 0
          };
          this.flyStates[index] = finalState;
        });
      }, 40 + rank * 40);
      this.flyTimers.push(timer);
    }
  }

  replayFlyIn(): void {
    this.stopFlyIn();
    this.flyPlayed = false;
    this.startFlyIn();
  }

  private async requestCameraPermission(): Promise<void> {
    if (this.appContext === undefined) {
      return;
    }
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(this.appContext, ['ohos.permission.CAMERA']);
      this.cameraGranted = result.authResults.length > 0 && result.authResults[0] === 0;
    } catch (error) {
      this.cameraGranted = false;
    }
    if (!this.cameraGranted) {
      this.cameraError = '未获得相机权限';
    } else {
      this.tryStartCamera();
    }
  }

  private async loadSettings(): Promise<void> {
    if (this.appContext === undefined) {
      return;
    }
    const loaded = await WmSettingsStore.load(this.appContext);
    this.logoType = loaded.logoType;
    this.logoPath = loaded.logoPath;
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
  }

  private async loadRecent(): Promise<void> {
    if (this.appContext === undefined) {
      return;
    }
    const list = await WmRecentStore.list(this.appContext);
    this.recentPaths = list;
    if (list.length > 0) {
      this.recentUri = fileUri.getUriFromPath(list[0]);
    } else {
      this.recentUri = '';
    }
  }

  private persistSettings(): void {
    if (this.appContext === undefined) {
      return;
    }
    const settings = new WmSettings();
    settings.logoType = this.logoType;
    settings.logoPath = this.logoPath;
    settings.customText = this.customText;
    settings.textFontSize = this.textFontSize;
    settings.textFontFamily = this.textFontFamily;
    settings.textColor = this.textColor;
    settings.wmRatioX = this.wmRatioX;
    settings.wmRatioY = this.wmRatioY;
    settings.logoRatioX = this.logoRatioX;
    settings.logoRatioY = this.logoRatioY;
    settings.wmScale = this.wmScale;
    settings.wmRotation = this.wmRotation;
    settings.wmRadiusRatio = this.wmRadiusRatio;
    settings.wmBlurRatio = this.wmBlurRatio;
    WmSettingsStore.save(this.appContext, settings);
  }

  private async refreshLocation(): Promise<void> {
    if (this.appContext === undefined) {
      return;
    }
    this.locationState = '正在获取位置...';
    const result = await WmLocationHelper.refreshLocation(this.appContext);
    if (result.status === 'unauthorized') {
      this.locationState = '定位未授权';
      this.addressStr = '';
      this.coordinateStr = '';
    } else if (result.status === 'failed') {
      this.locationState = '位置获取失败';
      this.addressStr = '';
      this.coordinateStr = '';
    } else {
      this.locationState = '定位成功';
      this.addressStr = result.address;
      this.coordinateStr = result.coordinate;
    }
  }

  private watermarkAddress(): string {
    return this.locationState === '定位成功' ? this.addressStr : '位置未获取';
  }

  private async tryStartCamera(): Promise<void> {
    if (this.appContext === undefined || this.surfaceId.length === 0 ||
      !this.cameraGranted || this.cameraRunning) {
      return;
    }
    try {
      await this.cameraController.start(this.appContext, this.surfaceId);
      this.cameraRunning = true;
      this.cameraReady = true;
      this.cameraError = '';
      this.hasFlash = this.cameraController.hasFlash();
      this.zoomRatio = 1;
      this.updateZoomRange();
    } catch (error) {
      this.cameraError = '相机启动失败';
    }
  }

  private async pauseCamera(): Promise<void> {
    this.stopZoomAnimation();
    if (!this.cameraRunning) {
      return;
    }
    await this.cameraController.release();
    this.cameraRunning = false;
    this.cameraReady = false;
  }

  private updateZoomRange(): void {
    const range = this.cameraController.getZoomRatioRange();
    if (range.length >= 2) {
      this.zoomMin = range[0];
      this.zoomMax = range[range.length - 1];
    }
    if (this.zoomMin <= 0) {
      this.zoomMin = 1;
    }
    if (this.zoomMax < this.zoomMin) {
      this.zoomMax = this.zoomMin;
    }
    this.zoomRatio = WmUtils.clamp(this.zoomRatio, this.zoomMin, this.zoomMax);
  }

  private applyZoom(ratio: number): void {
    const target = WmUtils.clamp(ratio, this.zoomMin, this.zoomMax);
    this.zoomRatio = target;
    this.cameraController.setZoomRatio(target);
  }

  private stopZoomAnimation(): void {
    if (this.zoomSync !== undefined) {
      try {
        this.zoomSync.stop();
      } catch (e) {
      }
      this.zoomSync = undefined;
    }
    if (this.zoomAnimTimer >= 0) {
      clearInterval(this.zoomAnimTimer);
      this.zoomAnimTimer = -1;
    }
  }

  private animateZoomTo(ratio: number): void {
    const dest = WmUtils.clamp(ratio, this.zoomMin, this.zoomMax);
    const start = this.zoomRatio;
    if (Math.abs(dest - start) < 0.01) {
      this.applyZoom(dest);
      return;
    }
    const started = this.cameraController.smoothZoomTo(dest, (duration: number) => {
      this.animateZoomBar(dest, duration);
    });
    if (!started) {
      this.applyZoom(dest);
    }
  }

  private animateZoomBar(dest: number, durationMs: number): void {
    this.stopZoomAnimation();
    const start = this.zoomRatio;
    if (durationMs <= 0 || Math.abs(dest - start) < 0.001) {
      this.zoomRatio = dest;
      return;
    }
    const totalMs = Math.max(1, Math.round(durationMs * 1.2));
    const durationNs = totalMs * 1000000;
    let fps = 60;
    try {
      fps = WmUtils.clamp(Math.round(display.getDefaultDisplaySync().refreshRate), 60, 120);
    } catch (e) {
      fps = 60;
    }
    try {
      const sync = displaySync.create();
      this.zoomSync = sync;
      sync.setExpectedFrameRateRange({ expected: fps, min: 0, max: fps });
      let startTs = -1;
      sync.on('frame', (info: displaySync.IntervalInfo) => {
        if (startTs < 0) {
          startTs = info.timestamp;
        }
        const progress = WmUtils.clamp((info.timestamp - startTs) / durationNs, 0, 1);
        this.zoomRatio = start + (dest - start) * this.zoomCurve(progress);
        if (progress >= 1) {
          this.stopZoomAnimation();
          this.zoomRatio = dest;
        }
      });
      sync.start();
      return;
    } catch (e) {
      this.zoomSync = undefined;
    }
    const startTime = Date.now();
    const interval = Math.max(6, Math.round(1000 / fps));
    this.zoomAnimTimer = setInterval(() => {
      const progress = WmUtils.clamp((Date.now() - startTime) / totalMs, 0, 1);
      this.zoomRatio = start + (dest - start) * this.zoomCurve(progress);
      if (progress >= 1) {
        this.stopZoomAnimation();
        this.zoomRatio = dest;
      }
    }, interval);
  }

  private zoomCurve(progress: number): number {
    const t = WmUtils.clamp(progress, 0, 1);
    return 1 - (1 - t) * (1 - t) * (1 - t);
  }

  private zoomPresets(): Array<number> {
    if (this.presetKeyMin === this.zoomMin && this.presetKeyMax === this.zoomMax &&
      this.presetCache.length > 0) {
      return this.presetCache;
    }
    const presets: Array<number> = [];
    if (this.zoomMin < 0.999) {
      presets.push(this.zoomMin);
    }
    presets.push(1);
    const levels: Array<number> = [2, 4, 10];
    for (let i = 0; i < levels.length; i++) {
      if (this.zoomMax >= levels[i] - 0.001) {
        presets.push(levels[i]);
      }
    }
    this.presetCache = presets;
    this.presetKeyMin = this.zoomMin;
    this.presetKeyMax = this.zoomMax;
    return presets;
  }

  private presetLabel(ratio: number): string {
    if (this.zoomMin < 0.999 && Math.abs(ratio - this.zoomMin) < 0.001) {
      return 'W';
    }
    if (ratio === Math.floor(ratio)) {
      return `X${ratio}`;
    }
    return `X${ratio.toFixed(1)}`;
  }

  private nearestPreset(): number {
    const presets = this.zoomPresets();
    let best = presets[0];
    let bestDiff = Math.abs(this.zoomRatio - best);
    for (let i = 1; i < presets.length; i++) {
      const diff = Math.abs(this.zoomRatio - presets[i]);
      if (diff < bestDiff) {
        best = presets[i];
        bestDiff = diff;
      }
    }
    return best;
  }

  private isPresetActive(ratio: number): boolean {
    return this.nearestPreset() === ratio;
  }

  private barFillWidth(): number {
    if (this.barW <= 0) {
      return 0;
    }
    const travel = Math.max(0, this.barW - 28);
    return Math.min(this.barW, this.barProgress() * travel + 14);
  }

  private barStopX(ratio: number): number {
    const presets = this.zoomPresets();
    if (presets.length <= 1 || this.barW <= 0) {
      return 14;
    }
    const index = presets.indexOf(ratio);
    if (index < 0) {
      return 14;
    }
    const travel = Math.max(0, this.barW - 28);
    return (index / (presets.length - 1)) * travel + 14;
  }

  private barProgress(): number {
    const presets = this.zoomPresets();
    if (presets.length <= 1) {
      return 0;
    }
    if (this.zoomRatio <= presets[0]) {
      return 0;
    }
    for (let i = 0; i < presets.length - 1; i++) {
      const from = presets[i];
      const to = presets[i + 1];
      if (this.zoomRatio <= to) {
        const local = WmUtils.clamp((this.zoomRatio - from) / (to - from), 0, 1);
        return (i + local) / (presets.length - 1);
      }
    }
    return 1;
  }

  private barRatioAt(progress: number): number {
    const presets = this.zoomPresets();
    if (presets.length === 0) {
      return 1;
    }
    if (presets.length === 1) {
      return presets[0];
    }
    const position = WmUtils.clamp(progress, 0, 1) * (presets.length - 1);
    const index = Math.min(Math.floor(position), presets.length - 2);
    const local = position - index;
    return presets[index] + (presets[index + 1] - presets[index]) * local;
  }

  private glow(key: string): VisualEffect {
    const active = this.pressedKey === key;
    return new hdsEffect.HdsEffectBuilder()
      .pointLight({
        sourceType: active ? hdsEffect.PointLightSourceType.BRIGHT : hdsEffect.PointLightSourceType.SOFT,
        illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER_CONTENT,
        options: {
          color: Color.White,
          intensity: active ? 0.9 : 0.25,
          height: 90,
          bloom: active ? 0.6 : 0.2
        }
      })
      .buildEffect();
  }

  private onGlowTouch(key: string, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.pressedKey = key;
      Haptics.tap();
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.pressedKey = '';
    }
  }

  private isInsideWatermark(x: number, y: number): boolean {
    if (this.boxW <= 0 || this.boxH <= 0) {
      return false;
    }
    const centerX = this.wmRatioX * this.areaW + this.boxW / 2;
    const centerY = this.wmRatioY * this.areaH + this.boxH / 2;
    const half = Math.max(this.boxW, this.boxH) / 2 + 12;
    const rad = -this.wmRotation * Math.PI / 180;
    const cos = Math.cos(rad);
    const sin = Math.sin(rad);
    const localX = (x - centerX) * cos - (y - centerY) * sin + centerX;
    const localY = (x - centerX) * sin + (y - centerY) * cos + centerY;
    return Math.abs(localX - centerX) <= half && Math.abs(localY - centerY) <= half;
  }

  private isInsideLogo(x: number, y: number): boolean {
    if (this.logoType !== WmLogoType.LOGO || this.logoPath.length === 0) {
      return false;
    }
    const size = this.areaW * WmLayout.LOGO_SIZE_RATIO;
    const left = this.logoRatioX * this.areaW;
    const top = this.logoRatioY * this.areaH;
    return x >= left - 12 && x <= left + size + 12 && y >= top - 12 && y <= top + size + 12;
  }

  private focusAt(x: number, y: number): void {
    if (this.isInsideWatermark(x, y) || this.isInsideLogo(x, y)) {
      return;
    }
    this.cameraController.triggerFocus();
  }

  private onPreviewClick(event: ClickEvent): void {
    this.focusAt(event.x, event.y);
  }

  private toggleFlash(): void {
    const mode = this.cameraController.toggleFlash();
    if (mode === camera.FlashMode.FLASH_MODE_OPEN) {
      this.flashLabel = '开';
    } else if (mode === camera.FlashMode.FLASH_MODE_AUTO) {
      this.flashLabel = '自动';
    } else {
      this.flashLabel = '关';
    }
  }

  private fadeZoomBar(hidden: boolean): void {
    this.getUIContext().animateTo({
      duration: hidden ? 160 : 240,
      curve: hidden ? Curve.EaseOut : Curve.EaseIn
    }, () => {
      this.zoomBarFading = hidden;
    });
  }

  private async switchCamera(): Promise<void> {
    if (!this.cameraRunning || this.cameraController.isCapturing || this.switching) {
      return;
    }
    if (Date.now() - this.lastFlipAt < 500) {
      return;
    }
    this.lastFlipAt = Date.now();
    this.switching = true;
    try {
      this.stopZoomAnimation();
      this.isFront = !this.isFront;
      this.fadeZoomBar(true);
      try {
        await this.cameraController.switchCamera();
        this.hasFlash = this.cameraController.hasFlash();
        this.cameraController.setZoomRatio(1);
        this.updateZoomRange();
        this.getUIContext().animateTo({
          duration: 220,
          curve: Curve.EaseInOut
        }, () => {
          this.zoomRatio = 1;
        });
      } catch (error) {
        this.cameraRunning = false;
        this.cameraReady = false;
        this.cameraError = '切换摄像头失败';
      }
      this.fadeZoomBar(false);
    } finally {
      this.switching = false;
    }
  }

  private async shoot(): Promise<void> {
    if (!this.cameraRunning || this.cameraController.isCapturing || this.shooting) {
      return;
    }
    this.shooting = true;
    const timeText = WmTimeUtil.formatNow();
    try {
      const path = await this.cameraController.capture();
      const params = new ConfirmPageParams();
      params.photoPath = path;
      params.timeText = timeText;
      params.addressText = this.watermarkAddress();
      params.coordinateText = this.coordinateStr;
      router.pushUrl({ url: 'pages/ConfirmPage', params: params });
    } catch (error) {
      const err = error as BusinessError;
      this.getUIContext().getPromptAction().showToast({ message: err.message });
    }
    this.shooting = false;
  }

  private openWatermarkMenu(): void {
    this.getUIContext().animateTo({ duration: 300, curve: curves.springMotion() }, () => {
      this.showWatermarkMenu = true;
    });
  }

  private closeWatermarkMenu(): void {
    this.getUIContext().animateTo({ duration: 250, curve: curves.springMotion() }, () => {
      this.showWatermarkMenu = false;
    });
    this.persistSettings();
  }

  private async openAlbum(): Promise<void> {
    await this.loadRecent();
    this.getUIContext().animateTo({ duration: 400, curve: curves.springMotion() }, () => {
      this.showAlbum = true;
    });
  }

  private closeAlbum(): void {
    this.getUIContext().animateTo({ duration: 350, curve: curves.springMotion() }, () => {
      this.showAlbum = false;
    });
  }

  private pickAlbumPhoto(path: string): void {
    this.closeAlbum();
    this.previewUri = fileUri.getUriFromPath(path);
    this.showRecent = true;
  }

  private async deleteAlbumPhoto(path: string): Promise<void> {
    if (this.appContext === undefined) {
      return;
    }
    await WmRecentStore.remove(this.appContext, path);
    await this.loadRecent();
    this.getUIContext().getPromptAction().showToast({ message: '已删除' });
  }

  @Builder
  private statusPill() {
    Row({ space: 6 }) {
      Circle()
        .width(8)
        .height(8)
        .fill(this.locationState === '定位成功' ? '#34C759' : '#FFB020')
      Text(this.locationState)
        .fontSize(13)
        .fontColor('#FFFFFF')
        .maxLines(1)
    }
    .padding({ left: 10, right: 12, top: 6, bottom: 6 })
    .borderRadius(16)
    .backgroundColor('rgba(255, 255, 255, 0.12)')
    .backdropBlur(24)
    .border({ width: 1, color: 'rgba(255, 255, 255, 0.2)' })
    .rotate({ angle: this.uiRotation })
  }

  @Builder
  private topBar() {
    Row({ space: 8 }) {
      this.statusPill()
      Blank()
      Button(this.flashLabel === '关' ? '闪光灯' : `闪光灯·${this.flashLabel}`)
        .height(32)
        .fontSize(12)
        .fontColor('#FFFFFF')
        .backgroundColor('rgba(255, 255, 255, 0.12)')
        .borderRadius(16)
        .backdropBlur(24)
        .border({ width: 1, color: 'rgba(255, 255, 255, 0.2)' })
        .opacity(this.hasFlash ? 1 : 0)
        .visualEffect(this.glow('flash'))
        .animation({ duration: 260, curve: Curve.EaseInOut })
        .enabled(this.hasFlash)
        .onTouch((event: TouchEvent) => {
          this.onGlowTouch('flash', event);
        })
        .onClick(() => {
          this.toggleFlash();
        })
        .rotate({ angle: this.uiRotation })
    }
    .alignItems(VerticalAlign.Top)
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .padding({ left: 16, right: 16, top: 14, bottom: 8 })
    .translate({ x: this.flyStates[0].offsetX, y: this.flyStates[0].offsetY })
    .scale({ x: this.flyStates[0].scale, y: this.flyStates[0].scale })
    .opacity(this.flyStates[0].opacity)
    .blur(this.flyStates[0].blur)
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.recordFlyCenter(0, newArea);
    })
  }

  @Builder
  private watermarkBox() {
    Column({ space: this.areaW * WmLayout.FIXED_GAP_RATIO * this.wmScale }) {
      Text(this.watermarkAddress())
        .fontSize(this.areaW * WmLayout.ADDRESS_FONT_RATIO * this.wmScale)
        .lineHeight(this.areaW * WmLayout.ADDRESS_FONT_RATIO * WmLayout.LINE_HEIGHT_RATIO * this.wmScale)
        .constraintSize({ maxWidth: this.areaW * WmLayout.ADDRESS_MAX_WIDTH_RATIO * this.wmScale })
        .fontColor(this.textColor)
        .maxLines(3)
      if (this.coordinateStr.length > 0) {
        Text(this.coordinateStr)
          .fontSize(this.areaW * WmLayout.FIXED_FONT_RATIO * this.wmScale)
          .lineHeight(this.areaW * WmLayout.FIXED_FONT_RATIO * WmLayout.LINE_HEIGHT_RATIO * this.wmScale)
          .fontColor(this.textColor)
          .maxLines(1)
      }
      TextClock()
        .format('yyyy-MM-dd HH:mm:ss')
        .fontSize(this.areaW * WmLayout.FIXED_FONT_RATIO * this.wmScale)
        .fontColor(this.textColor)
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
      GestureGroup(GestureMode.Parallel,
        PanGesture({ fingers: 1 })
          .onActionStart(() => {
            this.textDragStartX = this.wmRatioX;
            this.textDragStartY = this.wmRatioY;
            this.draggingText = true;
          })
          .onActionUpdate((event: GestureEvent) => {
            if (this.areaW <= 0 || this.areaH <= 0) {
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
          }),
        RotationGesture({ fingers: 2, angle: 5 })
          .onActionStart(() => {
            this.rotateStartAngle = this.wmRotation;
            this.draggingText = true;
          })
          .onActionUpdate((event: GestureEvent) => {
            this.wmRotation = WmUtils.clamp(this.rotateStartAngle + event.angle, -180, 180);
          })
          .onActionEnd(() => {
            this.draggingText = false;
            this.persistSettings();
          }),
        PinchGesture({ fingers: 2, distance: 5 })
          .onActionStart(() => {
            this.scaleStartValue = this.wmScale;
            this.draggingText = true;
          })
          .onActionUpdate((event: GestureEvent) => {
            this.wmScale = WmUtils.clamp(this.scaleStartValue * event.scale, 0.5, 3);
          })
          .onActionEnd(() => {
            this.draggingText = false;
            this.persistSettings();
          }),
        LongPressGesture({ repeat: false, duration: 500 })
          .onAction(() => {
            this.openWatermarkMenu();
          })
      )
    )
  }

  @Builder
  private logoMark() {
    if (this.logoType === WmLogoType.LOGO && this.logoPath.length > 0) {
      Image(fileUri.getUriFromPath(this.logoPath))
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
              this.logoDragStartX = this.logoRatioX;
              this.logoDragStartY = this.logoRatioY;
              this.draggingLogo = true;
            })
            .onActionUpdate((event: GestureEvent) => {
              if (this.areaW <= 0 || this.areaH <= 0) {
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
  private locationTip() {
    if (this.locationState === '定位未授权' || this.locationState === '位置获取失败') {
      Row({ space: 8 }) {
        Text(this.locationState === '定位未授权' ? '未授权定位，水印将不显示地点' : '地点获取失败，水印将不显示地点')
          .fontSize(13)
          .fontColor('#FFFFFF')
          .layoutWeight(1)
        Button('重试')
          .height(28)
          .fontSize(12)
          .onClick(() => {
            Haptics.tap();
            this.refreshLocation();
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .borderRadius(8)
      .backgroundColor('rgba(0, 0, 0, 0.5)')
      .rotate({ angle: this.uiRotation })
    }
  }

  @Builder
  private shutter() {
    Stack() {
      Circle()
        .width(72)
        .height(72)
        .fill('#00000000')
        .stroke('rgba(255, 255, 255, 0.8)')
        .strokeWidth(4)
      Circle()
        .width(60)
        .height(60)
        .fill('rgba(255, 255, 255, 0.55)')
    }
    .width(72)
    .height(72)
    .clip(true)
    .borderRadius(36)
    .backdropBlur(30)
    .border({ width: 1, color: 'rgba(255, 255, 255, 0.35)' })
    .visualEffect(this.glow('shutter'))
    .animation({ duration: 300, curve: Curve.Smooth })
    .onTouch((event: TouchEvent) => {
      this.onGlowTouch('shutter', event);
    })
    .onClick(() => {
      this.shoot();
    })
  }

  @Builder
  private bottomBar() {
    Row() {
      Column() {
        Text('⟳')
          .fontSize(20)
          .fontColor('#FFFFFF')
                  .offset({ x: 1, y: -2 })
      }
      .width(44)
      .height(44)
      .justifyContent(FlexAlign.Center)
      .borderRadius(8)
      .backgroundColor('rgba(255, 255, 255, 0.08)')
      .backdropBlur(20)
      .border({ width: 1, color: 'rgba(255, 255, 255, 0.18)' })
      .visualEffect(this.glow('flip'))
      .animation({ duration: 300, curve: Curve.Smooth })
      .rotate({ angle: this.uiRotation })
      .onTouch((event: TouchEvent) => {
        this.onGlowTouch('flip', event);
      })
      .onClick(() => {
        this.switchCamera();
      })
      Blank()
      this.shutter()
      Blank()
      Stack() {
        if (!this.showAlbum) {
          Column() {
            if (this.recentUri.length > 0) {
              Image(this.recentUri)
                .width(44)
                .height(44)
                .objectFit(ImageFit.Cover)
                .borderRadius(8)
            } else {
              Column() {
                Text('▦')
                  .fontSize(20)
                  .fontColor('#FFFFFF')
          .offset({ x: 1, y: -2 })
              }
              .width(44)
              .height(44)
              .borderRadius(8)
              .backgroundColor('rgba(255, 255, 255, 0.16)')
              .justifyContent(FlexAlign.Center)
            }
          }
          .borderRadius(8)
          .clip(true)
          .backgroundColor('rgba(255, 255, 255, 0.08)')
          .backdropBlur(20)
          .border({ width: 1, color: 'rgba(255, 255, 255, 0.18)' })
          .visualEffect(this.glow('recent'))
          .animation({ duration: 300, curve: Curve.Smooth })
          .onTouch((event: TouchEvent) => {
            this.onGlowTouch('recent', event);
          })
          .geometryTransition('albumPanel')
          .transition(TransitionEffect.OPACITY)
          .onClick(() => {
            this.openAlbum();
          })
        }
      }
      .width(44)
      .height(44)
      .rotate({ angle: this.uiRotation })
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .padding({ left: 24, right: 24, top: 8, bottom: 36 })
    .translate({ x: this.flyStates[3].offsetX, y: this.flyStates[3].offsetY })
    .scale({ x: this.flyStates[3].scale, y: this.flyStates[3].scale })
    .opacity(this.flyStates[3].opacity)
    .blur(this.flyStates[3].blur)
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.recordFlyCenter(3, newArea);
    })
  }

  private previewWidth(): number {
    if (this.stageW <= 0 || this.stageH <= 0) {
      return 0;
    }
    const byHeight = this.stageH * WmLayout.PREVIEW_ASPECT_RATIO;
    return Math.min(this.stageW, byHeight);
  }

  private previewHeight(): number {
    return this.previewWidth() / WmLayout.PREVIEW_ASPECT_RATIO;
  }

  @Builder
  private previewArea() {
    Stack() {
      XComponent({ id: 'cameraPreview', type: XComponentType.SURFACE, controller: this.xComponentController })
        .onLoad(() => {
          this.surfaceId = this.xComponentController.getXComponentSurfaceId();
          this.tryStartCamera();
        })
        .onDestroy(() => {
          this.pauseCamera();
        })
        .width('100%')
        .height('100%')

      if (!this.cameraReady) {
        Column({ space: 8 }) {
          Text(this.cameraError.length > 0 ? this.cameraError : '相机启动中...')
            .fontSize(16)
            .fontColor('#FFFFFF')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#111111')
      }

      Column() {
        this.locationTip()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Start)
      .padding({ left: 12, right: 12, top: 8 })
      .hitTestBehavior(HitTestMode.Transparent)

      this.watermarkBox()
      this.logoMark()
    }
    .width(this.previewWidth())
    .height(this.previewHeight())
    .clip(true)
    .backgroundColor('#000000')
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.areaW = Number(newArea.width);
      this.areaH = Number(newArea.height);
    })
    .onClick((event: ClickEvent) => {
      this.onPreviewClick(event);
    })
    .gesture(
      GestureGroup(GestureMode.Parallel,
        PinchGesture({ fingers: 2, distance: 5 })
          .onActionStart(() => {
            this.stopZoomAnimation();
            this.pinchStartZoom = this.zoomRatio;
          })
          .onActionUpdate((event: GestureEvent) => {
            if (this.zoomMax <= this.zoomMin) {
              return;
            }
            this.applyZoom(this.pinchStartZoom * event.scale);
          })
          .onActionEnd(() => {
            this.applyZoom(this.zoomRatio);
          }),
        SwipeGesture({ fingers: 1, direction: SwipeDirection.Horizontal })
          .onAction((event: GestureEvent) => {
            if (Math.abs(event.angle) > 90) {
              Haptics.tap();
              this.switchCamera();
            }
          })
      )
    )
  }

  private resetWatermarkPosition(): void {
    this.wmRatioX = 0.03;
    this.wmRatioY = 0.72;
    this.wmScale = 1;
    this.wmRotation = 0;
    this.logoRatioX = 0.03;
    this.logoRatioY = 0.05;
    this.persistSettings();
    this.getUIContext().getPromptAction().showToast({ message: '水印位置、大小和角度已重置' });
  }

  @Builder
  private zoomBar() {
    if (this.cameraReady && this.zoomMax > this.zoomMin) {
      Column({ space: 6 }) {
        Stack({ alignContent: Alignment.Start }) {
          Row()
            .width('100%')
            .height(36)
            .borderRadius(18)
            .backgroundColor('rgba(255, 255, 255, 0.12)')
            .backdropBlur(24)
            .border({ width: 1, color: 'rgba(255, 255, 255, 0.2)' })
          Row()
            .width(this.barFillWidth())
            .height(36)
            .borderRadius(18)
            .backgroundColor('rgba(255, 255, 255, 0.3)')
          ForEach(this.zoomPresets(), (ratio: number) => {
            Stack() {
              Circle()
                .width(6)
                .height(6)
                .fill('rgba(255, 255, 255, 0.65)')
            }
            .width(28)
            .height(28)
            .position({ x: this.barStopX(ratio) - 14, y: 4 })
            .onClick(() => {
              Haptics.tap();
              this.animateZoomTo(ratio);
            })
          }, (ratio: number) => `preset_dot_${ratio}`)
          Circle()
            .width(28)
            .height(28)
            .fill('rgba(255, 255, 255, 0.92)')
            .shadow({ radius: 6, color: 'rgba(0, 0, 0, 0.35)', offsetX: 0, offsetY: 2 })
            .position({ x: this.barProgress() * Math.max(0, this.barW - 28), y: 4 })
        }
        .width('100%')
        .height(36)
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          this.barW = Number(newArea.width);
        })
        .gesture(
          PanGesture({ fingers: 1 })
            .onActionStart(() => {
              this.stopZoomAnimation();
              this.barStartProgress = this.barProgress();
            })
            .onActionUpdate((event: GestureEvent) => {
              const usable = Math.max(1, this.barW - 28);
              const progress = WmUtils.clamp(this.barStartProgress + event.offsetX / usable, 0, 1);
              this.applyZoom(this.barRatioAt(progress));
            })
            .onActionEnd(() => {
              const presets = this.zoomPresets();
              if (presets.length === 0) {
                return;
              }
              const index = Math.round(this.barProgress() * (presets.length - 1));
              this.animateZoomTo(presets[Math.min(index, presets.length - 1)]);
            })
        )

        Row() {
          ForEach(this.zoomPresets(), (ratio: number) => {
            Text(this.presetLabel(ratio))
              .fontSize(12)
              .fontColor(this.isPresetActive(ratio) ? '#FFFFFF' : '#A0A0A5')
              .fontWeight(this.isPresetActive(ratio) ? FontWeight.Medium : FontWeight.Normal)
              .rotate({ angle: this.uiRotation })
              .onClick(() => {
                Haptics.tap();
                this.animateZoomTo(ratio);
              })
          }, (ratio: number) => `preset_${ratio}`)
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .padding({ left: 6, right: 6 })
      }
      .width('100%')
      .constraintSize({ maxWidth: 560 })
      .padding({ left: 20, right: 20, top: 4 })
      .translate({ x: this.flyStates[2].offsetX, y: this.flyStates[2].offsetY })
      .scale({ x: this.flyStates[2].scale, y: this.flyStates[2].scale })
      .opacity(this.flyStates[2].opacity * (this.zoomBarFading ? 0 : 1))
      .blur(this.flyStates[2].blur)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.recordFlyCenter(2, newArea);
      })
    }
  }


  build() {
    Stack() {
      Column() {
        this.topBar()
        Column() {
          this.previewArea()
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .translate({ x: this.flyStates[1].offsetX, y: this.flyStates[1].offsetY })
        .scale({ x: this.flyStates[1].scale, y: this.flyStates[1].scale })
        .opacity(this.flyStates[1].opacity)
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          this.stageW = Number(newArea.width);
          this.stageH = Number(newArea.height);
          this.recordFlyCenter(1, newArea);
        })
        this.zoomBar()
        this.bottomBar()
      }
      .width('100%')
      .height('100%')

      if (this.showRecent && this.previewUri.length > 0) {
        Stack() {
          Image(this.previewUri)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .backgroundColor('#000000')
          Button('关闭')
            .position({ x: '85%', y: 24 })
            .rotate({ angle: this.uiRotation })
            .onClick(() => {
              Haptics.tap();
              this.showRecent = false;
            })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#000000')
      }

      if (this.showAlbum) {
        Stack() {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('rgba(0, 0, 0, 0.45)')
            .onClick(() => {
              Haptics.tap();
              this.closeAlbum();
            })
            .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))

          Column() {
            AlbumPanel({
              paths: this.recentPaths,
              onClose: () => {
                this.closeAlbum();
              },
              onPick: (path: string) => {
                this.pickAlbumPhoto(path);
              },
              onDelete: (path: string) => {
                this.deleteAlbumPhoto(path);
              }
            })
          }
          .width('88%')
          .height('72%')
          .constraintSize({ maxWidth: 480, maxHeight: 640 })
          .backgroundColor($r('app.color.glass_bg'))
          .backdropBlur(16)
          .border({ width: 1, color: $r('app.color.glass_border') })
          .borderRadius(20)
          .clip(true)
          .shadow({ radius: 24, color: 'rgba(0, 0, 0, 0.35)', offsetX: 0, offsetY: 8 })
          .geometryTransition('albumPanel')
          .transition(TransitionEffect.OPACITY)
        }
        .width('100%')
        .height('100%')
      }

      if (this.showWatermarkMenu) {
        Stack({ alignContent: Alignment.Bottom }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('rgba(0, 0, 0, 0.45)')
            .onClick(() => {
              Haptics.tap();
              this.closeWatermarkMenu();
            })
            .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))

          Column() {
            SettingsPanel({
              logoType: this.logoType,
              logoPath: this.logoPath,
              customText: this.customText,
              textFontSize: this.textFontSize,
              textFontFamily: this.textFontFamily,
              textColor: this.textColor,
              wmScaleValue: this.wmScale,
              wmRotationValue: this.wmRotation,
              wmRadiusRatio: this.wmRadiusRatio,
              wmBlurRatio: this.wmBlurRatio,
              onReset: () => {
                this.resetWatermarkPosition();
              },
              onPersist: () => {
                this.persistSettings();
              },
              onClose: () => {
                this.closeWatermarkMenu();
              }
            })
          }
          .width('88%')
          .height('78%')
          .constraintSize({ maxWidth: 480, maxHeight: 640 })
          .margin({ bottom: 20 })
          .backgroundColor($r('app.color.glass_bg'))
          .backdropBlur(16)
          .border({ width: 1, color: $r('app.color.glass_border') })
          .borderRadius(24)
          .clip(true)
          .shadow({ radius: 28, color: 'rgba(0, 0, 0, 0.4)', offsetX: 0, offsetY: 10 })
          .transition(TransitionEffect.OPACITY.animation({ duration: 220 }))
        }
        .width('100%')
        .height('100%')
      }

      if (this.splashVisible) {
        Stack({ alignContent: Alignment.Center }) {
          Stack()
            .width('100%')
            .height('100%')
            .backgroundColor('rgba(18, 18, 20, 0.35)')
            .backdropBlur(this.splashBlur)
            .opacity(this.splashOpacity)
          Image($r('app.media.splash_icon'))
            .width(96)
            .height(96)
            .borderRadius(22)
            .shadow({ radius: 18, color: 'rgba(0, 0, 0, 0.45)', offsetX: 0, offsetY: 6 })
            .scale({ x: this.splashIconScale, y: this.splashIconScale })
            .opacity(this.splashIconOpacity)
            .onAppear(() => {
              this.getUIContext().animateTo({
                duration: 460,
                curve: curves.springMotion(0.5, 0.86)
              }, () => {
                this.splashIconScale = 1;
                this.splashIconOpacity = 1;
              });
            })
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.camera_bg'))
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.rootW = Number(newArea.width);
      this.rootH = Number(newArea.height);
    })
  }
}
