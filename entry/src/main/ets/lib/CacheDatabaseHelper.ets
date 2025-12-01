/*
 * 缓存数据库助手
 * 基于鸿蒙关系型数据库实现缓存数据管理
 */
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import Logger from '../model/Logger';

const TAG: string = '[CacheDatabaseHelper]';

// 数据库配置
const DATABASE_NAME: string = 'CacheDatabase.db';
const DATABASE_VERSION: number = 1;
const TABLE_NAME: string = 'cache_items';

// 缓存项接口
export interface CacheItem {
  id: string;
  key: string;
  data: string; // 加密后的数据
  dataType: 'json' | 'array' | 'string';
  timestamp: number;
  accessCount: number;
  lastAccessed: number;
  expiryTime?: number;
}

// 数据库查询结果
export interface DatabaseResult<T> {
  success: boolean;
  data?: T;
  error?: string;
}

// 缓存统计信息接口
export interface CacheStatistics {
  total: number;
  byType: Record<string, number>;
}

/**
 * 缓存数据库助手类
 * 提供数据库CRUD操作
 */
export class CacheDatabaseHelper {
  private static instance: CacheDatabaseHelper;
  private rdbStore: relationalStore.RdbStore | null = null;
  private isInitialized: boolean = false;

  private constructor() {}

  /**
   * 获取单例实例
   */
  public static getInstance(): CacheDatabaseHelper {
    if (!CacheDatabaseHelper.instance) {
      CacheDatabaseHelper.instance = new CacheDatabaseHelper();
    }
    return CacheDatabaseHelper.instance;
  }

  /**
   * 初始化数据库
   */
  public async initialize(): Promise<boolean> {
    if (this.isInitialized) {
      return true;
    }

    try {
      // 数据库配置
      const config: relationalStore.StoreConfig = {
        name: DATABASE_NAME,
        securityLevel: relationalStore.SecurityLevel.S1,
        encrypt: false
      };

      // 创建数据库
      this.rdbStore = await relationalStore.getRdbStore(getContext(), config);
      
      // 创建表
      await this.createTable();
      
      this.isInitialized = true;
      Logger.info(TAG, 'Database initialized successfully');
      return true;
    } catch (error) {
      Logger.error(TAG, 'Database initialization failed: ' + error);
      return false;
    }
  }

  /**
   * 创建缓存表
   */
  private async createTable(): Promise<void> {
    if (!this.rdbStore) {
      throw new Error('Database not initialized');
    }

    const createTableSql: string = `
      CREATE TABLE IF NOT EXISTS ${TABLE_NAME} (
        id TEXT PRIMARY KEY,
        key TEXT NOT NULL UNIQUE,
        data TEXT NOT NULL,
        dataType TEXT NOT NULL,
        timestamp INTEGER NOT NULL,
        accessCount INTEGER NOT NULL DEFAULT 0,
        lastAccessed INTEGER NOT NULL,
        expiryTime INTEGER
      )
    `;

    await this.rdbStore.executeSql(createTableSql);
    Logger.info(TAG, 'Cache table created successfully');
  }

  /**
   * 插入缓存项
   */
  public async insertCacheItem(item: CacheItem): Promise<DatabaseResult<boolean>> {
    if (!this.rdbStore) {
      return { success: false, error: 'Database not initialized' };
    }

    try {
      const valueBucket: relationalStore.ValuesBucket = {
        'id': item.id,
        'key': item.key,
        'data': item.data,
        'dataType': item.dataType,
        'timestamp': item.timestamp,
        'accessCount': item.accessCount,
        'lastAccessed': item.lastAccessed,
        'expiryTime': item.expiryTime || null
      };

      const rowId: number = await this.rdbStore.insert(TABLE_NAME, valueBucket);
      Logger.info(TAG, `Cache item inserted with rowId: ${rowId}`);
      return { success: true, data: true };
    } catch (error) {
      Logger.error(TAG, 'Insert cache item failed: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 更新缓存项
   */
  public async updateCacheItem(item: CacheItem): Promise<DatabaseResult<boolean>> {
    if (!this.rdbStore) {
      return { success: false, error: 'Database not initialized' };
    }

    try {
      const valueBucket: relationalStore.ValuesBucket = {
        'data': item.data,
        'dataType': item.dataType,
        'timestamp': item.timestamp,
        'accessCount': item.accessCount,
        'lastAccessed': item.lastAccessed,
        'expiryTime': item.expiryTime || null
      };

      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      predicates.equalTo('key', item.key);

      const rowsAffected: number = await this.rdbStore.update(valueBucket, predicates);
      Logger.info(TAG, `Cache item updated, rows affected: ${rowsAffected}`);
      return { success: true, data: rowsAffected > 0 };
    } catch (error) {
      Logger.error(TAG, 'Update cache item failed: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 根据键获取缓存项
   */
  public async getCacheItem(key: string): Promise<DatabaseResult<CacheItem>> {
    if (!this.rdbStore) {
      return { success: false, error: 'Database not initialized' };
    }

    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      predicates.equalTo('key', key);

      const resultSet: relationalStore.ResultSet = await this.rdbStore.query(predicates);
      
      if (resultSet.goToFirstRow()) {
        const item: CacheItem = {
          id: resultSet.getString(resultSet.getColumnIndex('id')),
          key: resultSet.getString(resultSet.getColumnIndex('key')),
          data: resultSet.getString(resultSet.getColumnIndex('data')),
          dataType: resultSet.getString(resultSet.getColumnIndex('dataType')) as 'json' | 'array' | 'string',
          timestamp: resultSet.getLong(resultSet.getColumnIndex('timestamp')),
          accessCount: resultSet.getLong(resultSet.getColumnIndex('accessCount')),
          lastAccessed: resultSet.getLong(resultSet.getColumnIndex('lastAccessed')),
          expiryTime: resultSet.isColumnNull(resultSet.getColumnIndex('expiryTime')) ? 
                      undefined : resultSet.getLong(resultSet.getColumnIndex('expiryTime'))
        };

        resultSet.close();
        Logger.info(TAG, `Cache item retrieved: ${key}`);
        return { success: true, data: item };
      } else {
        resultSet.close();
        return { success: false, error: 'Cache item not found' };
      }
    } catch (error) {
      Logger.error(TAG, 'Get cache item failed: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 删除缓存项
   */
  public async deleteCacheItem(key: string): Promise<DatabaseResult<boolean>> {
    if (!this.rdbStore) {
      return { success: false, error: 'Database not initialized' };
    }

    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      predicates.equalTo('key', key);

      const rowsAffected: number = await this.rdbStore.delete(predicates);
      Logger.info(TAG, `Cache item deleted, rows affected: ${rowsAffected}`);
      return { success: true, data: rowsAffected > 0 };
    } catch (error) {
      Logger.error(TAG, 'Delete cache item failed: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 获取所有缓存项
   */
  public async getAllCacheItems(): Promise<DatabaseResult<CacheItem[]>> {
    if (!this.rdbStore) {
      return { success: false, error: 'Database not initialized' };
    }

    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      const resultSet: relationalStore.ResultSet = await this.rdbStore.query(predicates);
      
      const items: CacheItem[] = [];
      
      if (resultSet.goToFirstRow()) {
        do {
          const item: CacheItem = {
            id: resultSet.getString(resultSet.getColumnIndex('id')),
            key: resultSet.getString(resultSet.getColumnIndex('key')),
            data: resultSet.getString(resultSet.getColumnIndex('data')),
            dataType: resultSet.getString(resultSet.getColumnIndex('dataType')) as 'json' | 'array' | 'string',
            timestamp: resultSet.getLong(resultSet.getColumnIndex('timestamp')),
            accessCount: resultSet.getLong(resultSet.getColumnIndex('accessCount')),
            lastAccessed: resultSet.getLong(resultSet.getColumnIndex('lastAccessed')),
            expiryTime: resultSet.isColumnNull(resultSet.getColumnIndex('expiryTime')) ? 
                        undefined : resultSet.getLong(resultSet.getColumnIndex('expiryTime'))
          };
          items.push(item);
        } while (resultSet.goToNextRow());
      }

      resultSet.close();
      Logger.info(TAG, `Retrieved ${items.length} cache items`);
      return { success: true, data: items };
    } catch (error) {
      Logger.error(TAG, 'Get all cache items failed: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 清空所有缓存
   */
  public async clearAllCache(): Promise<DatabaseResult<boolean>> {
    if (!this.rdbStore) {
      return { success: false, error: 'Database not initialized' };
    }

    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      const rowsAffected: number = await this.rdbStore.delete(predicates);
      Logger.info(TAG, `All cache cleared, rows affected: ${rowsAffected}`);
      return { success: true, data: rowsAffected > 0 };
    } catch (error) {
      Logger.error(TAG, 'Clear all cache failed: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 根据数据类型获取缓存项
   */
  public async getCacheItemsByType(dataType: 'json' | 'array' | 'string'): Promise<DatabaseResult<CacheItem[]>> {
    if (!this.rdbStore) {
      return { success: false, error: 'Database not initialized' };
    }

    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      predicates.equalTo('dataType', dataType);

      const resultSet: relationalStore.ResultSet = await this.rdbStore.query(predicates);
      const items: CacheItem[] = [];
      
      if (resultSet.goToFirstRow()) {
        do {
          const item: CacheItem = {
            id: resultSet.getString(resultSet.getColumnIndex('id')),
            key: resultSet.getString(resultSet.getColumnIndex('key')),
            data: resultSet.getString(resultSet.getColumnIndex('data')),
            dataType: resultSet.getString(resultSet.getColumnIndex('dataType')) as 'json' | 'array' | 'string',
            timestamp: resultSet.getLong(resultSet.getColumnIndex('timestamp')),
            accessCount: resultSet.getLong(resultSet.getColumnIndex('accessCount')),
            lastAccessed: resultSet.getLong(resultSet.getColumnIndex('lastAccessed')),
            expiryTime: resultSet.isColumnNull(resultSet.getColumnIndex('expiryTime')) ? 
                        undefined : resultSet.getLong(resultSet.getColumnIndex('expiryTime'))
          };
          items.push(item);
        } while (resultSet.goToNextRow());
      }

      resultSet.close();
      Logger.info(TAG, `Retrieved ${items.length} cache items of type: ${dataType}`);
      return { success: true, data: items };
    } catch (error) {
      Logger.error(TAG, 'Get cache items by type failed: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 获取过期的缓存项
   */
  public async getExpiredCacheItems(): Promise<DatabaseResult<CacheItem[]>> {
    if (!this.rdbStore) {
      return { success: false, error: 'Database not initialized' };
    }

    try {
      const now: number = Date.now();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      predicates.isNotNull('expiryTime').and().lessThan('expiryTime', now);

      const resultSet: relationalStore.ResultSet = await this.rdbStore.query(predicates);
      const items: CacheItem[] = [];
      
      if (resultSet.goToFirstRow()) {
        do {
          const item: CacheItem = {
            id: resultSet.getString(resultSet.getColumnIndex('id')),
            key: resultSet.getString(resultSet.getColumnIndex('key')),
            data: resultSet.getString(resultSet.getColumnIndex('data')),
            dataType: resultSet.getString(resultSet.getColumnIndex('dataType')) as 'json' | 'array' | 'string',
            timestamp: resultSet.getLong(resultSet.getColumnIndex('timestamp')),
            accessCount: resultSet.getLong(resultSet.getColumnIndex('accessCount')),
            lastAccessed: resultSet.getLong(resultSet.getColumnIndex('lastAccessed')),
            expiryTime: resultSet.isColumnNull(resultSet.getColumnIndex('expiryTime')) ? 
                        undefined : resultSet.getLong(resultSet.getColumnIndex('expiryTime'))
          };
          items.push(item);
        } while (resultSet.goToNextRow());
      }

      resultSet.close();
      Logger.info(TAG, `Retrieved ${items.length} expired cache items`);
      return { success: true, data: items };
    } catch (error) {
      Logger.error(TAG, 'Get expired cache items failed: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 删除过期的缓存项
   */
  public async deleteExpiredCacheItems(): Promise<DatabaseResult<number>> {
    if (!this.rdbStore) {
      return { success: false, error: 'Database not initialized' };
    }

    try {
      const now: number = Date.now();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(TABLE_NAME);
      predicates.isNotNull('expiryTime').and().lessThan('expiryTime', now);

      const rowsAffected: number = await this.rdbStore.delete(predicates);
      Logger.info(TAG, `Expired cache items deleted, rows affected: ${rowsAffected}`);
      return { success: true, data: rowsAffected };
    } catch (error) {
      Logger.error(TAG, 'Delete expired cache items failed: ' + error);
      return { success: false, error: error.toString() };
    }
  }

  /**
   * 获取缓存统计信息
   */
  public async getCacheStatistics(): Promise<DatabaseResult<CacheStatistics>> {
    if (!this.rdbStore) {
      return { success: false, error: 'Database not initialized' };
    }

    try {
      // 获取总数
      const totalResult: relationalStore.ResultSet = await this.rdbStore.querySql(
        `SELECT COUNT(*) as total FROM ${TABLE_NAME}`
      );
      let total: number = 0;
      if (totalResult.goToFirstRow()) {
        total = totalResult.getLong(totalResult.getColumnIndex('total'));
      }
      totalResult.close();

      // 按类型统计
      const typeResult: relationalStore.ResultSet = await this.rdbStore.querySql(
        `SELECT dataType, COUNT(*) as count FROM ${TABLE_NAME} GROUP BY dataType`
      );
      const byType: Record<string, number> = {};
      if (typeResult.goToFirstRow()) {
        do {
          const dataType: string = typeResult.getString(typeResult.getColumnIndex('dataType'));
          const count: number = typeResult.getLong(typeResult.getColumnIndex('count'));
          byType[dataType] = count;
        } while (typeResult.goToNextRow());
      }
      typeResult.close();

      const statistics: CacheStatistics = {
        total: total,
        byType: byType
      };
      
      Logger.info(TAG, `Cache statistics retrieved: total=${total}, byType=${JSON.stringify(byType)}`);
      return { success: true, data: statistics };
    } catch (error) {
      Logger.error(TAG, 'Get cache statistics failed: ' + error);
      return { success: false, error: error.toString() };
    }
  }
}

// 导出单例实例
export const cacheDatabaseHelper: CacheDatabaseHelper = CacheDatabaseHelper.getInstance();