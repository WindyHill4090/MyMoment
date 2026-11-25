import { abilityAccessCtrl, Context, Permissions } from '@kit.AbilityKit';
import { geoLocationManager } from '@kit.LocationKit';

export class WmLocationHelper {
  private static readonly LOCATION_PERMISSIONS: Array<Permissions> =
    ['ohos.permission.APPROXIMATELY_LOCATION', 'ohos.permission.LOCATION'];

  static async ensurePermission(context: Context): Promise<boolean> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const result =
        await atManager.requestPermissionsFromUser(context, WmLocationHelper.LOCATION_PERMISSIONS);
      let allGranted = true;
      for (let i = 0; i < result.authResults.length; i++) {
        if (result.authResults[i] !== 0) {
          allGranted = false;
        }
      }
      return allGranted;
    } catch (error) {
      return false;
    }
  }

  static async refreshAddress(context: Context): Promise<string> {
    const granted = await WmLocationHelper.ensurePermission(context);
    if (!granted) {
      return '定位未授权';
    }
    try {
      const location = await geoLocationManager.getCurrentLocation();
      return await WmLocationHelper.resolveAddress(location.latitude, location.longitude);
    } catch (error) {
      return '位置获取失败';
    }
  }

  private static async resolveAddress(latitude: number, longitude: number): Promise<string> {
    try {
      if (geoLocationManager.isGeocoderAvailable()) {
        const request: geoLocationManager.ReverseGeoCodeRequest = {
          latitude: latitude,
          longitude: longitude,
          locale: 'zh',
          maxItems: 1
        };
        const addresses = await geoLocationManager.getAddressesFromLocation(request);
        if (addresses.length > 0) {
          const address = addresses[0];
          const text = `${address.administrativeArea ?? ''}${address.locality ?? ''}` +
            `${address.subLocality ?? ''}${address.roadName ?? ''}`;
          if (text.length > 0) {
            return text;
          }
        }
      }
    } catch (error) {
    }
    return `${latitude.toFixed(4)}, ${longitude.toFixed(4)}`;
  }
}
