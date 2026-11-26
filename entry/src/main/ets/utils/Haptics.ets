import { vibrator } from '@kit.SensorServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';

export class Haptics {
  static tap(): void {
    try {
      const effect: vibrator.VibrateEffect = {
        type: 'preset',
        effectId: vibrator.HapticFeedback.EFFECT_SOFT,
        count: 1,
        intensity: 85
      };
      const attribute: vibrator.VibrateAttribute = {
        usage: 'touch'
      };
      vibrator.startVibration(effect, attribute).catch((err: BusinessError) => {
      });
    } catch (e) {
    }
  }
}
