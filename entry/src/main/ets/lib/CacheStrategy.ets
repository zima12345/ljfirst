/*
 * 缓存策略接口和实现
 * 定义缓存淘汰机制，包括LRU、FIFO等策略
 */
import { CacheItem } from './CacheDatabaseHelper';
import Logger from '../model/Logger';

const TAG: string = '[CacheStrategy]';

// 缓存策略类型
export enum CacheStrategyType {
  LRU = 'LRU',           // 最近最少使用
  FIFO = 'FIFO',         // 先进先出
  CUSTOM = 'CUSTOM'      // 自定义策略
}

// 缓存策略配置
export interface CacheStrategyConfig {
  type: CacheStrategyType;
  maxSize: number;                    // 最大缓存数量
  maxMemorySize?: number;            // 最大内存大小（字节）
  ttl?: number;                      // 生存时间（毫秒）
  cleanupInterval?: number;          // 清理间隔（毫秒）
  customEvaluator?: (items: CacheItem[]) => CacheItem[]; // 自定义评估函数
}

// 缓存策略结果
export interface CacheStrategyResult {
  itemsToRemove: CacheItem[];        // 需要删除的项目
  canAdd: boolean;                   // 是否可以添加新项目
  reason?: string;                   // 操作原因
}

/**
 * 缓存策略接口
 * 定义缓存淘汰的基本行为
 */
export interface ICacheStrategy {
  /**
   * 检查是否可以添加新项目
   * @param newItem 新项目
   * @param currentItems 当前缓存项目
   * @returns 策略结果
   */
  canAddItem(newItem: CacheItem, currentItems: CacheItem[]): CacheStrategyResult;

  /**
   * 选择要淘汰的项目
   * @param currentItems 当前缓存项目
   * @param requiredSpace 需要的空间
   * @returns 要淘汰的项目列表
   */
  selectItemsToEvict(currentItems: CacheItem[], requiredSpace: number): CacheItem[];

  /**
   * 更新项目访问信息
   * @param item 访问的项目
   * @param currentItems 当前缓存项目
   * @returns 更新后的项目
   */
  updateItemOnAccess(item: CacheItem, currentItems: CacheItem[]): CacheItem;

  /**
   * 获取过期项目
   * @param currentItems 当前缓存项目
   * @returns 过期项目列表
   */
  getExpiredItems(currentItems: CacheItem[]): CacheItem[];

  /**
   * 获取策略类型
   */
  getStrategyType(): CacheStrategyType;
}

/**
 * LRU缓存策略实现
 * 最近最少使用策略
 */
export class LRUCacheStrategy implements ICacheStrategy {
  private config: CacheStrategyConfig;

  constructor(config: CacheStrategyConfig) {
    this.config = config;
    Logger.info(TAG, `LRU策略初始化: maxSize=${config.maxSize}, ttl=${config.ttl}`);
  }

  /**
   * 检查是否可以添加新项目
   */
  canAddItem(newItem: CacheItem, currentItems: CacheItem[]): CacheStrategyResult {
    const result: CacheStrategyResult = {
      itemsToRemove: [],
      canAdd: false
    };

    // 检查是否超过最大数量
    if (currentItems.length >= this.config.maxSize) {
      // 需要删除最近最少使用的项目
      const sortedItems: CacheItem[] = this.sortByLRU(currentItems);
      const itemsToRemove: CacheItem[] = sortedItems.slice(0, 1); // 删除1个最少使用的
      
      result.itemsToRemove = itemsToRemove;
      result.canAdd = true;
      result.reason = '缓存已满，应用LRU策略';
      Logger.info(TAG, `LRU策略：需要删除${itemsToRemove.length}个项目以腾出空间`);
    } else {
      result.canAdd = true;
      result.reason = '缓存未满，可以直接添加';
    }

    return result;
  }

  /**
   * 选择要淘汰的项目
   */
  selectItemsToEvict(currentItems: CacheItem[], requiredSpace: number): CacheItem[] {
    const sortedItems: CacheItem[] = this.sortByLRU(currentItems);
    const itemsToEvict: CacheItem[] = [];

    // 按LRU顺序选择要淘汰的项目
    for (let i = 0; i < Math.min(requiredSpace, sortedItems.length); i++) {
      itemsToEvict.push(sortedItems[i]);
    }

    Logger.info(TAG, `LRU策略：选择${itemsToEvict.length}个项目进行淘汰`);
    return itemsToEvict;
  }

  /**
   * 更新项目访问信息
   */
  updateItemOnAccess(item: CacheItem, currentItems: CacheItem[]): CacheItem {
    const now: number = Date.now();
    const updatedItem: CacheItem = {
      id: item.id,
      key: item.key,
      data: item.data,
      dataType: item.dataType,
      timestamp: item.timestamp,
      accessCount: item.accessCount + 1,
      lastAccessed: now,
      expiryTime: item.expiryTime
    };

    Logger.info(TAG, `LRU策略：更新项目访问信息 key=${item.key}, accessCount=${updatedItem.accessCount}`);
    return updatedItem;
  }

  /**
   * 获取过期项目
   */
  getExpiredItems(currentItems: CacheItem[]): CacheItem[] {
    if (!this.config.ttl) {
      return [];
    }

    const now: number = Date.now();
    const expiredItems: CacheItem[] = currentItems.filter(item => {
      // 如果设置了过期时间，使用过期时间
      if (item.expiryTime) {
        return now > item.expiryTime;
      }
      // 否则使用TTL计算
      return now - item.timestamp > this.config.ttl!;
    });

    Logger.info(TAG, `LRU策略：发现${expiredItems.length}个过期项目`);
    return expiredItems;
  }

  /**
   * 获取策略类型
   */
  getStrategyType(): CacheStrategyType {
    return CacheStrategyType.LRU;
  }

  /**
   * 按LRU顺序排序项目
   * @param items 项目列表
   * @returns 排序后的项目列表（最少使用的在前）
   */
  private sortByLRU(items: CacheItem[]): CacheItem[] {
    return items.sort((a, b) => {
      // 首先按最后访问时间排序
      if (a.lastAccessed !== b.lastAccessed) {
        return a.lastAccessed - b.lastAccessed;
      }
      // 其次按访问次数排序
      return a.accessCount - b.accessCount;
    });
  }
}

/**
 * FIFO缓存策略实现
 * 先进先出策略
 */
export class FIFOCacheStrategy implements ICacheStrategy {
  private config: CacheStrategyConfig;

  constructor(config: CacheStrategyConfig) {
    this.config = config;
    Logger.info(TAG, `FIFO策略初始化: maxSize=${config.maxSize}, ttl=${config.ttl}`);
  }

  /**
   * 检查是否可以添加新项目
   */
  canAddItem(newItem: CacheItem, currentItems: CacheItem[]): CacheStrategyResult {
    const result: CacheStrategyResult = {
      itemsToRemove: [],
      canAdd: false
    };

    // 检查是否超过最大数量
    if (currentItems.length >= this.config.maxSize) {
      // 需要删除最早添加的项目
      const sortedItems: CacheItem[] = this.sortByFIFO(currentItems);
      const itemsToRemove: CacheItem[] = sortedItems.slice(0, 1); // 删除1个最早的
      
      result.itemsToRemove = itemsToRemove;
      result.canAdd = true;
      result.reason = '缓存已满，应用FIFO策略';
      Logger.info(TAG, `FIFO策略：需要删除${itemsToRemove.length}个项目以腾出空间`);
    } else {
      result.canAdd = true;
      result.reason = '缓存未满，可以直接添加';
    }

    return result;
  }

  /**
   * 选择要淘汰的项目
   */
  selectItemsToEvict(currentItems: CacheItem[], requiredSpace: number): CacheItem[] {
    const sortedItems: CacheItem[] = this.sortByFIFO(currentItems);
    const itemsToEvict: CacheItem[] = [];

    // 按FIFO顺序选择要淘汰的项目
    for (let i = 0; i < Math.min(requiredSpace, sortedItems.length); i++) {
      itemsToEvict.push(sortedItems[i]);
    }

    Logger.info(TAG, `FIFO策略：选择${itemsToEvict.length}个项目进行淘汰`);
    return itemsToEvict;
  }

  /**
   * 更新项目访问信息
   */
  updateItemOnAccess(item: CacheItem, currentItems: CacheItem[]): CacheItem {
    // FIFO策略不需要更新访问信息，只增加访问计数
    const updatedItem: CacheItem = {
      id: item.id,
      key: item.key,
      data: item.data,
      dataType: item.dataType,
      timestamp: item.timestamp,
      accessCount: item.accessCount + 1,
      lastAccessed: item.lastAccessed,
      expiryTime: item.expiryTime
    };

    Logger.info(TAG, `FIFO策略：更新项目访问计数 key=${item.key}, accessCount=${updatedItem.accessCount}`);
    return updatedItem;
  }

  /**
   * 获取过期项目
   */
  getExpiredItems(currentItems: CacheItem[]): CacheItem[] {
    if (!this.config.ttl) {
      return [];
    }

    const now: number = Date.now();
    const expiredItems: CacheItem[] = currentItems.filter(item => {
      // 如果设置了过期时间，使用过期时间
      if (item.expiryTime) {
        return now > item.expiryTime;
      }
      // 否则使用TTL计算
      return now - item.timestamp > this.config.ttl!;
    });

    Logger.info(TAG, `FIFO策略：发现${expiredItems.length}个过期项目`);
    return expiredItems;
  }

  /**
   * 获取策略类型
   */
  getStrategyType(): CacheStrategyType {
    return CacheStrategyType.FIFO;
  }

  /**
   * 按FIFO顺序排序项目
   * @param items 项目列表
   * @returns 排序后的项目列表（最早添加的在前）
   */
  private sortByFIFO(items: CacheItem[]): CacheItem[] {
    return items.sort((a, b) => a.timestamp - b.timestamp);
  }
}

/**
 * 自定义缓存策略实现
 * 用户可以提供自定义评估函数
 */
export class CustomCacheStrategy implements ICacheStrategy {
  private config: CacheStrategyConfig;

  constructor(config: CacheStrategyConfig) {
    this.config = config;
    if (!config.customEvaluator) {
      throw new Error('自定义策略必须提供评估函数');
    }
    Logger.info(TAG, `自定义策略初始化: maxSize=${config.maxSize}`);
  }

  /**
   * 检查是否可以添加新项目
   */
  canAddItem(newItem: CacheItem, currentItems: CacheItem[]): CacheStrategyResult {
    const result: CacheStrategyResult = {
      itemsToRemove: [],
      canAdd: false
    };

    // 检查是否超过最大数量
    if (currentItems.length >= this.config.maxSize) {
      // 使用自定义评估函数
      const itemsToRemove: CacheItem[] = this.config.customEvaluator!(currentItems);
      
      result.itemsToRemove = itemsToRemove.slice(0, 1); // 只删除1个
      result.canAdd = true;
      result.reason = '缓存已满，应用自定义策略';
      Logger.info(TAG, `自定义策略：需要删除${result.itemsToRemove.length}个项目以腾出空间`);
    } else {
      result.canAdd = true;
      result.reason = '缓存未满，可以直接添加';
    }

    return result;
  }

  /**
   * 选择要淘汰的项目
   */
  selectItemsToEvict(currentItems: CacheItem[], requiredSpace: number): CacheItem[] {
    const candidateItems: CacheItem[] = this.config.customEvaluator!(currentItems);
    const itemsToEvict: CacheItem[] = candidateItems.slice(0, Math.min(requiredSpace, candidateItems.length));

    Logger.info(TAG, `自定义策略：选择${itemsToEvict.length}个项目进行淘汰`);
    return itemsToEvict;
  }

  /**
   * 更新项目访问信息
   */
  updateItemOnAccess(item: CacheItem, currentItems: CacheItem[]): CacheItem {
    const now: number = Date.now();
    const updatedItem: CacheItem = {
      id: item.id,
      key: item.key,
      data: item.data,
      dataType: item.dataType,
      timestamp: item.timestamp,
      accessCount: item.accessCount + 1,
      lastAccessed: now,
      expiryTime: item.expiryTime
    };

    Logger.info(TAG, `自定义策略：更新项目访问信息 key=${item.key}, accessCount=${updatedItem.accessCount}`);
    return updatedItem;
  }

  /**
   * 获取过期项目
   */
  getExpiredItems(currentItems: CacheItem[]): CacheItem[] {
    if (!this.config.ttl) {
      return [];
    }

    const now: number = Date.now();
    const expiredItems: CacheItem[] = currentItems.filter(item => {
      // 如果设置了过期时间，使用过期时间
      if (item.expiryTime) {
        return now > item.expiryTime;
      }
      // 否则使用TTL计算
      return now - item.timestamp > this.config.ttl!;
    });

    Logger.info(TAG, `自定义策略：发现${expiredItems.length}个过期项目`);
    return expiredItems;
  }

  /**
   * 获取策略类型
   */
  getStrategyType(): CacheStrategyType {
    return CacheStrategyType.CUSTOM;
  }
}

/**
 * 缓存策略工厂
 * 根据配置创建相应的缓存策略实例
 */
export class CacheStrategyFactory {
  /**
   * 创建缓存策略实例
   * @param config 策略配置
   * @returns 策略实例
   */
  public static createStrategy(config: CacheStrategyConfig): ICacheStrategy {
    switch (config.type) {
      case CacheStrategyType.LRU:
        return new LRUCacheStrategy(config);
      case CacheStrategyType.FIFO:
        return new FIFOCacheStrategy(config);
      case CacheStrategyType.CUSTOM:
        return new CustomCacheStrategy(config);
      default:
        throw new Error(`不支持的缓存策略类型: ${config.type}`);
    }
  }
}

// 预定义的策略配置
export const DEFAULT_LRU_CONFIG: CacheStrategyConfig = {
  type: CacheStrategyType.LRU,
  maxSize: 100,
  ttl: 24 * 60 * 60 * 1000, // 24小时
  cleanupInterval: 60 * 60 * 1000 // 1小时清理一次
};

export const DEFAULT_FIFO_CONFIG: CacheStrategyConfig = {
  type: CacheStrategyType.FIFO,
  maxSize: 100,
  ttl: 24 * 60 * 60 * 1000, // 24小时
  cleanupInterval: 60 * 60 * 1000 // 1小时清理一次
}; 