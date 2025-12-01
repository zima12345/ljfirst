/*
 * 缓存加密服务
 * 基于鸿蒙CryptoArchitectureKit实现AES和RSA加密功能
 */
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { buffer, util } from '@kit.ArkTS';
import Logger from '../model/Logger';

const TAG: string = '[CacheEncryptionService]';

// 加密常量配置
const AES_ENCRYPT_KEY: string = '5QXzAbJj0TJN9OQNvxFhhw==';
const RSA_ENCRYPT_KEY: string =
  'MFwwDQYJKoZIhvcNAQEBBQADSwAwSAJBALXJZEloyLbBB6UbUQzUtM3WGTkcd4dn4HgCxL5wHcdICoLbv6EiUjcaQq8c906hqv6/J7Bv9Owj59XMauKweJUCAwEAAQ==';
const RSA_DECRYPT_KEY: string =
  'MIIBVAIBADANBgkqhkiG9w0BAQEFAASCAT4wggE6AgEAAkEAtclkSWjItsEHpRtRDNS0zdYZORx3h2fgeALEvnAdx0gKgtu/oSJSNxpCrxz3TqGq/r8nsG/07CPn1cxq4rB4lQIDAQABAkA3boG2IM2TbKj4H6xHTVUUrwRh9dw83eAEuFNl/qoV6c4zRUAx+efZ29rDz6CVWuAhxaVBDUOmOHvyxOL8m8IBAiEA3EcTP1jngtiJ8lffvIVbehM6p7437+9UScKMXZSy/PkCIQDTRFj00GbAW9oKqEWTrUCWNxNFCSR82Mlw1sZvQh5LfQIgBApBrh3BUUMLdKhr8Bc6EEkeAEma2Qm4sAmjbWv2xHECIF81ux1BWj0wZ9hLs2d1Odk4ot+G2kHFdSr8L9tuIbcFAiEA2rEXmzyQTxZM1N4QDkaLJiCwSfMTYu48DxfUcevbfhA=';

// 算法配置
const RSA512_PRIMES_2: string = 'RSA512|PRIMES_2';
const RSA512_PKCS1: string = 'RSA512|PKCS1';
const AES128: string = 'AES128';
const AES128_PKCS7: string = 'AES128|PKCS7';

// 加密类型枚举
export enum EncryptionType {
  AES = 'AES',
  RSA = 'RSA'
}

// 加密结果接口
export interface EncryptionResult {
  success: boolean;
  data?: string;
  error?: string;
}

/**
 * 缓存加密服务类
 * 提供AES和RSA加密解密功能
 */
export class CacheEncryptionService {
  private static instance: CacheEncryptionService;

  private constructor() {}

  /**
   * 获取单例实例
   */
  public static getInstance(): CacheEncryptionService {
    if (!CacheEncryptionService.instance) {
      CacheEncryptionService.instance = new CacheEncryptionService();
    }
    return CacheEncryptionService.instance;
  }

  /**
   * 字符串转Uint8Array
   */
  private stringToUint8Array(str: string): Uint8Array {
    return new Uint8Array(buffer.from(str, 'utf-8').buffer);
  }

  /**
   * Uint8Array转字符串
   */
  private uint8ArrayToString(array: Uint8Array): string {
    let out: string = '';
    let index: number = 0;
    let len: number = array.length;
    
    while (index < len) {
      let character: number = array[index++];
      switch (character >> 4) {
        case 0:
        case 1:
        case 2:
        case 3:
        case 4:
        case 5:
        case 6:
        case 7:
          out += String.fromCharCode(character);
          break;
        case 12:
        case 13:
          out += String.fromCharCode(((character & 0x1F) << 6) | (array[index++] & 0x3F));
          break;
        case 14:
          out += String.fromCharCode(((character & 0x0F) << 12) | ((array[index++] & 0x3F) << 6) |
            ((array[index++] & 0x3F) << 0));
          break;
        default:
          break;
      }
    }
    return out;
  }

  /**
   * AES加密
   */
  public async aesEncrypt(message: string): Promise<EncryptionResult> {
    return new Promise((resolve) => {
      try {
        const aesGenerator: cryptoFramework.SymKeyGenerator = cryptoFramework.createSymKeyGenerator(AES128);
        const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher(AES128_PKCS7);
        const base64Helper: util.Base64Helper = new util.Base64Helper();
        const keyData: Uint8Array = base64Helper.decodeSync(AES_ENCRYPT_KEY);
        const keyBlob: cryptoFramework.DataBlob = { data: keyData };

        aesGenerator.convertKey(keyBlob, (err, symKey) => {
          if (err) {
            Logger.error(TAG, 'AES convertKey error: ' + (err as BusinessError).code);
            resolve({ success: false, error: 'Key conversion failed' });
            return;
          }

          cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, null, (err, data) => {
            if (err) {
              Logger.error(TAG, 'AES cipher init error: ' + (err as BusinessError).code);
              resolve({ success: false, error: 'Cipher initialization failed' });
              return;
            }

            const input: cryptoFramework.DataBlob = { data: this.stringToUint8Array(message) };
            cipher.doFinal(input, (err, data) => {
              if (err) {
                Logger.error(TAG, 'AES encrypt doFinal error: ' + (err as BusinessError).code);
                resolve({ success: false, error: 'Encryption failed' });
                return;
              }

              try {
                const result: string = base64Helper.encodeToStringSync(data.data);
                Logger.info(TAG, 'AES encryption successful');
                resolve({ success: true, data: result });
              } catch (error) {
                Logger.error(TAG, 'AES base64 encode error');
                resolve({ success: false, error: 'Base64 encoding failed' });
              }
            });
          });
        });
      } catch (error) {
        Logger.error(TAG, 'AES encrypt error: ' + error);
        resolve({ success: false, error: 'Unexpected error' });
      }
    });
  }

  /**
   * AES解密
   */
  public async aesDecrypt(encryptedMessage: string): Promise<EncryptionResult> {
    return new Promise((resolve) => {
      try {
        const aesGenerator: cryptoFramework.SymKeyGenerator = cryptoFramework.createSymKeyGenerator(AES128);
        const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher(AES128_PKCS7);
        const base64Helper: util.Base64Helper = new util.Base64Helper();
        const keyData: Uint8Array = base64Helper.decodeSync(AES_ENCRYPT_KEY);
        const keyBlob: cryptoFramework.DataBlob = { data: keyData };

        aesGenerator.convertKey(keyBlob, (err, symKey) => {
          if (err) {
            Logger.error(TAG, 'AES convertKey error: ' + (err as BusinessError).code);
            resolve({ success: false, error: 'Key conversion failed' });
            return;
          }

          cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, symKey, null, (err, data) => {
            if (err) {
              Logger.error(TAG, 'AES cipher init error: ' + (err as BusinessError).code);
              resolve({ success: false, error: 'Cipher initialization failed' });
              return;
            }

            try {
              const encryptedData: Uint8Array = base64Helper.decodeSync(encryptedMessage);
              const input: cryptoFramework.DataBlob = { data: encryptedData };

              cipher.doFinal(input, (err, data) => {
                if (err) {
                  Logger.error(TAG, 'AES decrypt doFinal error: ' + (err as BusinessError).code);
                  resolve({ success: false, error: 'Decryption failed' });
                  return;
                }

                try {
                  const result: string = this.uint8ArrayToString(data.data);
                  Logger.info(TAG, 'AES decryption successful');
                  resolve({ success: true, data: result });
                } catch (error) {
                  Logger.error(TAG, 'AES string conversion error');
                  resolve({ success: false, error: 'String conversion failed' });
                }
              });
            } catch (error) {
              Logger.error(TAG, 'AES base64 decode error');
              resolve({ success: false, error: 'Base64 decoding failed' });
            }
          });
        });
      } catch (error) {
        Logger.error(TAG, 'AES decrypt error: ' + error);
        resolve({ success: false, error: 'Unexpected error' });
      }
    });
  }

  /**
   * RSA加密
   */
  public async rsaEncrypt(message: string): Promise<EncryptionResult> {
    return new Promise((resolve) => {
      try {
        const rsaGenerator: cryptoFramework.AsyKeyGenerator = cryptoFramework.createAsyKeyGenerator(RSA512_PRIMES_2);
        const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher(RSA512_PKCS1);
        const base64Helper: util.Base64Helper = new util.Base64Helper();
        const pubKeyData: Uint8Array = base64Helper.decodeSync(RSA_ENCRYPT_KEY);
        const pubKeyBlob: cryptoFramework.DataBlob = { data: pubKeyData };

        rsaGenerator.convertKey(pubKeyBlob, null, (err, keyPair) => {
          if (err) {
            Logger.error(TAG, 'RSA convertKey error: ' + (err as BusinessError).code);
            resolve({ success: false, error: 'Key conversion failed' });
            return;
          }

          cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, keyPair.pubKey, null, (err, data) => {
            if (err) {
              Logger.error(TAG, 'RSA cipher init error: ' + (err as BusinessError).code);
              resolve({ success: false, error: 'Cipher initialization failed' });
              return;
            }

            const input: cryptoFramework.DataBlob = { data: this.stringToUint8Array(message) };
            cipher.doFinal(input, (err, data) => {
              if (err) {
                Logger.error(TAG, 'RSA encrypt doFinal error: ' + (err as BusinessError).code);
                resolve({ success: false, error: 'Encryption failed' });
                return;
              }

              try {
                const result: string = base64Helper.encodeToStringSync(data.data);
                Logger.info(TAG, 'RSA encryption successful');
                resolve({ success: true, data: result });
              } catch (error) {
                Logger.error(TAG, 'RSA base64 encode error');
                resolve({ success: false, error: 'Base64 encoding failed' });
              }
            });
          });
        });
      } catch (error) {
        Logger.error(TAG, 'RSA encrypt error: ' + error);
        resolve({ success: false, error: 'Unexpected error' });
      }
    });
  }

  /**
   * RSA解密
   */
  public async rsaDecrypt(encryptedMessage: string): Promise<EncryptionResult> {
    return new Promise((resolve) => {
      try {
        const rsaGenerator: cryptoFramework.AsyKeyGenerator = cryptoFramework.createAsyKeyGenerator(RSA512_PRIMES_2);
        const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher(RSA512_PKCS1);
        const base64Helper: util.Base64Helper = new util.Base64Helper();
        const priKeyData: Uint8Array = base64Helper.decodeSync(RSA_DECRYPT_KEY);
        const priKeyBlob: cryptoFramework.DataBlob = { data: priKeyData };

        rsaGenerator.convertKey(null, priKeyBlob, (err, keyPair) => {
          if (err) {
            Logger.error(TAG, 'RSA convertKey error: ' + (err as BusinessError).code);
            resolve({ success: false, error: 'Key conversion failed' });
            return;
          }

          cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, keyPair.priKey, null, (err, data) => {
            if (err) {
              Logger.error(TAG, 'RSA cipher init error: ' + (err as BusinessError).code);
              resolve({ success: false, error: 'Cipher initialization failed' });
              return;
            }

            try {
              const encryptedData: Uint8Array = base64Helper.decodeSync(encryptedMessage);
              const input: cryptoFramework.DataBlob = { data: encryptedData };

              cipher.doFinal(input, (err, data) => {
                if (err) {
                  Logger.error(TAG, 'RSA decrypt doFinal error: ' + (err as BusinessError).code);
                  resolve({ success: false, error: 'Decryption failed' });
                  return;
                }

                try {
                  const result: string = this.uint8ArrayToString(data.data);
                  Logger.info(TAG, 'RSA decryption successful');
                  resolve({ success: true, data: result });
                } catch (error) {
                  Logger.error(TAG, 'RSA string conversion error');
                  resolve({ success: false, error: 'String conversion failed' });
                }
              });
            } catch (error) {
              Logger.error(TAG, 'RSA base64 decode error');
              resolve({ success: false, error: 'Base64 decoding failed' });
            }
          });
        });
      } catch (error) {
        Logger.error(TAG, 'RSA decrypt error: ' + error);
        resolve({ success: false, error: 'Unexpected error' });
      }
    });
  }

  /**
   * 通用加密方法
   */
  public async encrypt(message: string, type: EncryptionType = EncryptionType.AES): Promise<EncryptionResult> {
    switch (type) {
      case EncryptionType.AES:
        return await this.aesEncrypt(message);
      case EncryptionType.RSA:
        return await this.rsaEncrypt(message);
      default:
        return { success: false, error: 'Unsupported encryption type' };
    }
  }

  /**
   * 通用解密方法
   */
  public async decrypt(encryptedMessage: string, type: EncryptionType = EncryptionType.AES): Promise<EncryptionResult> {
    switch (type) {
      case EncryptionType.AES:
        return await this.aesDecrypt(encryptedMessage);
      case EncryptionType.RSA:
        return await this.rsaDecrypt(encryptedMessage);
      default:
        return { success: false, error: 'Unsupported encryption type' };
    }
  }
}

// 导出单例实例
export const cacheEncryptionService: CacheEncryptionService = CacheEncryptionService.getInstance(); 