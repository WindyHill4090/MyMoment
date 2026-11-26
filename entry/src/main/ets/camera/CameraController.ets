import { camera } from '@kit.CameraKit';
import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Context } from '@kit.AbilityKit';

interface CapturePending {
  resolve: (path: string) => void;
  reject: (error: Error) => void;
}

/**
 * 相机控制器：负责相机会话、实时预览（XComponent surface）、拍照、闪光灯与前后摄切换。
 * 拍照结果经 photoAvailable 回调拿到 JPEG 数据并落盘，返回文件路径。
 */
export class CameraController {
  private manager: camera.CameraManager | undefined = undefined;
  private input: camera.CameraInput | undefined = undefined;
  private previewOutput: camera.PreviewOutput | undefined = undefined;
  private photoOutput: camera.PhotoOutput | undefined = undefined;
  private session: camera.PhotoSession | undefined = undefined;
  private context: Context | undefined = undefined;
  private surfaceId: string = '';
  private position: camera.CameraPosition = camera.CameraPosition.CAMERA_POSITION_BACK;
  private flashMode: camera.FlashMode = camera.FlashMode.FLASH_MODE_CLOSE;
  private capturing: boolean = false;
  private running: boolean = false;
  private pendingCapture: CapturePending | undefined = undefined;
  private smoothZoomListener: ((duration: number) => void) | undefined = undefined;
  private smoothZoomTimer: number = -1;

  private onSmoothZoomInfo = (err: BusinessError, info: camera.SmoothZoomInfo): void => {
    if (err && err.code !== 0) {
      return;
    }
    const callback = this.smoothZoomListener;
    this.smoothZoomListener = undefined;
    if (this.smoothZoomTimer >= 0) {
      clearTimeout(this.smoothZoomTimer);
      this.smoothZoomTimer = -1;
    }
    if (callback !== undefined) {
      callback(info.duration > 0 ? info.duration : 300);
    }
  };

  get currentPosition(): camera.CameraPosition {
    return this.position;
  }

  get isCapturing(): boolean {
    return this.capturing;
  }

  private onPhotoAvailable = (err: BusinessError, photo: camera.Photo): void => {
    if (err && err.code !== 0) {
      this.rejectCapture(`拍照失败: ${err.code}`);
      return;
    }
    const imageObj: image.Image = photo.main;
    imageObj.getComponent(image.ComponentType.JPEG)
      .then((component: image.Component) => {
        const path = `${this.context!.filesDir}/wm_shot_${Date.now()}.jpg`;
        const file = fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
        try {
          fileIo.writeSync(file.fd, component.byteBuffer);
        } finally {
          fileIo.closeSync(file);
        }
        this.resolveCapture(path);
      })
      .catch((e: BusinessError) => {
        this.rejectCapture(`读取照片失败: ${e.message}`);
      })
      .finally(() => {
        imageObj.release().catch(() => {});
      });
  }

  async start(context: Context, surfaceId: string): Promise<void> {
    this.context = context;
    this.surfaceId = surfaceId;
    await this.release();
    await this.buildSession(context);
  }

  async switchCamera(): Promise<void> {
    if (this.context === undefined) {
      return;
    }
    const target = this.position === camera.CameraPosition.CAMERA_POSITION_BACK
      ? camera.CameraPosition.CAMERA_POSITION_FRONT
      : camera.CameraPosition.CAMERA_POSITION_BACK;
    this.position = target;
    await this.release();
    await this.buildSession(this.context);
  }

  async release(): Promise<void> {
    this.running = false;
    this.rejectCapture('相机已关闭');
    if (this.photoOutput !== undefined) {
      try {
        this.photoOutput.off('photoAvailable', this.onPhotoAvailable);
      } catch (e) {
      }
    }
    if (this.session !== undefined) {
      try {
        this.session.off('smoothZoomInfoAvailable', this.onSmoothZoomInfo);
      } catch (e) {
      }
      try {
        await this.session.stop();
      } catch (e) {
      }
    }
    if (this.input !== undefined) {
      try {
        await this.input.close();
      } catch (e) {
      }
    }
    if (this.previewOutput !== undefined) {
      try {
        await this.previewOutput.release();
      } catch (e) {
      }
    }
    if (this.photoOutput !== undefined) {
      try {
        await this.photoOutput.release();
      } catch (e) {
      }
    }
    if (this.session !== undefined) {
      try {
        await this.session.release();
      } catch (e) {
      }
    }
    this.session = undefined;
    this.input = undefined;
    this.previewOutput = undefined;
    this.photoOutput = undefined;
    this.manager = undefined;
    this.smoothZoomListener = undefined;
    if (this.smoothZoomTimer >= 0) {
      clearTimeout(this.smoothZoomTimer);
      this.smoothZoomTimer = -1;
    }
  }

  hasFlash(): boolean {
    if (this.session === undefined || !this.running) {
      return false;
    }
    try {
      return this.session.hasFlash();
    } catch (e) {
      return false;
    }
  }

  getZoomRatioRange(): Array<number> {
    if (this.session === undefined || !this.running) {
      return [1, 1];
    }
    try {
      return this.session.getZoomRatioRange();
    } catch (e) {
      return [1, 1];
    }
  }

  setZoomRatio(ratio: number): void {
    if (this.session === undefined || !this.running) {
      return;
    }
    try {
      const range = this.session.getZoomRatioRange();
      if (range.length < 2) {
        return;
      }
      let target = ratio;
      if (target < range[0]) {
        target = range[0];
      }
      if (target > range[range.length - 1]) {
        target = range[range.length - 1];
      }
      this.session.setZoomRatio(target);
    } catch (e) {
    }
  }

  smoothZoomTo(ratio: number, onDuration: (duration: number) => void): boolean {
    if (this.session === undefined || !this.running) {
      return false;
    }
    try {
      const range = this.session.getZoomRatioRange();
      if (range.length < 2) {
        return false;
      }
      let target = ratio;
      if (target < range[0]) {
        target = range[0];
      }
      if (target > range[range.length - 1]) {
        target = range[range.length - 1];
      }
      this.smoothZoomListener = onDuration;
      if (this.smoothZoomTimer >= 0) {
        clearTimeout(this.smoothZoomTimer);
      }
      this.smoothZoomTimer = setTimeout(() => {
        this.smoothZoomTimer = -1;
        const callback = this.smoothZoomListener;
        this.smoothZoomListener = undefined;
        if (callback !== undefined) {
          callback(300);
        }
      }, 80);
      this.session.setSmoothZoom(target, camera.SmoothZoomMode.NORMAL);
      return true;
    } catch (e) {
      this.smoothZoomListener = undefined;
      if (this.smoothZoomTimer >= 0) {
        clearTimeout(this.smoothZoomTimer);
        this.smoothZoomTimer = -1;
      }
      return false;
    }
  }


  triggerFocus(): void {
    if (this.session === undefined || !this.running) {
      return;
    }
    try {
      if (this.session.isFocusModeSupported(camera.FocusMode.FOCUS_MODE_AUTO)) {
        this.session.setFocusMode(camera.FocusMode.FOCUS_MODE_AUTO);
        const session = this.session;
        setTimeout(() => {
          if (this.running && session !== undefined) {
            try {
              if (session.isFocusModeSupported(camera.FocusMode.FOCUS_MODE_CONTINUOUS_AUTO)) {
                session.setFocusMode(camera.FocusMode.FOCUS_MODE_CONTINUOUS_AUTO);
              }
            } catch (e) {
            }
          }
        }, 1200);
      } else if (this.session.isFocusModeSupported(camera.FocusMode.FOCUS_MODE_CONTINUOUS_AUTO)) {
        this.session.setFocusMode(camera.FocusMode.FOCUS_MODE_CONTINUOUS_AUTO);
      }
    } catch (e) {
    }
  }

  toggleFlash(): camera.FlashMode {
    const order: Array<camera.FlashMode> = [
      camera.FlashMode.FLASH_MODE_CLOSE,
      camera.FlashMode.FLASH_MODE_AUTO,
      camera.FlashMode.FLASH_MODE_OPEN
    ];
    let idx = 0;
    for (let i = 0; i < order.length; i++) {
      if (order[i] === this.flashMode) {
        idx = i;
        break;
      }
    }
    const next = order[(idx + 1) % order.length];
    this.setFlashMode(next);
    return this.flashMode;
  }

  capture(): Promise<string> {
    if (this.capturing) {
      return Promise.reject(new Error('正在拍照'));
    }
    if (this.photoOutput === undefined || !this.running) {
      return Promise.reject(new Error('相机未就绪'));
    }
    this.capturing = true;
    return new Promise<string>((resolve, reject) => {
      this.pendingCapture = { resolve, reject };
      const setting: camera.PhotoCaptureSetting = {
        quality: camera.QualityLevel.QUALITY_LEVEL_HIGH,
        rotation: camera.ImageRotation.ROTATION_0
      };
      this.photoOutput!.capture(setting).catch((e: BusinessError) => {
        this.capturing = false;
        this.pendingCapture = undefined;
        reject(new Error(`拍照失败: ${e.message}`));
      });
    });
  }

  private async buildSession(context: Context): Promise<void> {
    const manager = camera.getCameraManager(context);
    this.manager = manager;

    const cameras = manager.getSupportedCameras();
    let device: camera.CameraDevice | undefined = undefined;
    for (let i = 0; i < cameras.length; i++) {
      if (cameras[i].cameraPosition === this.position) {
        device = cameras[i];
        break;
      }
    }
    if (device === undefined && cameras.length > 0) {
      device = cameras[0];
      this.position = cameras[0].cameraPosition;
    }
    if (device === undefined) {
      throw new Error('未找到可用摄像头');
    }

    const capability = manager.getSupportedOutputCapability(device, camera.SceneMode.NORMAL_PHOTO);
    if (capability.previewProfiles.length === 0 || capability.photoProfiles.length === 0) {
      throw new Error('摄像头输出能力不支持');
    }
    const previewProfile = CameraController.pickPreviewProfile(capability.previewProfiles);
    const photoProfile = CameraController.pickPhotoProfile(capability.photoProfiles);

    const input = manager.createCameraInput(device);
    await input.open();
    this.input = input;

    const previewOutput = manager.createPreviewOutput(previewProfile, this.surfaceId);
    this.previewOutput = previewOutput;

    const photoOutput = manager.createPhotoOutput(photoProfile);
    photoOutput.on('photoAvailable', this.onPhotoAvailable);
    this.photoOutput = photoOutput;

    const session = manager.createSession<camera.PhotoSession>(camera.SceneMode.NORMAL_PHOTO);
    this.session = session;

    session.beginConfig();
    session.addInput(input);
    session.addOutput(previewOutput);
    session.addOutput(photoOutput);
    await session.commitConfig();
    await session.start();
    try {
      session.on('smoothZoomInfoAvailable', this.onSmoothZoomInfo);
    } catch (e) {
    }

    this.applyFlash();
    this.running = true;
  }

  private setFlashMode(mode: camera.FlashMode): void {
    this.flashMode = mode;
    this.applyFlash();
  }

  private applyFlash(): void {
    if (this.session === undefined || !this.running) {
      return;
    }
    try {
      if (!this.session.hasFlash()) {
        return;
      }
      if (this.session.isFlashModeSupported(this.flashMode)) {
        this.session.setFlashMode(this.flashMode);
      }
    } catch (e) {
    }
  }

  private resolveCapture(path: string): void {
    this.capturing = false;
    const pending = this.pendingCapture;
    this.pendingCapture = undefined;
    if (pending !== undefined) {
      pending.resolve(path);
    }
  }

  private rejectCapture(message: string): void {
    this.capturing = false;
    const pending = this.pendingCapture;
    this.pendingCapture = undefined;
    if (pending !== undefined) {
      pending.reject(new Error(message));
    }
  }

  private static pickPreviewProfile(profiles: Array<camera.Profile>): camera.Profile {
    let moderate: camera.Profile | undefined = undefined;
    let largest43: camera.Profile | undefined = undefined;
    for (let i = 0; i < profiles.length; i++) {
      const s = profiles[i].size;
      if (s.height <= 0 || Math.abs(s.width / s.height - 4 / 3) >= 0.05) {
        continue;
      }
      if (largest43 === undefined) {
        largest43 = profiles[i];
      } else {
        const bestSize = largest43.size;
        if (s.width * s.height > bestSize.width * bestSize.height) {
          largest43 = profiles[i];
        }
      }
      if (s.width >= 1280) {
        if (moderate === undefined) {
          moderate = profiles[i];
        } else {
          const modSize = moderate.size;
          if (s.width * s.height < modSize.width * modSize.height) {
            moderate = profiles[i];
          }
        }
      }
    }
    if (moderate !== undefined) {
      return moderate;
    }
    if (largest43 !== undefined) {
      return largest43;
    }
    let fallback = profiles[0];
    for (let i = 1; i < profiles.length; i++) {
      const cur = profiles[i].size;
      const prev = fallback.size;
      if (cur.width * cur.height > prev.width * prev.height) {
        fallback = profiles[i];
      }
    }
    return fallback;
  }

  private static pickPhotoProfile(profiles: Array<camera.Profile>): camera.Profile {
    let best: camera.Profile | undefined = undefined;
    for (let i = 0; i < profiles.length; i++) {
      const s = profiles[i].size;
      if (s.height > 0 && Math.abs(s.width / s.height - 4 / 3) < 0.05) {
        if (best === undefined) {
          best = profiles[i];
        } else {
          const bestSize = best.size;
          if (s.width * s.height > bestSize.width * bestSize.height) {
            best = profiles[i];
          }
        }
      }
    }
    if (best !== undefined) {
      return best;
    }
    return profiles[0];
  }
}
