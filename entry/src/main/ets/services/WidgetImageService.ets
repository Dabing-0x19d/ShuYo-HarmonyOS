import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG = 'WidgetImageService';
const BG_IMAGE_FILE = 'shuyo_widget_bg.jpg';

/**
 * 桌面卡片背景图片服务：
 * - 拉起系统相册图片选择器（PhotoViewPicker，无需额外存储权限）
 * - 使用 @kit.ImageKit 缩放并压缩为 JPEG（< 500KB，严守 FormKit 2MB 单图上限）
 * - 保存至应用沙箱 filesDir，供 FormExtensionAbility 通过 formImages fd + memory:// 传递给桌面卡片
 */
export class WidgetImageService {
  static bgFilePath(ctx: common.Context): string {
    return `${ctx.filesDir}/${BG_IMAGE_FILE}`;
  }

  static hasBgImageFile(ctx: common.Context): boolean {
    try {
      return fs.accessSync(WidgetImageService.bgFilePath(ctx));
    } catch (_e) {
      return false;
    }
  }

  static async pickAndSaveCardBackground(ctx: common.Context): Promise<string> {
    const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
    const opts: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
    opts.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
    opts.maxSelectNumber = 1;

    const result: photoAccessHelper.PhotoSelectResult = await picker.select(opts);
    if (result === undefined || result.photoUris === undefined || result.photoUris.length === 0) {
      return '';
    }
    const pickedUri: string = result.photoUris[0];
    if (pickedUri.length === 0) {
      return '';
    }

    const destPath: string = WidgetImageService.bgFilePath(ctx);
    let srcFile: fs.File | undefined = undefined;
    let imgSource: image.ImageSource | undefined = undefined;
    let pixelMap: image.PixelMap | undefined = undefined;
    let packer: image.ImagePacker | undefined = undefined;

    try {
      srcFile = fs.openSync(pickedUri, fs.OpenMode.READ_ONLY);
      imgSource = image.createImageSource(srcFile.fd);
      const info: image.ImageInfo = await imgSource.getImageInfo();
      const origW: number = info.size.width > 0 ? info.size.width : 900;
      const origH: number = info.size.height > 0 ? info.size.height : 900;
      const maxEdge: number = 960;
      const scale: number = Math.min(1, maxEdge / Math.max(origW, origH));
      const targetW: number = Math.max(64, Math.round(origW * scale));
      const targetH: number = Math.max(64, Math.round(origH * scale));

      pixelMap = await imgSource.createPixelMap({
        editable: false,
        desiredSize: { width: targetW, height: targetH }
      });

      packer = image.createImagePacker();
      const packedBuf: ArrayBuffer = await packer.packToData(pixelMap, {
        format: 'image/jpeg',
        quality: 80
      });

      const destFile: fs.File = fs.openSync(
        destPath,
        fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC
      );
      try {
        fs.writeSync(destFile.fd, packedBuf);
      } finally {
        fs.closeSync(destFile);
      }

      const freshKey: string = `wbg_${Date.now()}`;
      return freshKey;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'pickAndSaveCardBackground failed: %{private}s', JSON.stringify(err));
      return '';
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
      if (imgSource !== undefined) {
        try {
          await imgSource.release();
        } catch (_e) { /* ignore */ }
      }
      if (srcFile !== undefined) {
        try {
          fs.closeSync(srcFile);
        } catch (_e) { /* ignore */ }
      }
    }
  }

  static clearCardBackground(ctx: common.Context): void {
    const destPath: string = WidgetImageService.bgFilePath(ctx);
    try {
      if (fs.accessSync(destPath)) {
        fs.unlinkSync(destPath);
      }
    } catch (_e) {
      // ignore
    }
  }
}
