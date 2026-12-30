import { common, Want } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0022;
const TAG = 'QrPhotoSaveHelper';

export interface QrSaveAndOpenResult {
  saved: boolean;
  openedWeCom: boolean;
  message: string;
}

/**
 * 配合鸿蒙 SaveButton 安全控件：
 * 1. 对指定 id 的二维码卡片截图并编码为高清 PNG 写入系统图库（免 WRITE_IMAGEVIDEO 敏感权限）
 * 2. 顺手拉起鸿蒙版企业微信（wxwork:// 或显式 com.tencent.wework.hmos），方便用户「扫一扫 → 相册」确认
 */
export class QrPhotoSaveHelper {
  static async saveQrAndOpenWeCom(
    uiContext: UIContext,
    hostContext: common.UIAbilityContext | undefined,
    componentId: string
  ): Promise<QrSaveAndOpenResult> {
    if (hostContext === undefined) {
      return { saved: false, openedWeCom: false, message: '无法获取应用上下文' };
    }
    let pixelMap: image.PixelMap | undefined = undefined;
    let packer: image.ImagePacker | undefined = undefined;
    let saved: boolean = false;
    try {
      pixelMap = await uiContext.getComponentSnapshot().get(componentId);
      packer = image.createImagePacker();
      const packOpts: image.PackingOption = { format: 'image/png', quality: 100 };
      const buf: ArrayBuffer = await packer.packToData(pixelMap, packOpts);

      const helper: photoAccessHelper.PhotoAccessHelper = photoAccessHelper.getPhotoAccessHelper(hostContext);
      const uri: string = await helper.createAsset(photoAccessHelper.PhotoType.IMAGE, 'png');
      const file: fs.File = fs.openSync(uri, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE);
      try {
        fs.writeSync(file.fd, buf);
      } finally {
        fs.closeSync(file);
      }
      saved = true;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'saveQrToGallery failed: %{private}s', JSON.stringify(err));
      return { saved: false, openedWeCom: false, message: '保存二维码到图库失败，请重试或手动截图' };
    } finally {
      if (packer !== undefined) {
        try {
          await packer.release();
        } catch (_e) { /* ignore */ }
      }
      if (pixelMap !== undefined) {
        try {
          await pixelMap.release();
        } catch (_e) { /* ignore */ }
      }
    }

    const openedWeCom: boolean = await QrPhotoSaveHelper.openWeComApp(hostContext);
    if (openedWeCom) {
      return {
        saved: saved,
        openedWeCom: true,
        message: '二维码已保存到相册，请在企业微信点击「扫一扫 → 相册」识别确认'
      };
    }
    return {
      saved: saved,
      openedWeCom: false,
      message: '二维码已保存到相册，请手动打开企业微信「扫一扫 → 相册」识别'
    };
  }

  static async openWeComApp(hostContext: common.UIAbilityContext): Promise<boolean> {
    try {
      await hostContext.openLink('wxwork://', { appLinkingOnly: false });
      return true;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'openLink wxwork:// failed: %{private}s', JSON.stringify(err));
    }
    try {
      const want: Want = {
        bundleName: 'com.tencent.wework.hmos',
        abilityName: 'EntryAbility'
      };
      await hostContext.startAbility(want);
      return true;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'startAbility com.tencent.wework.hmos failed: %{private}s', JSON.stringify(err));
      return false;
    }
  }
}
