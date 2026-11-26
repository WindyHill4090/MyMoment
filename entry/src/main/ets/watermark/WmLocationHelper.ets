import { abilityAccessCtrl, Context, Permissions } from '@kit.AbilityKit';
import { geoLocationManager } from '@kit.LocationKit';

/**
 * 定位结果：状态、街道级地址、经纬度文本。
 */
export class WmLocationResult {
  status: string = '';
  address: string = '';
  coordinate: string = '';
}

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

  static async refreshLocation(context: Context): Promise<WmLocationResult> {
    const result = new WmLocationResult();
    const granted = await WmLocationHelper.ensurePermission(context);
    if (!granted) {
      result.status = 'unauthorized';
      return result;
    }
    try {
      const location = await geoLocationManager.getCurrentLocation();
      result.coordinate = `${location.latitude.toFixed(5)}, ${location.longitude.toFixed(5)}`;
      result.address = await WmLocationHelper.resolveAddress(location.latitude, location.longitude);
      result.status = 'ok';
    } catch (error) {
      result.status = 'failed';
    }
    return result;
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
          const parts: Array<string> = [];
          WmLocationHelper.appendPart(parts, address.administrativeArea);
          WmLocationHelper.appendPart(parts, address.subAdministrativeArea);
          WmLocationHelper.appendPart(parts, address.subLocality);
          WmLocationHelper.appendPart(parts, address.roadName);
          WmLocationHelper.appendPart(parts, address.subRoadName);
          WmLocationHelper.appendPart(parts, address.premises);
          const text = parts.join('');
          if (text.length > 0) {
            return text;
          }
          if (address.placeName !== undefined && address.placeName.length > 0) {
            return address.placeName;
          }
        }
      }
    } catch (error) {
    }
    return '位置未获取';
  }

  private static appendPart(parts: Array<string>, value: string | undefined): void {
    if (value === undefined || value.length === 0) {
      return;
    }
    if (parts.length > 0 && parts[parts.length - 1] === value) {
      return;
    }
    parts.push(value);
  }
}
