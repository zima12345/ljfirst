/*
 * 统一系统管理器
 * 集成所有功能模块，提供统一的管理接口
 */
import { ThreadManager } from './ThreadManager';
import { ThreadMonitor } from './ThreadMonitor';
import { CommunicationScheduler } from './CommunicationScheduler';
import { CacheManager } from './CacheManager';
import { HttpUtil } from './HTTPmodule';
import { MQTTClient, MQTTOptionsType } from './MQTTinstance';
import {
  ThreadTask,
  TaskResult,
  TaskType,
  TaskPriority,
  ThreadEventType,
  ThreadEvent,
  ThreadEventListener,
  generateTaskId
} from './ThreadTypes';
import Logger from '../model/Logger';

const TAG: string = '[UnifiedSystemManager]';

/**
 * 系统配置接口
 */
export interface SystemConfig {
  enableThreadManagement: boolean;
  enableCommunicationScheduling: boolean;
  enableCacheManagement: boolean;
  enableMonitoring: boolean;
  enablePerformanceOptimization: boolean;
  httpBaseUrl?: string;
  mqttConfig?: MQTTOptionsType;
  cacheMaxSize?: number;
  threadPoolSize?: number;
}

/**
 * 系统状态接口
 */
export interface SystemStatus {
  isInitialized: boolean;
  threadManagementEnabled: boolean;
  communicationEnabled: boolean;
  cacheEnabled: boolean;
  monitoringEnabled: boolean;
  activeModules: string[];
  systemHealth: 'healthy' | 'warning' | 'critical';
  uptime: number;
}

/**
 * 系统统计数据
 */
export interface SystemStatistics {
  totalRequests: number;
  successfulRequests: number;
  failedRequests: number;
  averageResponseTime: number;
  activeThreads: number;
  cacheHitRate: number;
  memoryUsage: number;
  cpuUsage: number;
  lastUpdateTime: number;
}

/**
 * 统一系统管理器
 */
export class UnifiedSystemManager {
  private static instance: UnifiedSystemManager;
  
  // 核心管理器
  private threadManager: ThreadManager;
  private threadMonitor: ThreadMonitor;
  private communicationScheduler: CommunicationScheduler;
  private cacheManager: CacheManager;
  private httpUtil: HttpUtil;
  private mqttClient: MQTTClient | null = null;
  
  // 系统状态
  private config: SystemConfig;
  private status: SystemStatus;
  private statistics: SystemStatistics;
  private startTime: number;
  
  // 事件管理
  private eventListeners: ThreadEventListener[] = [];
  private systemTimer: number = -1;

  private constructor(config?: Partial<SystemConfig>) {
    this.config = this.mergeConfig(config);
    this.startTime = Date.now();
    
    // 初始化管理器实例
    this.threadManager = ThreadManager.getInstance();
    this.threadMonitor = ThreadMonitor.getInstance();
    this.communicationScheduler = CommunicationScheduler.getInstance();
    this.cacheManager = CacheManager.getInstance();
    this.httpUtil = HttpUtil.getInstance();
    
    // 初始化状态
    this.status = this.createInitialStatus();
    this.statistics = this.createInitialStatistics();
  }

  /**
   * 获取单例实例
   */
  public static getInstance(config?: Partial<SystemConfig>): UnifiedSystemManager {
    if (!UnifiedSystemManager.instance) {
      UnifiedSystemManager.instance = new UnifiedSystemManager(config);
    }
    return UnifiedSystemManager.instance;
  }

  /**
   * 初始化系统
   */
  public async initialize(): Promise<boolean> {
    if (this.status.isInitialized) {
      Logger.warn(TAG, 'System already initialized');
      return true;
    }

    try {
      Logger.info(TAG, 'Initializing unified system manager...');
      
      // 1. 初始化线程管理
      if (this.config.enableThreadManagement) {
        await this.initializeThreadManagement();
      }
      
      // 2. 初始化通信调度
      if (this.config.enableCommunicationScheduling) {
        await this.initializeCommunicationScheduling();
      }
      
      // 3. 初始化缓存管理
      if (this.config.enableCacheManagement) {
        await this.initializeCacheManagement();
      }
      
      // 4. 初始化监控
      if (this.config.enableMonitoring) {
        await this.initializeMonitoring();
      }
      
      // 5. 初始化MQTT客户端
      if (this.config.mqttConfig) {
        await this.initializeMQTT();
      }
      
      // 6. 设置系统级事件监听
      this.setupSystemEventListeners();
      
      // 7. 启动系统监控
      this.startSystemMonitoring();
      
      // 更新状态
      this.status.isInitialized = true;
      this.updateActiveModules();
      
      Logger.info(TAG, 'Unified system manager initialized successfully');
      
      // 发送系统初始化完成事件
      this.emitSystemEvent('system_initialized', {
        modules: this.status.activeModules,
        config: this.config
      });
      
      return true;
      
    } catch (error) {
      Logger.error(TAG, `Failed to initialize system: ${error}`);
      return false;
    }
  }

  /**
   * 提交统一任务
   */
  public async submitTask(
    type: TaskType,
    payload: ESObject,
    priority: TaskPriority = TaskPriority.NORMAL,
    config?: ESObject
  ): Promise<string> {
    const taskId: string = generateTaskId();
    
    try {
      const task: ThreadTask = {
        id: taskId,
        type: type,
        priority: priority,
        payload: payload,
        timeout: config?.timeout || 30000,
        retryCount: config?.retryCount || 3,
        createdAt: Date.now(),
        callback: (result: TaskResult) => {
          this.handleTaskResult(taskId, result);
        }
      };

      // 根据任务类型选择处理方式
      let success: boolean = false;
      
      if (this.isCommunicationTask(type)) {
        // 通信任务通过通信调度器处理
        if (this.status.communicationEnabled) {
          success = await this.handleCommunicationTask(task, config);
        } else {
          throw new Error('Communication scheduling is disabled');
        }
      } else if (this.isCacheTask(type)) {
        // 缓存任务直接处理
        if (this.status.cacheEnabled) {
          success = await this.handleCacheTask(task);
        } else {
          throw new Error('Cache management is disabled');
        }
      } else {
        // 其他任务通过线程管理器处理
        if (this.status.threadManagementEnabled) {
          success = await this.threadManager.submitTask(task);
        } else {
          throw new Error('Thread management is disabled');
        }
      }

      if (success) {
        this.statistics.totalRequests++;
        Logger.info(TAG, `Task ${taskId} submitted successfully`);
      } else {
        this.statistics.failedRequests++;
        Logger.error(TAG, `Failed to submit task ${taskId}`);
      }

      return taskId;
      
    } catch (error) {
      this.statistics.failedRequests++;
      Logger.error(TAG, `Error submitting task ${taskId}: ${error}`);
      throw new Error(JSON.stringify(error));
    }
  }

  /**
   * 获取系统状态
   */
  public getSystemStatus(): SystemStatus {
    this.updateSystemStatus();
    return this.status;
  }

  /**
   * 获取系统统计
   */
  public getSystemStatistics(): SystemStatistics {
    this.updateSystemStatistics();
    return this.statistics;
  }

  /**
   * 获取系统健康状态
   */
  public getSystemHealth(): 'healthy' | 'warning' | 'critical' {
    if (!this.status.monitoringEnabled) {
      return 'warning';
    }

    const threadHealth = this.threadMonitor.getThreadHealth();
    const errorRate = this.statistics.totalRequests > 0 ? 
      (this.statistics.failedRequests / this.statistics.totalRequests) * 100 : 0;

    // 综合评估系统健康状态
    if (threadHealth.overall === 'critical' || errorRate > 20) {
      return 'critical';
    } else if (threadHealth.overall === 'warning' || errorRate > 10) {
      return 'warning';
    } else {
      return 'healthy';
    }
  }

  /**
   * 重启模块
   */
  public async restartModule(moduleName: string): Promise<boolean> {
    try {
      Logger.info(TAG, `Restarting module: ${moduleName}`);
      
      switch (moduleName) {
        case 'thread_management':
          this.threadManager.destroy();
          await this.initializeThreadManagement();
          break;
        case 'communication_scheduling':
          this.communicationScheduler.destroy();
          await this.initializeCommunicationScheduling();
          break;
        case 'cache_management':
          // 缓存管理器重启
          break;
        case 'monitoring':
          this.threadMonitor.stop();
          await this.initializeMonitoring();
          break;
        default:
          throw new Error(`Unknown module: ${moduleName}`);
      }
      
      this.updateActiveModules();
      Logger.info(TAG, `Module ${moduleName} restarted successfully`);
      return true;
      
    } catch (error) {
      Logger.error(TAG, `Failed to restart module ${moduleName}: ${error}`);
      return false;
    }
  }

  /**
   * 关闭系统
   */
  public async shutdown(): Promise<void> {
    Logger.info(TAG, 'Shutting down unified system manager...');
    
    try {
      // 停止系统监控
      if (this.systemTimer !== -1) {
        clearInterval(this.systemTimer);
        this.systemTimer = -1;
      }
      
      // 关闭各个管理器
      if (this.status.threadManagementEnabled) {
        this.threadManager.destroy();
      }
      
      if (this.status.communicationEnabled) {
        this.communicationScheduler.destroy();
      }
      
      if (this.status.monitoringEnabled) {
        this.threadMonitor.stop();
      }
      
      // 清理MQTT客户端
      if (this.mqttClient) {
        // MQTT客户端清理
        this.mqttClient = null;
      }
      
      // 重置状态
      this.status.isInitialized = false;
      this.status.activeModules = [];
      
      Logger.info(TAG, 'System shutdown completed');
      
    } catch (error) {
      Logger.error(TAG, `Error during shutdown: ${error}`);
    }
  }

  /**
   * 初始化线程管理
   */
  private async initializeThreadManagement(): Promise<void> {
    await this.threadManager.initialize();
    this.status.threadManagementEnabled = true;
    Logger.info(TAG, 'Thread management initialized');
  }

  /**
   * 初始化通信调度
   */
  private async initializeCommunicationScheduling(): Promise<void> {
    await this.communicationScheduler.initialize();
    this.status.communicationEnabled = true;
    Logger.info(TAG, 'Communication scheduling initialized');
  }

  /**
   * 初始化缓存管理
   */
  private async initializeCacheManagement(): Promise<void> {
    // 缓存管理器通常不需要异步初始化
    this.status.cacheEnabled = true;
    Logger.info(TAG, 'Cache management initialized');
  }

  /**
   * 初始化监控
   */
  private async initializeMonitoring(): Promise<void> {
    this.threadMonitor.start();
    this.status.monitoringEnabled = true;
    Logger.info(TAG, 'Monitoring initialized');
  }

  /**
   * 初始化MQTT
   */
  private async initializeMQTT(): Promise<void> {
    if (this.config.mqttConfig) {
      this.mqttClient = MQTTClient.getInstance(this.config.mqttConfig);
      Logger.info(TAG, 'MQTT client initialized');
    }
  }

  /**
   * 设置系统事件监听
   */
  private setupSystemEventListeners(): void {
    // 监听线程管理器事件
    this.threadManager.addEventListener((event: ThreadEvent) => {
      this.handleSystemEvent('thread_manager', event);
    });

    // 监听通信调度器事件
    this.communicationScheduler.addEventListener((event: ThreadEvent) => {
      this.handleSystemEvent('communication_scheduler', event);
    });

    // 监听线程监控器事件
    this.threadMonitor.addEventListener((event: ThreadEvent) => {
      this.handleSystemEvent('thread_monitor', event);
    });
  }

  /**
   * 处理系统事件
   */
  private handleSystemEvent(source: string, event: ThreadEvent): void {
    // 更新统计信息
    if (event.type === ThreadEventType.TASK_COMPLETED) {
      this.statistics.successfulRequests++;
    } else if (event.type === ThreadEventType.TASK_FAILED) {
      this.statistics.failedRequests++;
    }

    // 转发事件
    this.emitSystemEvent('module_event', {
      source: source,
      event: event
    });
  }

  /**
   * 启动系统监控
   */
  private startSystemMonitoring(): void {
    this.systemTimer = setInterval(() => {
      this.updateSystemStatistics();
      this.updateSystemStatus();
      this.checkSystemHealth();
    }, 5000); // 每5秒更新一次
  }

  /**
   * 检查系统健康状态
   */
  private checkSystemHealth(): void {
    const previousHealth = this.status.systemHealth;
    const currentHealth = this.getSystemHealth();
    
    if (previousHealth !== currentHealth) {
      this.status.systemHealth = currentHealth;
      
      this.emitSystemEvent('health_status_changed', {
        previousHealth: previousHealth,
        currentHealth: currentHealth,
        timestamp: Date.now()
      });
      
      if (currentHealth === 'critical') {
        Logger.error(TAG, 'System health is critical!');
      } else if (currentHealth === 'warning') {
        Logger.warn(TAG, 'System health warning detected');
      }
    }
  }

  /**
   * 判断是否为通信任务
   */
  private isCommunicationTask(type: TaskType): boolean {
    return type === TaskType.HTTP_REQUEST || 
           type === TaskType.MQTT_MESSAGE || 
           type === TaskType.SERIAL_COMMUNICATION;
  }

  /**
   * 判断是否为缓存任务
   */
  private isCacheTask(type: TaskType): boolean {
    return type === TaskType.CACHE_OPERATION || 
           type === TaskType.CACHE_CLEANUP;
  }

  /**
   * 处理通信任务
   */
  private async handleCommunicationTask(task: ThreadTask, config?: ESObject): Promise<boolean> {
    // 这里可以根据具体的通信类型调用相应的方法
    return await this.threadManager.submitTask(task);
  }

  /**
   * 处理缓存任务
   */
  private async handleCacheTask(task: ThreadTask): Promise<boolean> {
    try {
      // 处理缓存相关任务
      if (task.type === TaskType.CACHE_OPERATION) {
        // 执行缓存操作
        const result: ESObject = this.cacheManager.get(task.payload.key);
        if (task.callback) {
          task.callback({
            success: true,
            data: result
          });
        }
      } else if (task.type === TaskType.CACHE_CLEANUP) {
        // 执行缓存清理
        this.cacheManager.cleanup();
        if (task.callback) {
          task.callback({
            success: true,
            data: { message: 'Cache cleanup completed' }
          });
        }
      }
      return true;
    } catch (error) {
      if (task.callback) {
        task.callback({
          success: false,
          error: error.toString()
        });
      }
      return false;
    }
  }

  /**
   * 处理任务结果
   */
  private handleTaskResult(taskId: string, result: TaskResult): void {
    if (result.success) {
      this.statistics.successfulRequests++;
    } else {
      this.statistics.failedRequests++;
    }

    // 更新平均响应时间
    if (result.executionTime) {
      const total = this.statistics.successfulRequests + this.statistics.failedRequests;
      this.statistics.averageResponseTime = 
        ((this.statistics.averageResponseTime * (total - 1)) + result.executionTime) / total;
    }
  }

  /**
   * 更新活跃模块列表
   */
  private updateActiveModules(): void {
    const modules: string[] = [];
    
    if (this.status.threadManagementEnabled) {
      modules.push('thread_management');
    }
    if (this.status.communicationEnabled) {
      modules.push('communication_scheduling');
    }
    if (this.status.cacheEnabled) {
      modules.push('cache_management');
    }
    if (this.status.monitoringEnabled) {
      modules.push('monitoring');
    }
    
    this.status.activeModules = modules;
  }

  /**
   * 更新系统状态
   */
  private updateSystemStatus(): void {
    this.status.uptime = Date.now() - this.startTime;
    this.status.systemHealth = this.getSystemHealth();
  }

  /**
   * 更新系统统计
   */
  private updateSystemStatistics(): void {
    if (this.status.threadManagementEnabled) {
      const threadStats = this.threadManager.getStatistics();
      this.statistics.activeThreads = (threadStats.worker as ESObject)?.runningWorkers || 0;
    }

    this.statistics.lastUpdateTime = Date.now();
    
    // 计算缓存命中率
    // 这里需要根据实际的缓存管理器实现来获取
    this.statistics.cacheHitRate = 85; // 模拟值
    
    // 系统资源使用情况（模拟）
    this.statistics.memoryUsage = Math.random() * 30 + 40; // 40-70%
    this.statistics.cpuUsage = Math.random() * 20 + 10;    // 10-30%
  }

  /**
   * 合并配置
   */
  private mergeConfig(config?: Partial<SystemConfig>): SystemConfig {
    return {
      enableThreadManagement: config?.enableThreadManagement !== false,
      enableCommunicationScheduling: config?.enableCommunicationScheduling !== false,
      enableCacheManagement: config?.enableCacheManagement !== false,
      enableMonitoring: config?.enableMonitoring !== false,
      enablePerformanceOptimization: config?.enablePerformanceOptimization !== false,
      httpBaseUrl: config?.httpBaseUrl || 'http://localhost:4000',
      mqttConfig: config?.mqttConfig,
      cacheMaxSize: config?.cacheMaxSize || 1000,
      threadPoolSize: config?.threadPoolSize || 4
    };
  }

  /**
   * 创建初始状态
   */
  private createInitialStatus(): SystemStatus {
    return {
      isInitialized: false,
      threadManagementEnabled: false,
      communicationEnabled: false,
      cacheEnabled: false,
      monitoringEnabled: false,
      activeModules: [],
      systemHealth: 'warning',
      uptime: 0
    };
  }

  /**
   * 创建初始统计
   */
  private createInitialStatistics(): SystemStatistics {
    return {
      totalRequests: 0,
      successfulRequests: 0,
      failedRequests: 0,
      averageResponseTime: 0,
      activeThreads: 0,
      cacheHitRate: 0,
      memoryUsage: 0,
      cpuUsage: 0,
      lastUpdateTime: Date.now()
    };
  }

  /**
   * 发送系统事件
   */
  private emitSystemEvent(type: string, data: ESObject): void {
    const event: ThreadEvent = {
      type: type as ThreadEventType,
      timestamp: Date.now(),
      data: data
    };

    for (const listener of this.eventListeners) {
      try {
        listener(event);
      } catch (error) {
        Logger.error(TAG, `System event listener error: ${error}`);
      }
    }
  }

  /**
   * 添加系统事件监听器
   */
  public addEventListener(listener: ThreadEventListener): void {
    this.eventListeners.push(listener);
  }

  /**
   * 移除系统事件监听器
   */
  public removeEventListener(listener: ThreadEventListener): void {
    const index: number = this.eventListeners.indexOf(listener);
    if (index > -1) {
      this.eventListeners.splice(index, 1);
    }
  }
}

// 导出单例实例
export const unifiedSystemManager: UnifiedSystemManager = UnifiedSystemManager.getInstance(); 