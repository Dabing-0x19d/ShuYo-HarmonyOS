import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

const SHU_RSA_MODULUS_HEX =
  'e5fda0a0465f5fff838df4c7b0a159d5e7c38b394d802c18b614a739c88b1f4a' +
  '98af2b17bb03a162b498c7bdadd6a4cee0bd53a29cc7a1a7a89fd9434891b68d' +
  'fa99567f9230a84571b0d6697a2c5ce06b1b63d757124dd6b518f0192c832f24' +
  'b3104487fe4a49568c4eee28d162a53eda8491c1304d78f3a4d47f8b450a2481';

// ASN.1 X.509 SubjectPublicKeyInfo prefix/suffix for 1024-bit RSA (e = 65537)
const SPKI_PREFIX_HEX =
  '30819f300d06092a864886f70d010101050003818d0030818902818100';
const SPKI_SUFFIX_HEX = '0203010001';

/**
 * 上海大学统一身份认证（newsso.shu.edu.cn）本地 RSA-1024 PKCS1 密码加密器。
 * 密码仅在本机加密后直连校方认证服务，不经过第三方中转。
 */
export class ShuSsoCrypto {
  private static hexToBytes(hex: string): Uint8Array {
    const len: number = Math.floor(hex.length / 2);
    const out: Uint8Array = new Uint8Array(len);
    for (let i = 0; i < len; i++) {
      out[i] = parseInt(hex.substring(i * 2, i * 2 + 2), 16);
    }
    return out;
  }

  static async encryptPassword(plainPassword: string): Promise<string> {
    const spkiBytes: Uint8Array = ShuSsoCrypto.hexToBytes(
      SPKI_PREFIX_HEX + SHU_RSA_MODULUS_HEX + SPKI_SUFFIX_HEX
    );
    const generator: cryptoFramework.AsyKeyGenerator =
      cryptoFramework.createAsyKeyGenerator('RSA1024');
    const keyPair: cryptoFramework.KeyPair = await generator.convertKey(
      { data: spkiBytes },
      null
    );
    const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher('RSA1024|PKCS1');
    await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, keyPair.pubKey, null);
    const encoder: util.TextEncoder = util.TextEncoder.create('utf-8');
    const plainBytes: Uint8Array = encoder.encodeInto(plainPassword);
    const encryptedBlob: cryptoFramework.DataBlob = await cipher.doFinal({ data: plainBytes });
    const base64: util.Base64Helper = new util.Base64Helper();
    return base64.encodeToStringSync(encryptedBlob.data);
  }
}
