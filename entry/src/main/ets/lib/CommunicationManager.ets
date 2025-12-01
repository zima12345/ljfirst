/*
 * 统一通信管理器
 * 集成HTTP、MQTT、串口三个通信模块，提供统一的数据接口
 */
import { httpUtil, HttpResponse, HttpError } from './HTTPmodule';
import { MQTTClient, MQTTOptionsType, EVENTID } from './MQTTinstance';
import serialPort from "libentry.so";
import emitter from '@ohos.events.emitter';
import { CacheManager, CacheManagerConfig, CacheItemInput, CacheResult } from './CacheManager';
import { EncryptionType } from './CacheEncryptionService';
import { CacheStrategyType } from './CacheStrategy';
import Logger from '../model/Logger';

const TAG = '[CommunicationManager]';

// 通信类型枚举
export enum CommunicationType {
  HTTP = 'HTTP',
  MQTT = 'MQTT',
  SERIAL = 'SERIAL',
  CACHE = 'CACHE'
}

// 通信状态枚举
export enum CommunicationStatus {
  DISCONNECTED = 'DISCONNECTED',
  CONNECTING = 'CONNECTING',
  CONNECTED = 'CONNECTED',
  ERROR = 'ERROR'
}

// 统一数据接口
export interface CommunicationData {
  type: CommunicationType;
  timestamp: number;
  data: ESObject;
  status: CommunicationStatus;
  error?: string;
}

// HTTP配置接口
export interface HttpConfig {
  baseURL?: string;
  timeout?: number;
  headers?: Record<string, string>;
}

// MQTT配置接口
export interface MqttConfig extends MQTTOptionsType {
  autoReconnect?: boolean;
}

// 串口配置接口
export interface SerialConfig {
  port: string;
  baudRate: number;
  readInterval?: number;
}

// 缓存配置接口
export interface CacheConfig {
  encryptionType?: EncryptionType;
  strategyType?: CacheStrategyType;
  maxSize?: number;
  enableEncryption?: boolean;
  autoCleanup?: boolean;
  cleanupInterval?: number;
}

// 通信配置接口
export interface CommunicationConfig {
  http?: HttpConfig;
  mqtt?: MqttConfig;
  serial?: SerialConfig;
  cache?: CacheConfig;
}

// 数据回调类型定义
export type DataCallback = (data: CommunicationData) => void;

// 状态回调类型定义
export type StatusCallback = (type: CommunicationType, status: CommunicationStatus, error?: string) => void;

/**
 * 统一通信管理器类
 */
export class CommunicationManager {
  private static instance: CommunicationManager;
  private mqttClient: MQTTClient | null = null;
  private serialFd: number = -1;
  private serialTimer: number = -1;
  private cacheManager: CacheManager;
  private dataCallbacks: DataCallback[] = [];
  private statusCallbacks: StatusCallback[] = [];
  private config: CommunicationConfig = {};

  private constructor() {
    this.cacheManager = CacheManager.getInstance();
    this.initEventListeners();
  }

  /**
   * 获取单例实例
   */
  public static getInstance(): CommunicationManager {
    if (!CommunicationManager.instance) {
      CommunicationManager.instance = new CommunicationManager();
    }
    return CommunicationManager.instance;
  }

  /**
   * 初始化事件监听器
   */
  private initEventListeners(): void {
    // 监听MQTT消息
    emitter.on({ eventId: EVENTID }, (data: ESObject) => {
      this.handleDataReceived(CommunicationType.MQTT, data);
    });
  }

  /**
   * 初始化通信管理器
   */
  public async init(config: CommunicationConfig): Promise<void> {
    this.config = config;
    Logger.info(TAG, 'Initializing Communication Manager');

    try {
      // 初始化HTTP
      if (config.http) {
        await this.initHttp(config.http);
      }

      // 初始化MQTT
      if (config.mqtt) {
        await this.initMqtt(config.mqtt);
      }

      // 初始化串口
      if (config.serial) {
        await this.initSerial(config.serial);
      }

      // 初始化缓存
      if (config.cache) {
        await this.initCache(config.cache);
      }

      Logger.info(TAG, 'Communication Manager initialized successfully');
    } catch (error) {
      Logger.error(TAG, 'Failed to initialize Communication Manager', error);
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 初始化HTTP
   */
  private async initHttp(config: HttpConfig): Promise<void> {
    try {
      if (config.baseURL) {
        httpUtil.setBaseURL(config.baseURL);
      }
      if (config.timeout) {
        httpUtil.setDefaults({ timeout: config.timeout });
      }
      if (config.headers) {
        Object.keys(config.headers).forEach(key => {
          httpUtil.setHeader(key, config.headers![key]);
        });
      }
      
      this.notifyStatusChange(CommunicationType.HTTP, CommunicationStatus.CONNECTED);
      Logger.info(TAG, 'HTTP initialized successfully');
    } catch (error) {
      this.notifyStatusChange(CommunicationType.HTTP, CommunicationStatus.ERROR, JSON.stringify(error));
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 初始化MQTT
   */
  private async initMqtt(config: MqttConfig): Promise<void> {
    try {
      this.notifyStatusChange(CommunicationType.MQTT, CommunicationStatus.CONNECTING);
      this.mqttClient = MQTTClient.getInstance(config);
      this.notifyStatusChange(CommunicationType.MQTT, CommunicationStatus.CONNECTED);
      Logger.info(TAG, 'MQTT initialized successfully');
    } catch (error) {
      this.notifyStatusChange(CommunicationType.MQTT, CommunicationStatus.ERROR, JSON.stringify(error));
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 初始化串口
   */
  private async initSerial(config: SerialConfig): Promise<void> {
    try {
      this.notifyStatusChange(CommunicationType.SERIAL, CommunicationStatus.CONNECTING);
      
      this.serialFd = serialPort.open(config.port, config.baudRate);
      
      if (this.serialFd >= 0) {
        this.startSerialReading(config.readInterval || 100);
        this.notifyStatusChange(CommunicationType.SERIAL, CommunicationStatus.CONNECTED);
        Logger.info(TAG, 'Serial port initialized successfully');
      } else {
        throw new Error('Failed to open serial port');
      }
    } catch (error) {
      this.notifyStatusChange(CommunicationType.SERIAL, CommunicationStatus.ERROR, JSON.stringify(error));
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 初始化缓存
   */
  private async initCache(config: CacheConfig): Promise<void> {
    try {
      this.notifyStatusChange(CommunicationType.CACHE, CommunicationStatus.CONNECTING);
      
      const cacheManagerConfig: Partial<CacheManagerConfig> = {
        encryptionType: config.encryptionType || EncryptionType.AES,
        strategyConfig: {
          type: config.strategyType || CacheStrategyType.LRU,
          maxSize: config.maxSize || 100,
          ttl: 24 * 60 * 60 * 1000, // 24小时
          cleanupInterval: config.cleanupInterval || 60 * 60 * 1000
        },
        enableEncryption: config.enableEncryption !== undefined ? config.enableEncryption : true,
        autoCleanup: config.autoCleanup !== undefined ? config.autoCleanup : true,
        cleanupInterval: config.cleanupInterval
      };
      
      const result: boolean = await this.cacheManager.initialize(cacheManagerConfig);
      
      if (result) {
        this.notifyStatusChange(CommunicationType.CACHE, CommunicationStatus.CONNECTED);
        Logger.info(TAG, 'Cache initialized successfully');
      } else {
        throw new Error('Failed to initialize cache');
      }
    } catch (error) {
      this.notifyStatusChange(CommunicationType.CACHE, CommunicationStatus.ERROR, JSON.stringify(error));
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 开始串口读取
   */
  private startSerialReading(interval: number): void {
    if (this.serialTimer !== -1) {
      clearInterval(this.serialTimer);
    }

    this.serialTimer = setInterval(() => {
      if (this.serialFd >= 0) {
        const data = serialPort.read();
        if (data && data.length > 0) {
          this.handleDataReceived(CommunicationType.SERIAL, { data: data });
        }
      }
    }, interval);
  }

  /**
   * 处理接收到的数据
   */
  private handleDataReceived(type: CommunicationType, data: ESObject): void {
    const communicationData: CommunicationData = {
      type: type,
      timestamp: Date.now(),
      data: data,
      status: CommunicationStatus.CONNECTED
    };

    this.dataCallbacks.forEach(callback => {
      try {
        callback(communicationData);
      } catch (error) {
        Logger.error(TAG, 'Error in data callback', error);
      }
    });
  }

  /**
   * 通知状态变化
   */
  private notifyStatusChange(type: CommunicationType, status: CommunicationStatus, error?: string): void {
    this.statusCallbacks.forEach(callback => {
      try {
        callback(type, status, error);
      } catch (error) {
        Logger.error(TAG, 'Error in status callback', error);
      }
    });
  }

  /**
   * 发送HTTP请求
   */
  public async sendHttp<T = ESObject>(
    method: 'GET' | 'POST' | 'PUT' | 'DELETE',
    url: string,
    data?: ESObject
  ): Promise<HttpResponse<T>> {
    try {
      let response: HttpResponse<T>;
      
      switch (method) {
        case 'GET':
          response = await httpUtil.get<T>(url);
          break;
        case 'POST':
          response = await httpUtil.post<T>(url, data);
          break;
        case 'PUT':
          response = await httpUtil.put<T>(url, data);
          break;
        case 'DELETE':
          response = await httpUtil.delete<T>(url);
          break;
        default:
          throw new Error(`Unsupported HTTP method: ${method}`);
      }

      this.handleDataReceived(CommunicationType.HTTP, {
        method: method,
        url: url,
        requestData: data,
        response: response
      });

      return response;
    } catch (error) {
      this.notifyStatusChange(CommunicationType.HTTP, CommunicationStatus.ERROR, JSON.stringify(error));
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 发送MQTT消息
   */
  public async sendMqtt(message: string, topic?: string): Promise<void> {
    try {
      if (!this.mqttClient) {
        throw new Error('MQTT client not initialized');
      }
      
      await this.mqttClient.pushMessage(message, topic);
      
      this.handleDataReceived(CommunicationType.MQTT, {
        action: 'publish',
        message: message,
        topic: topic
      });
    } catch (error) {
      this.notifyStatusChange(CommunicationType.MQTT, CommunicationStatus.ERROR, JSON.stringify(error));
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 发送串口数据
   */
  public sendSerial(data: number[]): Promise<number> {
    return new Promise((resolve, reject) => {
      try {
        if (this.serialFd < 0) {
          throw new Error('Serial port not opened');
        }
        
        const result = serialPort.write(data);
        
        this.handleDataReceived(CommunicationType.SERIAL, {
          action: 'write',
          data: data,
          result: result
        });
        
        resolve(result);
      } catch (error) {
        this.notifyStatusChange(CommunicationType.SERIAL, CommunicationStatus.ERROR, JSON.stringify(error));
        reject(new Error(JSON.stringify(error)));
      }
    });
  }

  /**
   * 注册数据回调
   */
  public onDataReceived(callback: DataCallback): void {
    this.dataCallbacks.push(callback);
  }

  /**
   * 注册状态回调
   */
  public onStatusChanged(callback: StatusCallback): void {
    this.statusCallbacks.push(callback);
  }

  /**
   * 移除数据回调
   */
  public removeDataCallback(callback: DataCallback): void {
    const index = this.dataCallbacks.indexOf(callback);
    if (index > -1) {
      this.dataCallbacks.splice(index, 1);
    }
  }

  /**
   * 移除状态回调
   */
  public removeStatusCallback(callback: StatusCallback): void {
    const index = this.statusCallbacks.indexOf(callback);
    if (index > -1) {
      this.statusCallbacks.splice(index, 1);
    }
  }

  /**
   * 设置缓存项
   */
  public async setCache(input: CacheItemInput): Promise<CacheResult<boolean>> {
    try {
      const result: CacheResult<boolean> = await this.cacheManager.set(input);
      
      this.handleDataReceived(CommunicationType.CACHE, {
        action: 'set',
        key: input.key,
        dataType: this.detectDataType(input.data),
        success: result.success,
        encrypted: result.encrypted
      });
      
      return result;
    } catch (error) {
      this.notifyStatusChange(CommunicationType.CACHE, CommunicationStatus.ERROR, JSON.stringify(error));
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 获取缓存项
   */
  public async getCache<T = ESObject>(key: string): Promise<CacheResult<T>> {
    try {
      const result: CacheResult<T> = await this.cacheManager.get<T>(key);
      
      this.handleDataReceived(CommunicationType.CACHE, {
        action: 'get',
        key: key,
        success: result.success,
        fromCache: result.fromCache,
        hasData: !!result.data
      });
      
      return result;
    } catch (error) {
      this.notifyStatusChange(CommunicationType.CACHE, CommunicationStatus.ERROR, JSON.stringify(error));
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 删除缓存项
   */
  public async deleteCache(key: string): Promise<CacheResult<boolean>> {
    try {
      const result: CacheResult<boolean> = await this.cacheManager.delete(key);
      
      this.handleDataReceived(CommunicationType.CACHE, {
        action: 'delete',
        key: key,
        success: result.success
      });
      
      return result;
    } catch (error) {
      this.notifyStatusChange(CommunicationType.CACHE, CommunicationStatus.ERROR, JSON.stringify(error));
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 清空所有缓存
   */
  public async clearCache(): Promise<CacheResult<boolean>> {
    try {
      const result: CacheResult<boolean> = await this.cacheManager.clear();
      
      this.handleDataReceived(CommunicationType.CACHE, {
        action: 'clear',
        success: result.success
      });
      
      return result;
    } catch (error) {
      this.notifyStatusChange(CommunicationType.CACHE, CommunicationStatus.ERROR, JSON.stringify(error));
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 检查缓存项是否存在
   */
  public async hasCache(key: string): Promise<boolean> {
    try {
      const result: boolean = await this.cacheManager.has(key);
      
      this.handleDataReceived(CommunicationType.CACHE, {
        action: 'has',
        key: key,
        exists: result
      });
      
      return result;
    } catch (error) {
      this.notifyStatusChange(CommunicationType.CACHE, CommunicationStatus.ERROR, JSON.stringify(error));
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 获取缓存管理器实例
   */
  public getCacheManager(): CacheManager {
    return this.cacheManager;
  }

  /**
   * 检测数据类型
   */
  private detectDataType(data: Record<string, ESObject> | ESObject[] | string): string {
    if (typeof data === 'string') {
      return 'string';
    } else if (Array.isArray(data)) {
      return 'array';
    } else {
      return 'json';
    }
  }

  /**
   * 获取连接状态
   */
  public getConnectionStatus(): Record<string, CommunicationStatus> {
    return {
      [CommunicationType.HTTP]: this.config.http ? CommunicationStatus.CONNECTED : CommunicationStatus.DISCONNECTED,
      [CommunicationType.MQTT]: this.mqttClient ? CommunicationStatus.CONNECTED : CommunicationStatus.DISCONNECTED,
      [CommunicationType.SERIAL]: this.serialFd >= 0 ? CommunicationStatus.CONNECTED : CommunicationStatus.DISCONNECTED,
      [CommunicationType.CACHE]: this.config.cache ? CommunicationStatus.CONNECTED : CommunicationStatus.DISCONNECTED
    };
  }

  /**
   * 关闭所有连接
   */
  public async destroy(): Promise<void> {
    Logger.info(TAG, 'Destroying Communication Manager');

    try {
      // 关闭串口
      if (this.serialFd >= 0) {
        if (this.serialTimer !== -1) {
          clearInterval(this.serialTimer);
          this.serialTimer = -1;
        }
        serialPort.close();
        this.serialFd = -1;
      }

      // 关闭MQTT
      if (this.mqttClient) {
        await this.mqttClient.destroy();
        this.mqttClient = null;
      }

      // 清理事件监听器
      emitter.off(EVENTID);

      // 清理回调
      this.dataCallbacks = [];
      this.statusCallbacks = [];

      Logger.info(TAG, 'Communication Manager destroyed successfully');
    } catch (error) {
      Logger.error(TAG, 'Error destroying Communication Manager', error);
      throw new Error(JSON.stringify(error));
    }
  }
}

// 导出单例实例
export const communicationManager = CommunicationManager.getInstance(); 