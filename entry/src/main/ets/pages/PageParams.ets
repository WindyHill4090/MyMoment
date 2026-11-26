/**
 * 页面路由参数。取景页拍照后把照片路径、拍摄时间、地点传给确认页。
 */
export class ConfirmPageParams {
  photoPath: string = '';
  timeText: string = '';
  addressText: string = '';
  coordinateText: string = '';
}
