/*
 * 缓存管理器
 * 整合加密服务、数据库助手和缓存策略，提供统一的缓存API
 */
import { CacheEncryptionService, EncryptionType, EncryptionResult } from './CacheEncryptionService';
import { CacheDatabaseHelper, CacheItem, DatabaseResult, CacheStatistics as DbCacheStatistics } from './CacheDatabaseHelper';
import { 
  ICacheStrategy, 
  CacheStrategyConfig, 
  CacheStrategyFactory, 
  CacheStrategyType,
  DEFAULT_LRU_CONFIG,
  CacheStrategyResult
} from './CacheStrategy';
import { util } from '@kit.ArkTS';
import Logger from '../model/Logger';

const TAG: string = '[CacheManager]';

// 缓存管理器配置
export interface CacheManagerConfig {
  encryptionType: EncryptionType;
  strategyConfig: CacheStrategyConfig;
  enableEncryption: boolean;
  autoCleanup: boolean;
  cleanupInterval?: number;
}

// 缓存操作结果
export interface CacheResult<T> {
  success: boolean;
  data?: T;
  error?: string;
  fromCache?: boolean;
  encrypted?: boolean;
}

// 缓存项输入数据
export interface CacheItemInput {
  key: string;
  data: Record<string, ESObject> | ESObject[] | string; // 支持JSON对象、数组、字符串
  ttl?: number; // 生存时间（毫秒）
}

// 缓存统计信息
export interface CacheStatistics {
  totalItems: number;
  itemsByType: Record<string, number>;
  strategy: string;
  encryptionEnabled: boolean;
  lastCleanup?: number;
}

/**
 * 缓存管理器
 * 提供统一的缓存管理功能
 */
export class CacheManager {
  private static instance: CacheManager;
  private encryptionService: CacheEncryptionService;
  private databaseHelper: CacheDatabaseHelper;
  private strategy: ICacheStrategy;
  private config: CacheManagerConfig;
  private cleanupTimer: number | null = null;
  private isInitialized: boolean = false;

  private constructor() {
    this.encryptionService = CacheEncryptionService.getInstance();
    this.databaseHelper = CacheDatabaseHelper.getInstance();
    // 默认配置
    this.config = {
      encryptionType: EncryptionType.AES,
      strategyConfig: DEFAULT_LRU_CONFIG,
      enableEncryption: true,
      autoCleanup: true,
      cleanupInterval: 60 * 60 * 1000 // 1小时
    };
    this.strategy = CacheStrategyFactory.createStrategy(this.config.strategyConfig);
  }

  /**
   * 获取单例实例
   */
  public static getInstance(): CacheManager {
    if (!CacheManager.instance) {
      CacheManager.instance = new CacheManager();
    }
    return CacheManager.instance;
  }

  /**
   * 初始化缓存管理器
   */
  public async initialize(config?: Partial<CacheManagerConfig>): Promise<boolean> {
    if (this.isInitialized) {
      return true;
    }

    try {
      // 合并配置
      if (config) {
        const mergedConfig: CacheManagerConfig = {
          encryptionType: config.encryptionType || this.config.encryptionType,
          strategyConfig: config.strategyConfig || this.config.strategyConfig,
          enableEncryption: config.enableEncryption !== undefined ? config.enableEncryption : this.config.enableEncryption,
          autoCleanup: config.autoCleanup !== undefined ? config.autoCleanup : this.config.autoCleanup,
          cleanupInterval: config.cleanupInterval || this.config.cleanupInterval
        };
        this.config = mergedConfig;
        // 重新创建策略
        this.strategy = CacheStrategyFactory.createStrategy(this.config.strategyConfig);
      }

      // 初始化数据库
      const dbInitResult: boolean = await this.databaseHelper.initialize();
      if (!dbInitResult) {
        Logger.error(TAG, '数据库初始化失败');
        return false;
      }

      // 启动自动清理
      if (this.config.autoCleanup) {
        this.startAutoCleanup();
      }

      this.isInitialized = true;
      Logger.info(TAG, '缓存管理器初始化成功');
      return true;
    } catch (error) {
      Logger.error(TAG, '缓存管理器初始化失败: ' + error);
      return false;
    }
  }

  /**
   * 设置缓存项
   */
  public async set(input: CacheItemInput): Promise<CacheResult<boolean>> {
    if (!this.isInitialized) {
      return { success: false, error: '缓存管理器未初始化' };
    }

    try {
      // 检查数据类型
      const dataType: 'json' | 'array' | 'string' = this.detectDataType(input.data);
      
      // 序列化数据
      const serializedData: string = this.serializeData(input.data, dataType);
      
      // 加密数据
      let finalData: string = serializedData;
      if (this.config.enableEncryption) {
        const encryptResult: EncryptionResult = await this.encryptionService.encrypt(
          serializedData, 
          this.config.encryptionType
        );
        if (!encryptResult.success) {
          return { success: false, error: '数据加密失败: ' + encryptResult.error };
        }
        finalData = encryptResult.data!;
      }

      // 生成缓存项
      const now: number = Date.now();
      const cacheItem: CacheItem = {
        id: this.generateId(),
        key: input.key,
        data: finalData,
        dataType: dataType,
        timestamp: now,
        accessCount: 0,
        lastAccessed: now,
        expiryTime: input.ttl ? now + input.ttl : undefined
      };

      // 获取当前所有缓存项
      const currentItemsResult: DatabaseResult<CacheItem[]> = await this.databaseHelper.getAllCacheItems();
      if (!currentItemsResult.success) {
        return { success: false, error: '获取当前缓存项失败: ' + currentItemsResult.error };
      }

      const currentItems: CacheItem[] = currentItemsResult.data || [];

      // 检查是否已存在
      const existingItem: CacheItem | undefined = currentItems.find(item => item.key === input.key);
      if (existingItem) {
        // 更新现有项
        const updatedItem: CacheItem = {
          id: existingItem.id,
          key: cacheItem.key,
          data: cacheItem.data,
          dataType: cacheItem.dataType,
          timestamp: cacheItem.timestamp,
          accessCount: existingItem.accessCount,
          lastAccessed: cacheItem.lastAccessed,
          expiryTime: cacheItem.expiryTime
        };
        
        const updateResult: DatabaseResult<boolean> = await this.databaseHelper.updateCacheItem(updatedItem);
        if (!updateResult.success) {
          return { success: false, error: '更新缓存项失败: ' + updateResult.error };
        }
        
        Logger.info(TAG, `缓存项已更新: ${input.key}`);
        return { 
          success: true, 
          data: true, 
          encrypted: this.config.enableEncryption 
        };
      }

      // 检查缓存策略
      const strategyResult: CacheStrategyResult = this.strategy.canAddItem(cacheItem, currentItems);
      
      // 删除需要淘汰的项目
      for (const itemToRemove of strategyResult.itemsToRemove) {
        await this.databaseHelper.deleteCacheItem(itemToRemove.key);
        Logger.info(TAG, `根据策略删除缓存项: ${itemToRemove.key}`);
      }

      if (!strategyResult.canAdd) {
        return { success: false, error: '缓存策略不允许添加新项目' };
      }

      // 插入新项
      const insertResult: DatabaseResult<boolean> = await this.databaseHelper.insertCacheItem(cacheItem);
      if (!insertResult.success) {
        return { success: false, error: '插入缓存项失败: ' + insertResult.error };
      }

      Logger.info(TAG, `缓存项已添加: ${input.key}, 策略: ${strategyResult.reason}`);
      return { 
        success: true, 
        data: true, 
        encrypted: this.config.enableEncryption 
      };
    } catch (error) {
      Logger.error(TAG, '设置缓存项失败: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 获取缓存项
   */
  public async get<T = ESObject>(key: string): Promise<CacheResult<T>> {
    if (!this.isInitialized) {
      return { success: false, error: '缓存管理器未初始化' };
    }

    try {
      // 从数据库获取
      const getResult: DatabaseResult<CacheItem> = await this.databaseHelper.getCacheItem(key);
      if (!getResult.success) {
        return { success: false, error: '缓存项不存在' };
      }

      const cacheItem: CacheItem = getResult.data!;

      // 检查是否过期
      if (cacheItem.expiryTime && Date.now() > cacheItem.expiryTime) {
        // 删除过期项
        await this.databaseHelper.deleteCacheItem(key);
        return { success: false, error: '缓存项已过期' };
      }

      // 更新访问信息
      const updatedItem: CacheItem = this.strategy.updateItemOnAccess(cacheItem, []);
      await this.databaseHelper.updateCacheItem(updatedItem);

      // 解密数据
      let decryptedData: string = cacheItem.data;
      if (this.config.enableEncryption) {
        const decryptResult: EncryptionResult = await this.encryptionService.decrypt(
          cacheItem.data, 
          this.config.encryptionType
        );
        if (!decryptResult.success) {
          return { success: false, error: '数据解密失败: ' + decryptResult.error };
        }
        decryptedData = decryptResult.data!;
      }

      // 反序列化数据
      const deserializedData: T = this.deserializeData(decryptedData, cacheItem.dataType) as T;

      Logger.info(TAG, `缓存项已获取: ${key}, 访问次数: ${updatedItem.accessCount}`);
      return { 
        success: true, 
        data: deserializedData, 
        fromCache: true,
        encrypted: this.config.enableEncryption 
      };
    } catch (error) {
      Logger.error(TAG, '获取缓存项失败: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 删除缓存项
   */
  public async delete(key: string): Promise<CacheResult<boolean>> {
    if (!this.isInitialized) {
      return { success: false, error: '缓存管理器未初始化' };
    }

    try {
      const deleteResult: DatabaseResult<boolean> = await this.databaseHelper.deleteCacheItem(key);
      if (!deleteResult.success) {
        return { success: false, error: '删除缓存项失败: ' + deleteResult.error };
      }

      Logger.info(TAG, `缓存项已删除: ${key}`);
      return { success: true, data: deleteResult.data };
    } catch (error) {
      Logger.error(TAG, '删除缓存项失败: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 清空所有缓存
   */
  public async clear(): Promise<CacheResult<boolean>> {
    if (!this.isInitialized) {
      return { success: false, error: '缓存管理器未初始化' };
    }

    try {
      const clearResult: DatabaseResult<boolean> = await this.databaseHelper.clearAllCache();
      if (!clearResult.success) {
        return { success: false, error: '清空缓存失败: ' + clearResult.error };
      }

      Logger.info(TAG, '所有缓存已清空');
      return { success: true, data: clearResult.data };
    } catch (error) {
      Logger.error(TAG, '清空缓存失败: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 检查缓存项是否存在
   */
  public async has(key: string): Promise<boolean> {
    if (!this.isInitialized) {
      return false;
    }

    try {
      const getResult: DatabaseResult<CacheItem> = await this.databaseHelper.getCacheItem(key);
      if (!getResult.success) {
        return false;
      }

      const cacheItem: CacheItem = getResult.data!;
      
      // 检查是否过期
      if (cacheItem.expiryTime && Date.now() > cacheItem.expiryTime) {
        // 删除过期项
        await this.databaseHelper.deleteCacheItem(key);
        return false;
      }

      return true;
    } catch (error) {
      Logger.error(TAG, '检查缓存项存在性失败: ' + error);
      return false;
    }
  }

  /**
   * 获取缓存统计信息
   */
  public async getStatistics(): Promise<CacheResult<CacheStatistics>> {
    if (!this.isInitialized) {
      return { success: false, error: '缓存管理器未初始化' };
    }

    try {
      const statsResult: DatabaseResult<DbCacheStatistics> = 
        await this.databaseHelper.getCacheStatistics();
      
      if (!statsResult.success) {
        return { success: false, error: '获取统计信息失败: ' + statsResult.error };
      }

      const dbStats: DbCacheStatistics = statsResult.data!;
      const stats: CacheStatistics = {
        totalItems: dbStats.total,
        itemsByType: dbStats.byType,
        strategy: this.strategy.getStrategyType(),
        encryptionEnabled: this.config.enableEncryption
      };

      return { success: true, data: stats };
    } catch (error) {
      Logger.error(TAG, '获取统计信息失败: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 手动清理过期项
   */
  public async cleanup(): Promise<CacheResult<number>> {
    if (!this.isInitialized) {
      return { success: false, error: '缓存管理器未初始化' };
    }

    try {
      const cleanupResult: DatabaseResult<number> = await this.databaseHelper.deleteExpiredCacheItems();
      if (!cleanupResult.success) {
        return { success: false, error: '清理过期项失败: ' + cleanupResult.error };
      }

      Logger.info(TAG, `清理了${cleanupResult.data}个过期项`);
      return { success: true, data: cleanupResult.data };
    } catch (error) {
      Logger.error(TAG, '清理过期项失败: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 按类型获取缓存项
   */
  public async getByType(dataType: 'json' | 'array' | 'string'): Promise<CacheResult<Record<string, ESObject>>> {
    if (!this.isInitialized) {
      return { success: false, error: '缓存管理器未初始化' };
    }

    try {
      const itemsResult: DatabaseResult<CacheItem[]> = await this.databaseHelper.getCacheItemsByType(dataType);
      if (!itemsResult.success) {
        return { success: false, error: '按类型获取缓存项失败: ' + itemsResult.error };
      }

      const items: CacheItem[] = itemsResult.data || [];
      const result: Record<string, ESObject> = {};

      for (const item of items) {
        try {
          // 检查是否过期
          if (item.expiryTime && Date.now() > item.expiryTime) {
            await this.databaseHelper.deleteCacheItem(item.key);
            continue;
          }

          // 解密数据
          let decryptedData: string = item.data;
          if (this.config.enableEncryption) {
            const decryptResult: EncryptionResult = await this.encryptionService.decrypt(
              item.data, 
              this.config.encryptionType
            );
            if (!decryptResult.success) {
              Logger.error(TAG, `解密失败: ${item.key}`);
              continue;
            }
            decryptedData = decryptResult.data!;
          }

          // 反序列化数据
          const deserializedData: ESObject = this.deserializeData(decryptedData, item.dataType);
          result[item.key] = deserializedData;
        } catch (error) {
          Logger.error(TAG, `处理缓存项失败: ${item.key}, ${error}`);
        }
      }

      return { success: true, data: result };
    } catch (error) {
      Logger.error(TAG, '按类型获取缓存项失败: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 启动自动清理
   */
  private startAutoCleanup(): void {
    if (this.cleanupTimer) {
      clearInterval(this.cleanupTimer);
    }

    const interval: number = this.config.cleanupInterval || 60 * 60 * 1000; // 默认1小时
    this.cleanupTimer = setInterval(async () => {
      const cleanupResult: CacheResult<number> = await this.cleanup();
      if (cleanupResult.success) {
        Logger.info(TAG, `自动清理完成，清理了${cleanupResult.data}个过期项`);
      } else {
        Logger.error(TAG, '自动清理失败: ' + cleanupResult.error);
      }
    }, interval);

    Logger.info(TAG, `自动清理已启动，间隔: ${interval}ms`);
  }

  /**
   * 停止自动清理
   */
  private stopAutoCleanup(): void {
    if (this.cleanupTimer) {
      clearInterval(this.cleanupTimer);
      this.cleanupTimer = null;
      Logger.info(TAG, '自动清理已停止');
    }
  }

  /**
   * 检测数据类型
   */
  private detectDataType(data: Record<string, ESObject> | ESObject[] | string): 'json' | 'array' | 'string' {
    if (typeof data === 'string') {
      return 'string';
    } else if (Array.isArray(data)) {
      return 'array';
    } else {
      return 'json';
    }
  }

  /**
   * 序列化数据
   */
  private serializeData(data: Record<string, ESObject> | ESObject[] | string, dataType: 'json' | 'array' | 'string'): string {
    if (dataType === 'string') {
      return data as string;
    } else {
      return JSON.stringify(data);
    }
  }

  /**
   * 反序列化数据
   */
  private deserializeData(data: string, dataType: 'json' | 'array' | 'string'): ESObject {
    if (dataType === 'string') {
      return data;
    } else {
      return JSON.parse(data);
    }
  }

  /**
   * 生成唯一ID
   */
  private generateId(): string {
    return Date.now().toString(36) + Math.random().toString(36).substring(2);
  }

  /**
   * 销毁缓存管理器
   */
  public destroy(): void {
    this.stopAutoCleanup();
    this.isInitialized = false;
    Logger.info(TAG, '缓存管理器已销毁');
  }
}

// 导出单例实例
export const cacheManager: CacheManager = CacheManager.getInstance();

// 默认配置
export const DEFAULT_CACHE_CONFIG: CacheManagerConfig = {
  encryptionType: EncryptionType.AES,
  strategyConfig: DEFAULT_LRU_CONFIG,
  enableEncryption: true,
  autoCleanup: true,
  cleanupInterval: 60 * 60 * 1000 // 1小时
}; 