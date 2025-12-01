/*
 * 通信任务调度器
 * 专门处理HTTP、MQTT、串口通信等任务的智能调度和管理
 */
import { ThreadManager } from './ThreadManager';
import { ThreadMonitor } from './ThreadMonitor';
import {
  ThreadTask,
  TaskResult,
  TaskType,
  TaskPriority,
  ThreadType,
  ThreadEventType,
  ThreadEvent,
  ThreadEventListener,
  generateTaskId
} from './ThreadTypes';
import Logger from '../model/Logger';

const TAG: string = '[CommunicationScheduler]';

/**
 * 通信任务配置
 */
export interface CommunicationTaskConfig {
  timeout: number;
  retryCount: number;
  retryDelay: number;
  priority: TaskPriority;
  enableParallelProcessing: boolean;
  maxConcurrentTasks: number;
}

/**
 * 通信任务类型
 */
export enum CommunicationTaskType {
  HTTP_GET = 'http_get',
  HTTP_POST = 'http_post',
  HTTP_PUT = 'http_put',
  HTTP_DELETE = 'http_delete',
  MQTT_PUBLISH = 'mqtt_publish',
  MQTT_SUBSCRIBE = 'mqtt_subscribe',
  MQTT_UNSUBSCRIBE = 'mqtt_unsubscribe',
  SERIAL_SEND = 'serial_send',
  SERIAL_RECEIVE = 'serial_receive',
  SERIAL_CONFIGURE = 'serial_configure',
  WEBSOCKET_SEND = 'websocket_send',
  WEBSOCKET_RECEIVE = 'websocket_receive'
}

/**
 * HTTP任务负载
 */
export interface HttpTaskPayload {
  url: string;
  method: string;
  headers?: Record<string, string>;
  body?: string;
  timeout?: number;
}

/**
 * MQTT任务负载
 */
export interface MqttTaskPayload {
  topic: string;
  message?: string;
  qos?: number;
  retain?: boolean;
  clientId?: string;
  brokerUrl?: string;
}

/**
 * 串口任务负载
 */
export interface SerialTaskPayload {
  port: string;
  data?: string;
  baudRate?: number;
  dataBits?: number;
  stopBits?: number;
  parity?: string;
  timeout?: number;
}

/**
 * 任务统计信息
 */
export interface TaskStatistics {
  totalTasks: number;
  completedTasks: number;
  failedTasks: number;
  pendingTasks: number;
  averageExecutionTime: number;
  tasksByType: Record<string, number>;
  tasksByPriority: Record<string, number>;
  successRate: number;
}

/**
 * 批量任务规格
 */
export interface BatchTaskSpec {
  type: CommunicationTaskType;
  payload: HttpTaskPayload | MqttTaskPayload | SerialTaskPayload;
  config?: Partial<CommunicationTaskConfig>;
}

/**
 * 通信任务调度器
 */
export class CommunicationScheduler {
  private static instance: CommunicationScheduler;
  private threadManager: ThreadManager;
  private threadMonitor: ThreadMonitor;
  private isInitialized: boolean = false;

  // 任务队列和管理
  private taskQueue: Map<string, ThreadTask> = new Map();
  private activeTasks: Map<string, ThreadTask> = new Map();
  private completedTasks: Map<string, TaskResult> = new Map();
  
  // 配置管理
  private defaultConfig: CommunicationTaskConfig = {
    timeout: 30000,
    retryCount: 3,
    retryDelay: 1000,
    priority: TaskPriority.NORMAL,
    enableParallelProcessing: true,
    maxConcurrentTasks: 10
  };
  
  private taskConfigs: Map<CommunicationTaskType, CommunicationTaskConfig> = new Map();
  
  // 事件监听
  private eventListeners: ThreadEventListener[] = [];
  
  // 统计信息
  private statistics: TaskStatistics = {
    totalTasks: 0,
    completedTasks: 0,
    failedTasks: 0,
    pendingTasks: 0,
    averageExecutionTime: 0,
    tasksByType: {},
    tasksByPriority: {},
    successRate: 0
  };

  private constructor() {
    this.threadManager = ThreadManager.getInstance();
    this.threadMonitor = ThreadMonitor.getInstance();
    this.setupDefaultConfigs();
  }

  /**
   * 获取单例实例
   */
  public static getInstance(): CommunicationScheduler {
    if (!CommunicationScheduler.instance) {
      CommunicationScheduler.instance = new CommunicationScheduler();
    }
    return CommunicationScheduler.instance;
  }

  /**
   * 初始化调度器
   */
  public async initialize(): Promise<boolean> {
    if (this.isInitialized) {
      return true;
    }

    try {
      // 确保线程管理器已初始化
      await this.threadManager.initialize();
      
      // 启动监控
      this.threadMonitor.start();
      
      // 创建专用Worker线程
      await this.createCommunicationWorkers();
      
      // 设置事件监听
      this.setupEventListeners();
      
      this.isInitialized = true;
      Logger.info(TAG, 'Communication scheduler initialized successfully');
      return true;
    } catch (error) {
      Logger.error(TAG, `Failed to initialize communication scheduler: ${error}`);
      return false;
    }
  }

  /**
   * 提交HTTP任务
   */
  public async submitHttpTask(
    type: CommunicationTaskType,
    payload: HttpTaskPayload,
    config?: Partial<CommunicationTaskConfig>
  ): Promise<string> {
    const taskId: string = generateTaskId();
    const taskConfig: CommunicationTaskConfig = this.mergeConfig(type, config);
    
    const task: ThreadTask = {
      id: taskId,
      type: this.mapToTaskType(type),
      priority: taskConfig.priority,
      payload: payload,
      timeout: taskConfig.timeout,
      retryCount: taskConfig.retryCount,
      createdAt: Date.now(),
      callback: (result: TaskResult) => {
        this.handleTaskResult(taskId, result);
      }
    };

    await this.scheduleTask(task);
    return taskId;
  }

  /**
   * 提交MQTT任务
   */
  public async submitMqttTask(
    type: CommunicationTaskType,
    payload: MqttTaskPayload,
    config?: Partial<CommunicationTaskConfig>
  ): Promise<string> {
    const taskId: string = generateTaskId();
    const taskConfig: CommunicationTaskConfig = this.mergeConfig(type, config);
    
    const task: ThreadTask = {
      id: taskId,
      type: this.mapToTaskType(type),
      priority: taskConfig.priority,
      payload: payload,
      timeout: taskConfig.timeout,
      retryCount: taskConfig.retryCount,
      createdAt: Date.now(),
      callback: (result: TaskResult) => {
        this.handleTaskResult(taskId, result);
      }
    };

    await this.scheduleTask(task);
    return taskId;
  }

  /**
   * 提交串口任务
   */
  public async submitSerialTask(
    type: CommunicationTaskType,
    payload: SerialTaskPayload,
    config?: Partial<CommunicationTaskConfig>
  ): Promise<string> {
    const taskId: string = generateTaskId();
    const taskConfig: CommunicationTaskConfig = this.mergeConfig(type, config);
    
    const task: ThreadTask = {
      id: taskId,
      type: this.mapToTaskType(type),
      priority: taskConfig.priority,
      payload: payload,
      timeout: taskConfig.timeout,
      retryCount: taskConfig.retryCount,
      createdAt: Date.now(),
      callback: (result: TaskResult) => {
        this.handleTaskResult(taskId, result);
      }
    };

    await this.scheduleTask(task);
    return taskId;
  }

  /**
   * 批量提交任务
   */
  public async submitBatchTasks(
    tasks: Array<BatchTaskSpec>
  ): Promise<string[]> {
    const taskIds: string[] = [];
    
    for (const taskSpec of tasks) {
      try {
        let taskId: string;
        
        if (this.isHttpTask(taskSpec.type)) {
          taskId = await this.submitHttpTask(taskSpec.type, taskSpec.payload as HttpTaskPayload, taskSpec.config);
        } else if (this.isMqttTask(taskSpec.type)) {
          taskId = await this.submitMqttTask(taskSpec.type, taskSpec.payload as MqttTaskPayload, taskSpec.config);
        } else if (this.isSerialTask(taskSpec.type)) {
          taskId = await this.submitSerialTask(taskSpec.type, taskSpec.payload as SerialTaskPayload, taskSpec.config);
        } else {
          Logger.error(TAG, `Unknown task type: ${taskSpec.type}`);
          continue;
        }
        
        taskIds.push(taskId);
      } catch (error) {
        Logger.error(TAG, `Failed to submit batch task: ${error}`);
      }
    }
    
    return taskIds;
  }

  /**
   * 取消任务
   */
  public cancelTask(taskId: string): boolean {
    // 从队列中移除
    if (this.taskQueue.has(taskId)) {
      this.taskQueue.delete(taskId);
      this.updateStatistics();
      Logger.info(TAG, `Task ${taskId} cancelled from queue`);
      return true;
    }

    // 尝试取消活动任务
    if (this.activeTasks.has(taskId)) {
      const cancelled: boolean = this.threadManager.cancelTask(taskId);
      if (cancelled) {
        this.activeTasks.delete(taskId);
        this.updateStatistics();
        Logger.info(TAG, `Active task ${taskId} cancelled`);
      }
      return cancelled;
    }

    return false;
  }

  /**
   * 获取任务状态
   */
  public getTaskStatus(taskId: string): 'pending' | 'running' | 'completed' | 'failed' | 'not_found' {
    if (this.taskQueue.has(taskId)) {
      return 'pending';
    }
    if (this.activeTasks.has(taskId)) {
      return 'running';
    }
    if (this.completedTasks.has(taskId)) {
      const result: TaskResult | undefined = this.completedTasks.get(taskId);
      return result?.success ? 'completed' : 'failed';
    }
    return 'not_found';
  }

  /**
   * 获取任务结果
   */
  public getTaskResult(taskId: string): TaskResult | null {
    return this.completedTasks.get(taskId) || null;
  }

  /**
   * 获取统计信息
   */
  public getStatistics(): TaskStatistics {
    this.updateStatistics();
    return this.statistics;
  }

  /**
   * 设置任务配置
   */
  public setTaskConfig(taskType: CommunicationTaskType, config: Partial<CommunicationTaskConfig>): void {
    const existingConfig: CommunicationTaskConfig = this.taskConfigs.get(taskType) || this.defaultConfig;
    const mergedConfig: CommunicationTaskConfig = {
      timeout: config.timeout || existingConfig.timeout,
      retryCount: config.retryCount || existingConfig.retryCount,
      retryDelay: config.retryDelay || existingConfig.retryDelay,
      priority: config.priority || existingConfig.priority,
      enableParallelProcessing: config.enableParallelProcessing !== undefined ? config.enableParallelProcessing : existingConfig.enableParallelProcessing,
      maxConcurrentTasks: config.maxConcurrentTasks || existingConfig.maxConcurrentTasks
    };

    this.taskConfigs.set(taskType, mergedConfig);
    Logger.info(TAG, `Task config updated for ${taskType}`);
  }

  /**
   * 清理已完成的任务
   */
  public cleanup(olderThan?: number): number {
    const cutoffTime: number = olderThan || (Date.now() - 300000); // 默认5分钟
    let cleanedCount: number = 0;

    this.completedTasks.forEach((result: TaskResult, taskId: string) => {
      const executionTime: number = result.executionTime || 0;
      if (executionTime > 0 && executionTime < cutoffTime) {
        this.completedTasks.delete(taskId); // 删除符合条件的键值对
        cleanedCount++;
      }
    });

    if (cleanedCount > 0) {
      Logger.info(TAG, `Cleaned up ${cleanedCount} completed tasks`);
    }

    return cleanedCount;
  }

  /**
   * 销毁调度器
   */
  public destroy(): void {
    // 取消所有任务
    for (const taskId of this.taskQueue.keys()) {
      this.cancelTask(taskId);
    }
    
    for (const taskId of this.activeTasks.keys()) {
      this.cancelTask(taskId);
    }

    // 清理数据
    this.taskQueue.clear();
    this.activeTasks.clear();
    this.completedTasks.clear();
    this.taskConfigs.clear();

    this.isInitialized = false;
    Logger.info(TAG, 'Communication scheduler destroyed');
  }

  /**
   * 设置默认配置
   */
  private setupDefaultConfigs(): void {
    // HTTP任务配置
    this.taskConfigs.set(CommunicationTaskType.HTTP_GET, {
      timeout: 15000,
      retryCount: 2,
      retryDelay: 1000,
      priority: TaskPriority.NORMAL,
      enableParallelProcessing: true,
      maxConcurrentTasks: 5
    });

    this.taskConfigs.set(CommunicationTaskType.HTTP_POST, {
      timeout: 30000,
      retryCount: 3,
      retryDelay: 1500,
      priority: TaskPriority.HIGH,
      enableParallelProcessing: true,
      maxConcurrentTasks: 3
    });

    // MQTT任务配置
    this.taskConfigs.set(CommunicationTaskType.MQTT_PUBLISH, {
      timeout: 10000,
      retryCount: 2,
      retryDelay: 2000,
      priority: TaskPriority.HIGH,
      enableParallelProcessing: true,
      maxConcurrentTasks: 8
    });

    this.taskConfigs.set(CommunicationTaskType.MQTT_SUBSCRIBE, {
      timeout: 5000,
      retryCount: 1,
      retryDelay: 1000,
      priority: TaskPriority.NORMAL,
      enableParallelProcessing: false,
      maxConcurrentTasks: 1
    });

    // 串口任务配置
    this.taskConfigs.set(CommunicationTaskType.SERIAL_SEND, {
      timeout: 5000,
      retryCount: 2,
      retryDelay: 500,
      priority: TaskPriority.HIGH,
      enableParallelProcessing: false,
      maxConcurrentTasks: 1
    });

    this.taskConfigs.set(CommunicationTaskType.SERIAL_RECEIVE, {
      timeout: 10000,
      retryCount: 1,
      retryDelay: 1000,
      priority: TaskPriority.NORMAL,
      enableParallelProcessing: false,
      maxConcurrentTasks: 1
    });
  }

  /**
   * 创建通信Worker线程
   */
  private async createCommunicationWorkers(): Promise<void> {
    try {
      // 创建HTTP Worker
      const httpWorkerId: string | null = this.threadManager.createWorker(
        'HTTP_Worker',
        'entry/src/main/ets/workers/HttpWorker.ts'
      );
      
      // 创建MQTT Worker
      const mqttWorkerId: string | null = this.threadManager.createWorker(
        'MQTT_Worker',
        'entry/src/main/ets/workers/MqttWorker.ts'
      );
      
      // 创建串口Worker
      const serialWorkerId: string | null = this.threadManager.createWorker(
        'Serial_Worker',
        'entry/src/main/ets/workers/SerialWorker.ts'
      );

      Logger.info(TAG, `Created communication workers: HTTP=${httpWorkerId}, MQTT=${mqttWorkerId}, Serial=${serialWorkerId}`);
    } catch (error) {
      Logger.error(TAG, `Failed to create communication workers: ${error}`);
    }
  }

  /**
   * 设置事件监听
   */
  private setupEventListeners(): void {
    this.threadManager.addEventListener((event: ThreadEvent) => {
      this.handleThreadEvent(event);
    });
  }

  /**
   * 处理线程事件
   */
  private handleThreadEvent(event: ThreadEvent): void {
    // 转发事件
    this.emitEvent(event);
    
    // 更新统计信息
    this.updateStatistics();
  }

  /**
   * 调度任务
   */
  private async scheduleTask(task: ThreadTask): Promise<void> {
    // 添加到队列
    this.taskQueue.set(task.id, task);
    this.activeTasks.set(task.id, task);
    
    // 更新统计信息
    this.statistics.totalTasks++;
    this.statistics.pendingTasks++;
    this.updateTaskTypeStatistics(task.type);
    this.updateTaskPriorityStatistics(task.priority);
    
    try {
      // 提交到线程管理器
      const success: boolean = await this.threadManager.submitTask(task);
      
      if (success) {
        this.taskQueue.delete(task.id);
        this.statistics.pendingTasks--;
        Logger.info(TAG, `Task ${task.id} scheduled successfully`);
      } else {
        this.activeTasks.delete(task.id);
        this.statistics.failedTasks++;
        Logger.error(TAG, `Failed to schedule task ${task.id}`);
      }
    } catch (error) {
      this.activeTasks.delete(task.id);
      this.statistics.failedTasks++;
      Logger.error(TAG, `Error scheduling task ${task.id}: ${error}`);
    }
  }

  /**
   * 处理任务结果
   */
  private handleTaskResult(taskId: string, result: TaskResult): void {
    // 移除活动任务
    this.activeTasks.delete(taskId);
    
    // 存储结果
    this.completedTasks.set(taskId, result);
    
    // 更新统计信息
    if (result.success) {
      this.statistics.completedTasks++;
    } else {
      this.statistics.failedTasks++;
    }
    
    this.updateAverageExecutionTime(result.executionTime || 0);
    
    Logger.info(TAG, `Task ${taskId} ${result.success ? 'completed' : 'failed'}`);
    
    // 发送任务完成事件
    this.emitEvent({
      type: result.success ? ThreadEventType.TASK_COMPLETED : ThreadEventType.TASK_FAILED,
      timestamp: Date.now(),
      data: {
        taskId: taskId,
        result: result
      },
      taskId: taskId
    });
  }

  /**
   * 合并配置
   */
  private mergeConfig(taskType: CommunicationTaskType, config?: Partial<CommunicationTaskConfig>): CommunicationTaskConfig {
    const baseConfig: CommunicationTaskConfig = this.taskConfigs.get(taskType) || this.defaultConfig;
    
    if (!config) {
      return baseConfig;
    }

    return {
      timeout: config.timeout || baseConfig.timeout,
      retryCount: config.retryCount || baseConfig.retryCount,
      retryDelay: config.retryDelay || baseConfig.retryDelay,
      priority: config.priority || baseConfig.priority,
      enableParallelProcessing: config.enableParallelProcessing !== undefined ? config.enableParallelProcessing : baseConfig.enableParallelProcessing,
      maxConcurrentTasks: config.maxConcurrentTasks || baseConfig.maxConcurrentTasks
    };
  }

  /**
   * 映射到任务类型
   */
  private mapToTaskType(commType: CommunicationTaskType): TaskType {
    if (this.isHttpTask(commType)) {
      return TaskType.HTTP_REQUEST;
    }
    if (this.isMqttTask(commType)) {
      return TaskType.MQTT_MESSAGE;
    }
    if (this.isSerialTask(commType)) {
      return TaskType.SERIAL_COMMUNICATION;
    }
    return TaskType.CUSTOM;
  }

  /**
   * 检查是否为HTTP任务
   */
  private isHttpTask(type: CommunicationTaskType): boolean {
    return type.startsWith('http_');
  }

  /**
   * 检查是否为MQTT任务
   */
  private isMqttTask(type: CommunicationTaskType): boolean {
    return type.startsWith('mqtt_');
  }

  /**
   * 检查是否为串口任务
   */
  private isSerialTask(type: CommunicationTaskType): boolean {
    return type.startsWith('serial_');
  }

  /**
   * 更新统计信息
   */
  private updateStatistics(): void {
    this.statistics.pendingTasks = this.taskQueue.size;
    this.statistics.successRate = this.statistics.totalTasks > 0 ? 
      (this.statistics.completedTasks / this.statistics.totalTasks) * 100 : 0;
  }

  /**
   * 更新任务类型统计
   */
  private updateTaskTypeStatistics(taskType: TaskType): void {
    const key: string = taskType.toString();
    this.statistics.tasksByType[key] = (this.statistics.tasksByType[key] || 0) + 1;
  }

  /**
   * 更新任务优先级统计
   */
  private updateTaskPriorityStatistics(priority: TaskPriority): void {
    const key: string = priority.toString();
    this.statistics.tasksByPriority[key] = (this.statistics.tasksByPriority[key] || 0) + 1;
  }

  /**
   * 更新平均执行时间
   */
  private updateAverageExecutionTime(executionTime: number): void {
    const totalCompleted: number = this.statistics.completedTasks;
    if (totalCompleted === 1) {
      this.statistics.averageExecutionTime = executionTime;
    } else {
      this.statistics.averageExecutionTime = 
        ((this.statistics.averageExecutionTime * (totalCompleted - 1)) + executionTime) / totalCompleted;
    }
  }

  /**
   * 发送事件
   */
  private emitEvent(event: ThreadEvent): void {
    for (const listener of this.eventListeners) {
      try {
        listener(event);
      } catch (error) {
        Logger.error(TAG, `Event listener error: ${error}`);
      }
    }
  }

  /**
   * 添加事件监听器
   */
  public addEventListener(listener: ThreadEventListener): void {
    this.eventListeners.push(listener);
  }

  /**
   * 移除事件监听器
   */
  public removeEventListener(listener: ThreadEventListener): void {
    const index: number = this.eventListeners.indexOf(listener);
    if (index > -1) {
      this.eventListeners.splice(index, 1);
    }
  }
}

// 导出单例实例
export const communicationScheduler: CommunicationScheduler = CommunicationScheduler.getInstance(); 